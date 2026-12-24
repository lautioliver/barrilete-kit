"""The per-cell report of what each rule does (kit/ADR-012 D12, ADR-007 D5). `learning.py report` runs it.

It reads only the project's store, `.barrilete/rules.lock` (and the rules of barrilete-rules at that SHA, cloned the way
`sync-rules` does) and `.barrilete/rules/`. It writes nothing.

Events that do not pass the validator of learning.py are skipped.

Cell: rule × model × harness (× role with --by role) of the implementer of the PR. The model, harness and role come from the
`task_end` that `worker-done.sh` (or a `bk` task) leaves for a `pr <n>` result; findings and reviews are joined to it by `pr`.
A PR whose implementer is not known, or has model `unknown`, counts towards no cell.

Round: one published review (one `review` event, which `learning.py emit-findings` writes even when the review has no findings).
Findings of a rule: the `finding` events of its `classes` in the PR. Before / after `accepted`: by the day of the event against the
`accepted` date of the rule (an event on that day is after). Check: the failure rate of the rule's `check_run` events (`skipped`
does not count), before and after, cut by the cell of the event itself, which is the implementer's.

A cell needs 20 rounds (before and after together). With fewer: "small sample", no verdict. With 20 or more: "no baseline" if there
are no rounds before or none after, "improves" if the findings per round dropped by 10% or more, "no effect" if not.

The `check_run` events of the runs of an A/B (#433: their task_id is in an `ab_run`) do not count.

Deviations (ADR-007 D5, #434): the `deviation` events whose type is mapped in `classes.yml` (its `deviations` lists) to one of the
rule's `classes`. A deviation counts for the cell of the implementer task whose `task_id` it carries, per task: the rate is the
deviations per implementer task, before / after `accepted` by the task's day, and it does not change the verdict. Fewer than 20
tasks in the cell (before and after together): "small sample". A deviation with no task_id, or with a task that is not an
implementer's, counts towards no cell (the report says how many).
"""
import html
import importlib.machinery
import importlib.util
import json
import os
import re
import tempfile
from fractions import Fraction

MIN_RONDAS = 20
BAJA = Fraction(1, 10)   # a drop smaller than this is "no effect"
UNKNOWN = "unknown"


def _sync_rules():
    """The sync-rules script as a module: its lock reader, rule parser and clone are the ones that decide which rules apply."""
    ruta = os.path.join(os.path.dirname(os.path.abspath(__file__)), "sync-rules")
    loader = importlib.machinery.SourceFileLoader("sync_rules", ruta)
    spec = importlib.util.spec_from_loader("sync_rules", loader)
    mod = importlib.util.module_from_spec(spec)
    loader.exec_module(mod)
    return mod


def _mapeo_desvios(ruta):
    """{deviation type: class id} from the `deviations` lists of classes.yml (ADR-007 D5); {} if the file is not there. A type
    goes in one class at most: the first one that lists it wins."""
    try:
        with open(ruta, encoding="utf-8-sig") as fh:
            lineas = fh.read().splitlines()
    except FileNotFoundError:
        return {}
    mapeo, clase = {}, None
    for linea in lineas:
        m = re.fullmatch(r"- id: ([a-z][a-z0-9-]*)\s*", linea)
        if m:
            clase = m.group(1)
            continue
        m = re.fullmatch(r"  deviations: \[(.*)\]\s*", linea)
        if m and clase:
            for tipo in m.group(1).split(","):
                if tipo.strip():
                    mapeo.setdefault(tipo.strip(), clase)
    return mapeo


def reglas(base, url, error):
    """({rule id: {"classes", "check", "accepted", "desvios"}}, ids it could not measure, {deviation type: class id}) of the accepted
    rules that apply to the project (those of barrilete-rules at the SHA of rules.lock and those of .barrilete/rules/). `desvios` is
    the types mapped to the rule's classes."""
    sr = _sync_rules()
    try:
        lock = sr.read_lock(base)
        proyecto = sr.project_of(base, lock)
        with tempfile.TemporaryDirectory(prefix="learning-report-") as tmp:
            src = os.path.join(tmp, "src")
            sr.fetch(url or f"https://github.com/{lock['repo']}.git", lock["sha"], src)
            suyas = sr.load_rules(os.path.join(src, "rules"), "rules")
            mapeo = _mapeo_desvios(os.path.join(src, "classes.yml"))
        propias = sr.load_rules(os.path.join(base, ".barrilete", "rules"), ".barrilete/rules")
    except sr.Problem as e:
        raise error(str(e))
    medidas, sin_medir = {}, []
    for rid, (campos, _texto) in sorted({**suyas, **propias}.items()):
        if campos["status"] != "accepted" or not (campos["scope"] == ["*"] or (proyecto and proyecto in campos["scope"])):
            continue
        clases = campos.get("classes", [])
        clases = clases if isinstance(clases, list) else [clases]
        fecha = campos.get("accepted")
        if not clases and not campos.get("check"):
            continue   # nothing to look for in the store
        if not (isinstance(fecha, str) and len(fecha) == 10 and fecha[4] == fecha[7] == "-"):
            sin_medir.append(rid)   # without its accepted date there is no before and after
            continue
        medidas[rid] = {"classes": clases, "check": campos.get("check"), "accepted": fecha,
                        "desvios": sorted(t for t, c in mapeo.items() if c in clases)}
    return medidas, sin_medir, mapeo


def _implementadores(eventos):
    """{pr: its implementer's task_end}: the earliest task_end with a pr that is not a reviewer's."""
    elegidos = {}
    for ev in eventos:
        if (ev.get("kind") == "task_end" and "pr" in ev and ev.get("role") != "reviewer"   # a reviewer's task_end is not the implementer's
                and (ev["pr"] not in elegidos or ev["ts"] < elegidos[ev["pr"]]["ts"])):
            elegidos[ev["pr"]] = ev
    return elegidos


def celdas(eventos, por_rol):
    """({pr: cell key of its implementer}, number of PRs left out because the implementer is not known).
    The key is (model, harness, role or None)."""
    elegidos = _implementadores(eventos)
    prs, fuera = {}, 0
    for pr, ev in elegidos.items():
        if ev["model"] == UNKNOWN:
            fuera += 1
            continue
        prs[pr] = (ev["model"], ev["harness"], ev.get("role", "-") if por_rol else None)
    return prs, fuera


def _lado(ev, fecha):
    return "antes" if ev["ts"][:10] < fecha else "despues"


def _veredicto(rondas, antes, despues):
    if rondas < MIN_RONDAS:
        return "small sample"
    (ra, fa), (rd, fd) = antes, despues
    if not ra or not rd:
        return "no baseline"
    tasa_antes, tasa_despues = Fraction(fa, ra), Fraction(fd, rd)
    return "improves" if tasa_antes > 0 and tasa_antes - tasa_despues >= tasa_antes * BAJA else "no effect"


def calcular(eventos, medidas, por_rol=False, mapeo=None):
    """(rows, number of PRs without a known implementer, avisos). A row is a dict with the rule, the cell and its numbers.
    The check column is cut by model and harness only: with --by role every role row shows the same one.
    avisos: {"sin_clase": {deviation type: n} of the types no class maps, "sin_tarea": n mapped deviations that join no
    implementer task of a cell}."""
    mapeo = mapeo or {}
    ab = {e["task_id"] for e in eventos if e.get("kind") == "ab_run" and "task_id" in e}   # the runs of an A/B (#433)
    prs, fuera = celdas(eventos, por_rol)
    tarea = {}     # task_id of an implementer task -> (cell of its PR, ts); every task_end with a pr of a counted PR is one task
    for ev in eventos:
        if (ev.get("kind") == "task_end" and "pr" in ev and ev.get("role") != "reviewer" and ev["pr"] in prs
                and isinstance(ev.get("task_id"), str) and (ev["task_id"] not in tarea or ev["ts"] < tarea[ev["task_id"]][1])):
            tarea[ev["task_id"]] = (prs[ev["pr"]], ev["ts"])
    avisos = {"sin_clase": {}, "sin_tarea": 0}
    for ev in eventos:
        if ev.get("kind") == "deviation":
            if ev.get("class") not in mapeo:
                avisos["sin_clase"][ev.get("class")] = avisos["sin_clase"].get(ev.get("class"), 0) + 1
            elif ev.get("task_id") not in tarea:
                avisos["sin_tarea"] += 1
    filas = []
    for rid, regla in medidas.items():
        datos = {}     # cell -> {"rondas": {lado: n}, "hallazgos": {lado: n}}
        checks = {}    # (model, harness) -> {lado: [fails, runs]}
        desvios = {}   # cell -> {lado: n} deviations of its tasks, by the day of the task
        tareas = {}    # cell -> {lado: n} implementer tasks, by the day of the task
        for celda, ts in tarea.values():
            tareas.setdefault(celda, {"antes": 0, "despues": 0})[_lado({"ts": ts}, regla["accepted"])] += 1
        for ev in eventos:
            kind, pr = ev.get("kind"), ev.get("pr")
            if kind == "check_run" and ev.get("task_id") in ab:
                continue
            if kind in ("review", "finding") and pr in prs and (kind == "review" or ev.get("class") in regla["classes"]):
                d = datos.setdefault(prs[pr], {"rondas": {"antes": 0, "despues": 0}, "hallazgos": {"antes": 0, "despues": 0}})
                d["rondas" if kind == "review" else "hallazgos"][_lado(ev, regla["accepted"])] += 1
            elif (kind == "check_run" and regla["check"] and ev.get("rule_id") == rid and ev.get("model") != UNKNOWN
                  and ev.get("outcome") in ("pass", "fail")):
                c = checks.setdefault((ev["model"], ev["harness"]), {"antes": [0, 0], "despues": [0, 0]})[_lado(ev, regla["accepted"])]
                c[1] += 1
                c[0] += ev["outcome"] == "fail"
            elif kind == "deviation" and ev.get("class") in regla["desvios"] and ev.get("task_id") in tarea:
                celda, ts = tarea[ev["task_id"]]
                desvios.setdefault(celda, {"antes": 0, "despues": 0})[_lado({"ts": ts}, regla["accepted"])] += 1
        vacio = {"rondas": {"antes": 0, "despues": 0}, "hallazgos": {"antes": 0, "despues": 0}}
        if not por_rol:   # a cell with check runs and no round is still a row
            for mh in checks:
                datos.setdefault((mh[0], mh[1], None), vacio)
        for celda in desvios:   # and so is a cell with deviations and no round
            datos.setdefault(celda, vacio)
        for clave, d in sorted(datos.items(), key=lambda kv: tuple(str(x) for x in kv[0])):
            rondas = d["rondas"]["antes"] + d["rondas"]["despues"]
            antes = (d["rondas"]["antes"], d["hallazgos"]["antes"])
            despues = (d["rondas"]["despues"], d["hallazgos"]["despues"])
            tc = tareas.get(clave, {"antes": 0, "despues": 0})
            dv = desvios.get(clave, {"antes": 0, "despues": 0})
            filas.append({"rule": rid, "model": clave[0], "harness": clave[1], "role": clave[2], "rounds": rondas,
                          "antes": antes, "despues": despues,
                          "check": checks.get((clave[0], clave[1]), {"antes": [0, 0], "despues": [0, 0]}) if regla["check"] else None,
                          "desvios": ({"antes": (tc["antes"], dv["antes"]), "despues": (tc["despues"], dv["despues"])}
                                      if regla["desvios"] else None),
                          "verdict": _veredicto(rondas, antes, despues)})
    return filas, fuera, avisos


def _tasa_texto(par):
    rondas, hall = par
    return f"{float(Fraction(hall, rondas)):.2f} ({rondas})" if rondas else "- (0)"


def _check_texto(check):
    if check is None:
        return "-"
    (fa, ca), (fd, cd) = check["antes"], check["despues"]
    return f"{fa}/{ca} -> {fd}/{cd}"


def _desvios_texto(d):
    """The deviations per implementer task, before -> after; a cell with fewer than 20 tasks (both sides) is small sample."""
    if d is None:
        return "-"
    (ta, da), (td, dd) = d["antes"], d["despues"]
    if ta + td < MIN_RONDAS:
        return "small sample"
    return f"{_tasa_texto((ta, da))} -> {_tasa_texto((td, dd))}"


def _celdas_fila(f, por_rol):
    return ([f["rule"], f["model"], f["harness"]] + ([f["role"]] if por_rol else [])
            + [str(f["rounds"]), _tasa_texto(f["antes"]), _tasa_texto(f["despues"]), _check_texto(f["check"]),
               _desvios_texto(f["desvios"]), f["verdict"]])


def _titulos(por_rol):
    return (["rule", "model", "harness"] + (["role"] if por_rol else [])
            + ["rounds", "before", "after", "check fails", "deviations", "verdict"])


def texto(filas, fuera, sin_medir, por_rol, avisos):
    """The table of the terminal: columns separated by two spaces (the verdict is the last one)."""
    tabla = [_titulos(por_rol)] + [_celdas_fila(f, por_rol) for f in filas]
    anchos = [max(len(r[i]) for r in tabla) for i in range(len(tabla[0]))]
    lineas = ["  ".join(c.ljust(anchos[i]) for i, c in enumerate(r)).rstrip() for r in tabla[:1]]
    lineas += ["  ".join(c.ljust(anchos[i]) for i, c in enumerate(r)).rstrip() for r in tabla[1:]]
    lineas += [""] + _notas(fuera, sin_medir, len(filas), avisos)
    return "\n".join(lineas) + "\n"


def _notas(fuera, sin_medir, n, avisos):
    notas = ["before / after: findings per round of the rule's classes before and after `accepted`, with the rounds in parentheses.",
             f"A cell needs {MIN_RONDAS} rounds; with fewer it says \"small sample\" and gives no verdict. "
             f"\"improves\" is a drop of {int(BAJA * 100)}% or more in findings per round.",
             "deviations: the mapped types of the rule's classes per implementer task, before -> after `accepted` (by the task's day), "
             "with the tasks in parentheses. The verdict does not use them. Under "
             f"{MIN_RONDAS} tasks in the cell (both sides together): \"small sample\"."]
    if not n:
        notas.insert(0, "No rounds: nothing in the store joins a review to its implementer yet.")
    if fuera:
        notas.append(f"{fuera} PR(s) have an implementer whose model is not known: they count towards no cell.")
    if sin_medir:
        notas.append("Rules without an `accepted` date (not measured): " + ", ".join(sin_medir) + ".")
    if avisos["sin_clase"]:
        notas.append("Deviation types with no class (not measured: they go in a `deviations` list of barrilete-rules' classes.yml): "
                     + ", ".join(f"{t} ({k})" for t, k in sorted(avisos["sin_clase"].items(), key=lambda kv: str(kv[0]))) + ".")
    if avisos["sin_tarea"]:
        notas.append(f"{avisos['sin_tarea']} mapped deviation(s) not joined to a task of a cell (no task_id, or a task with no known "
                     "implementer): they count towards no cell.")
    return notas


def pagina(filas, fuera, sin_medir, por_rol, generado, avisos):
    """The report as one standalone HTML page."""
    cabeza = "".join(f"<th>{html.escape(t)}</th>" for t in _titulos(por_rol))
    cuerpo = "".join(
        "<tr class=\"v-" + html.escape(f["verdict"].replace(" ", "-")) + "\">"
        + "".join(f"<td>{html.escape(c)}</td>" for c in _celdas_fila(f, por_rol)) + "</tr>" for f in filas)
    notas = "".join(f"<li>{html.escape(n)}</li>" for n in _notas(fuera, sin_medir, len(filas), avisos))
    return f"""<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>Rule effect per cell</title>
<style>
:root {{ --bg: #fff; --fg: #1a1a1a; --mut: #666; --line: #ddd; --ok: #0a7a3d; --warn: #9a6700; --bad: #b42318; }}
@media (prefers-color-scheme: dark) {{ :root {{ --bg: #16181c; --fg: #e8e8e8; --mut: #9aa0a6; --line: #333; --ok: #4ac07a; --warn: #e0b341; --bad: #f08a80; }} }}
body {{ background: var(--bg); color: var(--fg); font: 15px/1.5 system-ui, sans-serif; margin: 0; padding: 24px 16px; }}
main {{ max-width: 1000px; margin: 0 auto; }}
h1 {{ font-size: 1.4rem; }} p, li {{ color: var(--mut); }}
.scroll {{ overflow-x: auto; }}
table {{ border-collapse: collapse; width: 100%; }}
th, td {{ text-align: left; padding: 6px 10px; border-bottom: 1px solid var(--line); white-space: nowrap; }}
.v-improves td:last-child {{ color: var(--ok); font-weight: 600; }}
.v-no-effect td:last-child {{ color: var(--bad); font-weight: 600; }}
.v-small-sample td:last-child, .v-no-baseline td:last-child {{ color: var(--warn); }}
</style></head><body><main>
<h1>Rule effect per cell</h1>
<p>Rule × model × harness{" × role" if por_rol else ""} of the implementer of the PR (kit/ADR-012 D12, ADR-007 D5). Generated {html.escape(generado)}.</p>
<div class="scroll"><table><thead><tr>{cabeza}</tr></thead><tbody>{cuerpo}</tbody></table></div>
<ul>{notas}</ul>
</main></body></html>
"""


def leer_eventos(texto_jsonl, valido):
    """The events of a store that `valido` (learning.problemas) accepts: a legacy v0 line, one that is not valid JSON or one with
    a field of the wrong form is skipped, so a bad line never takes the report down."""
    eventos = []
    for linea in texto_jsonl.splitlines():
        try:
            ev = json.loads(linea)
        except ValueError:
            continue
        if isinstance(ev, dict) and ev.get("v") == 1 and not valido(ev):
            eventos.append(ev)
    return eventos
