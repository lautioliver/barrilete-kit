#!/usr/bin/env python3
"""Learning events of the project (ADR-007): the v1 event, its validator and the store that keeps it.

The event (ADR-007 D3, documented in docs/agents/learning-event.md) is one JSON line with only the fields of the table in
CAMPOS: no free text, nothing that is not in the table. `v`, `ts`, `project`, `kind`, `model` and `harness` are required;
an emitter that cannot know the model or the harness writes `unknown`, it never guesses. The model and the provider come
from BK_MODEL and BK_PROVIDER or, without them, from BARRILETE_MODEL and BARRILETE_PROVIDER (what `bk` exports); the harness,
from BK_HARNESS or, if it is unset or empty, `claude-code` with CLAUDECODE=1. An Orca worker has no variable that reaches its
hooks and later shells (kit/ADR-012 D11), so without BK_MODEL or BARRILETE_MODEL the model is the first line of the file
`barrilete-model` in the git dir of the checkout where it runs (`git rev-parse --absolute-git-dir`: one per worktree, never
committed), which the worker writes first; without it, or if it is not a model id, `unknown`. In the same way, without
BK_TASK_DIR an event takes its `task_id` from the file `barrilete-task-id` of that git dir, if it holds an Orca task id.

Where it goes (D2) is said by .barrilete/learning.json of the main checkout (also from a worktree), {"store": "local"} or
{"store": "branch"}; without the file, local:
  local   .barrilete/learning/events.jsonl of the main checkout (also from a worktree); the folder ignores itself.
  branch  the data branch agents/learning: each write is one plumbing commit on the local branch, without touching the
          working branch, the index or the tree. `push` uploads it (joining the lines if the remote moved); emit never goes
          to the network.

rules_ref (D6): "<12 of the rules.lock SHA>.<12 of the sha256 of the generated sections the role reads>" (the rules block of
AGENTS.md and the one of .claude/agents/<role>.md). It goes in the events of a `bk` agent (BK_TASK_DIR) and in the task_end of
an Orca worker (`emit task_end task_id=<Orca task id> role=<role>`, which worker-done.sh runs; kit/ADR-012 D11), and never
without rules.lock. It is always computed, never given by hand.

Usage:
  learning.py validate <events.jsonl>    # exits with 3 and says the line of each broken event; v0 lines of #323 are legacy
  learning.py emit <kind> [field=value…] # adds model, harness, provider, project and the task's fields; 3 if invalid,
                                         # 64 with a field that is not the event's own: only ts, pr,
                                         # area, role, class, rule_id, outcome, evidence_ref (role/pr not in a bk task),
                                         # and task_id in a task_end outside a bk task (an Orca worker)
  learning.py push                       # store branch: uploads agents/learning to origin
  learning.py emit-findings <pr> <review.md>
                                         # one `finding` per tagged finding of a published review (kit/ADR-012 D10):
                                         # each line that starts with `[class]` (after a list marker, number or bold) and
                                         # whose class is in docs/agents/classes.yml or is `other`; only class and pr
                                         # are written, never the text or the path. 64 (and nothing written) with a class
                                         # that is not listed, a pr that is not a number or a file that cannot be read.
                                         # It also writes one `review` event (only the pr: the round the report counts), even
                                         # when the review has no tags. Whoever publishes the review runs it, once, at that moment
  learning.py report [--html <file>] [--by role] [--url <git url of barrilete-rules>]
                                         # the effect of each rule per cell (rule x model x harness of the PR's implementer):
                                         # findings per round before/after `accepted`, the failure rate of its check and the mapped
                                         # deviations per implementer task (#434). It reads the store, rules.lock (barrilete-rules
                                         # at that SHA, cloned) and .barrilete/rules/. Under 20 rounds (tasks, for deviations) a
                                         # cell says "small sample" and gives no verdict. Table on stdout; --html also
                                         # writes a page; --by role adds the role of the implementer to the cell. Writes no event.
                                         # See scripts/agents/learning_report.py
  learning.py propose [--out <dir>]      # the draft rule of each class that repeats (3 distinct units in 14 days, a unit being a PR or, with no PR, a task_id; kit/ADR-012
                                         # D10): printed on stdout, or written as <dir>/<class>-observed.md with --out. It writes
                                         # nothing into the checkout and no event, and skips a rule already in .barrilete/rules
                                         # (it is reported as already there). The alert when the project has commits in the last
                                         # 3 days and no event in that span. The PR is the weekly automation's job (ADR-012 D10).
                                         # See scripts/agents/learning_propose.py
  learning.py ab spec|read|discard <rule-id> …
                                         # the A/B of a rule over tasks from the project's git (#433): `spec` writes one worktree
                                         # and spec per run (with and without the rule), `read` judges them, writes `ab_run` and
                                         # `ab_test` events and removes the worktrees. See scripts/agents/learning_ab.py
  learning.py rules-ref [role]           # prints the rules_ref of that role (1 without rules.lock)
Exit status: 0 ok; 1 nothing to print (rules-ref without lock) or a git failure in push; 3 an invalid event or
learning.json; 64 invalid usage.
"""
import hashlib
import json
import os
import re
import subprocess
import sys
import time

RAMA = "agents/learning"
REF = "refs/heads/" + RAMA
REMOTO = "origin"
ARCHIVO = "events.jsonl"
BEGIN, END = "<!-- rules:begin", "<!-- rules:end -->"

SLUG = r"[a-z0-9]+(?:-[a-z0-9]+)*"
ORCA_TASK = r"task_[a-z0-9]{1,40}"
TOKEN = r"[A-Za-z0-9][A-Za-z0-9._:/@+-]{0,99}"   # a model id (claude-sonnet-5-5, gpt-5.1, openai/gpt-4o): no spaces
TERMINALES = ("completed", "failed", "incomplete", "cancelled")   # ADR-005 D3
OUTCOMES = {"check_run": ("pass", "fail", "skipped"), "task_end": TERMINALES, "deviation": (), "finding": (), "review": (), "ab_run": ("pass", "fail"),
            "ab_test": ("signal", "no-signal")}


def _entero(x):
    return isinstance(x, int) and not isinstance(x, bool)


def _patron(regex):
    r = re.compile(regex)
    return lambda x: isinstance(x, str) and r.fullmatch(x) is not None


# evidence_ref: `push` publishes the store, and that is where a webhook or a token travels. So a URL is valid only if it is
# one of these, and anything else (another host, http, a port, user, query, `%`, `=`) is not. Each piece is a fixed class with
# no nested quantifier, so a hostile input is rejected in linear time.
_OWNER = r"[A-Za-z0-9][A-Za-z0-9-]{0,38}"
_REPO = r"(?!\.+/)[A-Za-z0-9._-]{1,100}"
_SHA = r"[0-9a-f]{7,40}"
_SEG = r"(?!\.{1,2}(?:/|#|\Z))[A-Za-z0-9._~-]{1,100}"   # the class of a local path, without `/`, `.` or `..`
_URL_GITHUB = re.compile(
    rf"https://github\.com/{_OWNER}/{_REPO}/(?:"
    rf"(?:pull|issues)/[0-9]{{1,10}}(?:#(?:issuecomment-|discussion_r)[0-9]{{1,20}})?"
    rf"|blob/{_SHA}/(?=[^#]{{1,300}}(?:#|\Z)){_SEG}(?:/{_SEG})*(?:#L[0-9]{{1,7}}(?:-L[0-9]{{1,7}})?)?"
    rf"|commit/{_SHA})")
_RUTA_LOCAL = re.compile(r"[A-Za-z0-9._~/-]{1,300}")


def evidencia(x):
    """Whether a value is a valid evidence_ref: a local path or a URL of the list of ADR-007 D3."""
    if "://" in x:   # anything with a scheme is a URL and has to be on the list; the rest is judged as a local path
        return _URL_GITHUB.fullmatch(x) is not None
    return _RUTA_LOCAL.fullmatch(x) is not None


# The table of ADR-007 D3. Each value is checked against its form: a field of the table with free text inside is rejected.
CAMPOS = {
    "v": lambda x: _entero(x) and x == 1,
    "ts": _patron(r"\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d{1,6})?Z"),
    "project": _patron(r"[A-Za-z0-9._-]{1,100}"),
    "task_id": _patron(rf"{SLUG}|{ORCA_TASK}"),   # the ADR-005 one, or an Orca task id (task_36acabee2e54)
    "pr": lambda x: _entero(x) and x > 0,
    "provider": _patron(SLUG),
    "model": _patron(TOKEN),
    "harness": _patron(SLUG),
    "area": _patron(SLUG),
    "role": _patron(SLUG),
    "kind": lambda x: isinstance(x, str) and x in OUTCOMES,
    "class": _patron(SLUG),
    "rule_id": _patron(SLUG),
    "outcome": _patron(SLUG),   # which values depends on kind: see problemas()
    # A local path, or one of the GitHub URLs of the list in ADR-007 D3 (amended in #348): see evidencia().
    "evidence_ref": lambda x: isinstance(x, str) and evidencia(x),
    "rules_ref": _patron(r"[0-9a-f]{12}\.[0-9a-f]{12}"),
    # Of an ab_run only (#433): the side of the A/B and what the run spent, from the usage of its transcript.
    "arm": lambda x: x in ("with", "without"),
    "tokens_in": lambda x: _entero(x) and x >= 0,
    "tokens_out": lambda x: _entero(x) and x >= 0,
}
OBLIGATORIOS = ("v", "ts", "project", "kind", "model", "harness")
# What `emit field=value` can set: the event's own fields. The rest says who emits it (contexto()) and is never set by hand.
PROPIOS = ("ts", "pr", "area", "role", "class", "rule_id", "outcome", "evidence_ref")


class UsoError(Exception):
    """A usage error (64): main() answers it before LearningError (3), which it is not a subclass of."""


class LearningError(Exception):
    """An event or a store that cannot be written. The message never carries the event's values."""


def problemas(ev):
    """The problems of an event (empty list if it is valid). They name the field, never its value."""
    if not isinstance(ev, dict):
        return ["it is not a JSON object"]
    p = [f"field {k!r} is not in the event table (ADR-007 D3)" for k in ev if k not in CAMPOS]
    p += [f"missing required field {k!r}" for k in OBLIGATORIOS if k not in ev]
    p += [f"field {k!r} does not have the form of the table" for k in ev if k in CAMPOS and not CAMPOS[k](ev[k])]
    kind = ev.get("kind")
    if kind != "ab_run":
        p += [f"field {k!r} goes only in an ab_run" for k in ("arm", "tokens_in", "tokens_out") if k in ev]
    if isinstance(kind, str) and kind in OUTCOMES:
        validos = OUTCOMES[kind]
        if not validos and "outcome" in ev:
            p.append(f"a {kind} carries no outcome")
        elif validos and ev.get("outcome") not in validos:
            p.append(f"the outcome of a {kind} is one of {', '.join(validos)}")
    return p


# The check_run of verify.py before v1 (#323, schema v0). Stores written then keep those lines: `validate` counts them as
# legacy instead of broken, but only with exactly that shape (no other field, no free text).
V0 = {
    "v": lambda x: _entero(x) and x == 0,
    "ts": CAMPOS["ts"],
    "kind": lambda x: x == "check_run",
    "check": _patron(SLUG),
    "rule_id": _patron(SLUG),
    "outcome": lambda x: x in OUTCOMES["check_run"],
    "branch": _patron(r"(?!.*\.\.)[\w./@+#-]{1,200}"),   # the characters of a branch name (v0 wrote any): letters, ñ too
    "task_id": _patron(SLUG),
    "harness": _patron(SLUG),
}
V0_OBLIGATORIOS = ("v", "ts", "kind", "check", "rule_id", "outcome")


def es_v0(ev):
    """Whether it is a legacy v0 check_run line of #323."""
    return (isinstance(ev, dict) and all(k in V0 and V0[k](x) for k, x in ev.items())
            and all(k in ev for k in V0_OBLIGATORIOS))


def validar_archivo(ruta):
    """(number of valid events, ["line n: problem", …], number of legacy v0 lines)."""
    ok, errores, heredadas = 0, [], 0
    with open(ruta, encoding="utf-8") as fh:
        for n, linea in enumerate(fh, 1):
            if not linea.strip():
                continue
            try:
                ev = json.loads(linea)
            except ValueError:
                errores.append(f"line {n}: it is not JSON")
                continue
            if es_v0(ev):
                heredadas += 1
                continue
            pr = problemas(ev)
            errores += [f"line {n}: {x}" for x in pr]
            ok += not pr
    return ok, errores, heredadas


# --- git ---

def _git(*args, cwd=None, entrada=None, env=None):
    return subprocess.run(["git", *args], cwd=cwd, input=entrada, capture_output=True, text=True, env=env)


def _salida(*args, cwd=None, entrada=None, env=None):
    r = _git(*args, cwd=cwd, entrada=entrada, env=env)
    if r.returncode != 0:
        raise LearningError(f"git {args[0]} failed: {r.stderr.strip().splitlines()[-1:] or ['?']}")
    return r.stdout.strip()


def raiz(cwd=None):
    """The toplevel of the checkout where it runs (a worktree, if it is one)."""
    r = _git("rev-parse", "--show-toplevel", cwd=cwd)
    if r.returncode != 0 or not r.stdout.strip():
        raise LearningError("not inside a git repository")
    return r.stdout.strip()


def raiz_principal(cwd=None):
    """The main checkout: from a worktree the events go there, because the worktree is deleted when the agent finishes."""
    r = _git("rev-parse", "--path-format=absolute", "--git-common-dir", cwd=cwd)
    comun = r.stdout.strip()
    if r.returncode == 0 and os.path.basename(comun) == ".git":
        return os.path.dirname(comun)
    return raiz(cwd)


def dir_comun(cwd=None):
    return _salida("rev-parse", "--path-format=absolute", "--git-common-dir", cwd=cwd)


def proyecto(cwd=None):
    """The repo name: the one of origin's URL, or else the folder of the main checkout."""
    r = _git("remote", "get-url", REMOTO, cwd=cwd)
    url = r.stdout.strip().rstrip("/") if r.returncode == 0 else ""
    nombre = re.split(r"[/:]", url)[-1] if url else os.path.basename(raiz_principal(cwd))
    nombre = nombre[:-4] if nombre.endswith(".git") else nombre
    # A folder like "mi proyecto" or "año" would make every event invalid: what is outside the table's form becomes "-"
    return re.sub(r"[^A-Za-z0-9._-]+", "-", nombre)[:100] or "unknown"


def store(cwd=None):
    # The main checkout's, where the local store writes: a worktree with an old copy would split the events in two stores
    ruta = os.path.join(raiz_principal(cwd), ".barrilete", "learning.json")
    if not os.path.exists(ruta):
        return "local"
    try:
        with open(ruta, encoding="utf-8") as fh:
            datos = json.load(fh)
    except (OSError, ValueError) as e:
        raise LearningError(f".barrilete/learning.json cannot be read ({e.__class__.__name__})")
    valor = datos.get("store", "local") if isinstance(datos, dict) else None
    if valor not in ("local", "branch"):
        raise LearningError('.barrilete/learning.json: "store" is "local" or "branch"')
    return valor


# --- the context of an event: who emits it, never guessed ---

def tarea():
    """task.json of the `bk` task (BK_TASK_DIR, ADR-005), or {} if there is none or it cannot be read."""
    d = os.environ.get("BK_TASK_DIR")
    if not d:
        return {}
    try:
        with open(os.path.join(d, "task.json"), encoding="utf-8") as fh:
            datos = json.load(fh)
    except (OSError, ValueError):
        return {}
    return datos if isinstance(datos, dict) else {}


def _bloque(ruta):
    try:
        with open(ruta, encoding="utf-8") as fh:
            texto = fh.read()
    except OSError:
        return ""
    i = texto.find(BEGIN)
    j = texto.find(END, i) if i >= 0 else -1
    return texto[i:j + len(END)] if j >= 0 else ""


def rules_ref(rol=None, cwd=None):
    """<12 of the rules.lock SHA>.<12 of the sha256 of the generated sections the role reads>, or None without a lock."""
    base = raiz(cwd)
    try:
        with open(os.path.join(base, ".barrilete", "rules.lock"), encoding="utf-8") as fh:
            lock = fh.read()
    except OSError:
        return None
    m = re.search(r"^sha=([0-9a-f]{12,64})\s*$", lock, re.M)
    if not m:
        return None
    partes = [("AGENTS.md", _bloque(os.path.join(base, "AGENTS.md")))]
    if rol and re.fullmatch(SLUG, rol):
        nombre = f".claude/agents/{rol}.md"
        partes.append((nombre, _bloque(os.path.join(base, nombre))))
    h = hashlib.sha256("".join(f"{n}\0{b}\0" for n, b in partes).encode("utf-8")).hexdigest()
    return f"{m.group(1)[:12]}.{h[:12]}"


def del_worktree(nombre, cwd=None):
    """The first line of a file an Orca worker wrote in the git dir of its checkout (one per worktree): `barrilete-model`
    or `barrilete-task-id`. "" if there is none. No variable reaches the hooks or the later shells of an Orca worker
    (kit/ADR-012 D11)."""
    try:
        r = _git("rev-parse", "--absolute-git-dir", cwd=cwd)
        if r.returncode != 0:
            return ""
        with open(os.path.join(r.stdout.strip(), nombre), encoding="utf-8") as fh:
            return fh.readline(200).strip()
    except (OSError, ValueError):
        return ""


def contexto(cwd=None):
    """The fields every event of this process shares: project, model, harness, provider and, inside a `bk` task, the task's."""
    ctx = {"v": 1, "project": proyecto(cwd)}
    model = os.environ.get("BK_MODEL") or os.environ.get("BARRILETE_MODEL") or del_worktree("barrilete-model", cwd)   # bk exports BARRILETE_*
    ctx["model"] = model if CAMPOS["model"](model) else "unknown"
    harness = os.environ.get("BK_HARNESS")
    if harness:   # set and not empty: it is the only source, and an invalid one is unknown (not claude-code)
        ctx["harness"] = harness if CAMPOS["harness"](harness) else "unknown"
    else:
        ctx["harness"] = "claude-code" if os.environ.get("CLAUDECODE") == "1" else "unknown"
    provider = os.environ.get("BK_PROVIDER") or os.environ.get("BARRILETE_PROVIDER", "")
    if CAMPOS["provider"](provider):
        ctx["provider"] = provider
    t = tarea()
    for campo, clave in (("task_id", "id"), ("role", "role"), ("pr", "pr")):
        if CAMPOS[campo](t.get(clave)):
            ctx[campo] = t[clave]
    if t:
        ref = rules_ref(ctx.get("role"), cwd)
        if ref:
            ctx["rules_ref"] = ref
    return ctx


def ahora():
    return time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())


# --- the stores ---

def _escribir_local(lineas, cwd):
    carpeta = os.path.join(raiz_principal(cwd), ".barrilete", "learning")
    try:
        os.makedirs(carpeta, exist_ok=True)
        ignorar = os.path.join(carpeta, ".gitignore")
        if not os.path.exists(ignorar):   # it ignores itself, even if the project's .gitignore lacks the line
            with open(ignorar, "w", encoding="utf-8") as fh:
                fh.write("# Generated by scripts/agents/learning.py: the learning store never goes into the repo.\n*\n")
        with open(os.path.join(carpeta, ARCHIVO), "a", encoding="utf-8") as fh:
            fh.write(lineas)
    except OSError as e:
        raise LearningError(f"could not write in {carpeta}: {e.strerror or e}")


def _env_commit(cwd):
    """The environment for commit-tree: the person's identity if git has one, a fixed one otherwise (a hook has no prompt)."""
    env = dict(os.environ)
    if _git("var", "GIT_COMMITTER_IDENT", cwd=cwd).returncode != 0:
        for k in ("GIT_AUTHOR", "GIT_COMMITTER"):
            env[f"{k}_NAME"], env[f"{k}_EMAIL"] = "barrilete learning", "learning@barrilete.invalid"
    return env


def _contenido(rev, cwd):
    r = _git("cat-file", "-p", f"{rev}:{ARCHIVO}", cwd=cwd)
    return r.stdout if r.returncode == 0 else ""


def _commit(contenido, padres, mensaje, cwd):
    """A commit with the parents' tree (of the first one) and events.jsonl replaced. Never touches the index or the tree."""
    entradas = []
    if padres:
        entradas = [e for e in _salida("ls-tree", "-z", padres[0], cwd=cwd).split("\0")
                    if e and e.split("\t", 1)[-1] != ARCHIVO]
    blob = _salida("hash-object", "-w", "--stdin", cwd=cwd, entrada=contenido)
    entradas.append(f"100644 blob {blob}\t{ARCHIVO}")
    arbol = _salida("mktree", "-z", cwd=cwd, entrada="".join(e + "\0" for e in entradas))
    args = ["commit-tree", "--no-gpg-sign", arbol, "-m", mensaje]
    for p in padres:
        args += ["-p", p]
    return _salida(*args, cwd=cwd, env=_env_commit(cwd))


def _rev(ref, cwd):
    r = _git("rev-parse", "-q", "--verify", f"{ref}^{{commit}}", cwd=cwd)
    return r.stdout.strip() if r.returncode == 0 else None


def _escribir_rama(lineas, cwd, intentos=5):
    """One commit on agents/learning with the new lines. The ref moves only if nobody moved it meanwhile (update-ref with
    the old value); if someone did, it tries again over the new tip."""
    for _ in range(intentos):
        padre = _rev(REF, cwd)
        base = padre or _rev(f"refs/remotes/{REMOTO}/{RAMA}", cwd)   # a fresh clone continues the remote's history
        contenido = _contenido(base, cwd) if base else ""
        if contenido and not contenido.endswith("\n"):
            contenido += "\n"
        nuevo = _commit(contenido + lineas, [base] if base else [], "learning: add events", cwd)
        if _git("update-ref", REF, nuevo, padre or "", cwd=cwd).returncode == 0:
            return
    raise LearningError(f"{RAMA} kept moving while writing")


def escribir(eventos, cwd=None):
    """Validates the events and writes them, all in one write (one line each, one commit with store branch)."""
    for ev in eventos:
        p = problemas(ev)
        if p:
            raise LearningError("invalid event: " + "; ".join(p))
    if not eventos:
        return
    lineas = "".join(json.dumps(ev, ensure_ascii=False, sort_keys=True) + "\n" for ev in eventos)
    if store(cwd) == "branch":
        _escribir_rama(lineas, cwd)
    else:
        _escribir_local(lineas, cwd)


def _de_worker(kind, campos, ctx):
    """An Orca worker's task_end (kit/ADR-012 D11): it carries its own task_id, and there is no bk task."""
    return kind == "task_end" and "task_id" in campos and "task_id" not in ctx


def ajenos(campos, ctx, kind=None):
    """The given fields that are not the event's own: outside PROPIOS, or already set by the context (role and pr in a `bk`
    task come from task.json, and rules_ref is the one of that role). task_id is the event's own only in the task_end of an
    Orca worker, which is not in a `bk` task."""
    propios = PROPIOS + ("task_id",) if kind == "task_end" else PROPIOS
    return sorted(k for k in campos if k not in propios or k in ctx)


def evento(kind, campos=None, ctx=None, cwd=None):
    """An event of this kind with the shared context, ts and the given fields, which never overwrite the context."""
    ev = dict(ctx if ctx is not None else contexto(cwd))
    campos = campos or {}
    malos = ajenos(campos, ev, kind)
    if malos:
        raise LearningError(f"fields that are not the event's own: {', '.join(malos)}")
    worker = _de_worker(kind, campos, ev)
    ev.update({"ts": ahora(), "kind": kind})
    ev.update(campos)
    # An Orca worker's task id (kit/ADR-012 D11): only outside a bk task, and the task_id a task_end is given wins. Only the
    # Orca form: a stray file must not invalidate the event.
    if "task_id" not in ev and not os.environ.get("BK_TASK_DIR"):
        tid = del_worktree("barrilete-task-id", cwd)
        if re.fullmatch(ORCA_TASK, tid):
            ev["task_id"] = tid
    if worker and campos.get("role"):
        ref = rules_ref(campos["role"], cwd)   # the same function and format as for a bk agent (ADR-007 D6)
        if ref:
            ev["rules_ref"] = ref
    return ev


# --- emit-findings: the tagged findings of a published review (kit/ADR-012 D10) ---

ETIQUETA = re.compile(r"^\s*(?:(?:[-*+]|\d+[.)])\s+)?(?:\*\*|__)?\[(" + SLUG + r")\](?=\s|\*\*|__|$)")


def clases(cwd=None):
    """The ids of docs/agents/classes.yml (ADR-006 D4) plus the reserved `other`."""
    ruta = os.path.join(raiz(cwd), "docs", "agents", "classes.yml")
    with open(ruta, encoding="utf-8-sig") as f:
        ids = re.findall(r"^- id: (" + SLUG + r")\s*$", f.read(), re.M)
    return set(ids) | {"other"}


def _sin_checkbox(m):
    return m and m.group(1) not in ("x", "X")


def hallazgos(ruta, cwd=None):
    """The classes of the tagged findings of a review file, in order. A tag whose class is not listed is an error."""
    try:
        validas = clases(cwd)
    except (OSError, ValueError) as e:
        raise UsoError(f"cannot read docs/agents/classes.yml: {e.__class__.__name__}")
    try:
        with open(ruta, encoding="utf-8") as f:
            lineas = f.read().splitlines()
    except (OSError, ValueError) as e:
        raise UsoError(f"cannot read the review: {e.__class__.__name__}")
    etiquetas = [m.group(1) for m in map(ETIQUETA.match, lineas) if _sin_checkbox(m)]
    malas = sorted(set(etiquetas) - validas)
    if malas:
        raise UsoError(f"classes that are not in docs/agents/classes.yml: {', '.join(malas)}")
    return etiquetas


# --- push: the store branch to origin, joining the lines if the remote moved ---

def _lineas(texto):
    return [x for x in texto.splitlines() if x.strip()]


def push(cwd=None):
    if store(cwd) != "branch":
        return "store is local: there is nothing to push"
    for _ in range(5):
        local = _rev(REF, cwd)
        if not local:
            return f"there is no local {RAMA}: nothing to push"
        r = _git("ls-remote", "--exit-code", REMOTO, REF, cwd=cwd)
        if r.returncode not in (0, 2):
            raise LearningError(f"cannot read {REMOTO}: {r.stderr.strip().splitlines()[-1:] or ['?']}")
        remoto = None
        if r.returncode == 0:
            _salida("fetch", "-q", REMOTO, f"+{REF}:refs/remotes/{REMOTO}/{RAMA}", cwd=cwd)
            remoto = _rev(f"refs/remotes/{REMOTO}/{RAMA}", cwd)
        if remoto == local or (remoto and _git("merge-base", "--is-ancestor", local, remoto, cwd=cwd).returncode == 0):
            if remoto != local:
                _git("update-ref", REF, remoto, local, cwd=cwd)
            return f"{RAMA} is up to date with {REMOTO}"
        destino = local
        if remoto and _git("merge-base", "--is-ancestor", remoto, local, cwd=cwd).returncode != 0:
            # Diverged: the remote's lines, then the ones this clone added after the common point (append-only)
            mb = _git("merge-base", local, remoto, cwd=cwd).stdout.strip()
            base = _lineas(_contenido(mb, cwd)) if mb else []
            mias = _lineas(_contenido(local, cwd))
            vistas = set(base)
            nuevas = mias[len(base):] if mias[:len(base)] == base else [x for x in mias if x not in vistas]
            texto = "".join(x + "\n" for x in _lineas(_contenido(remoto, cwd)) + nuevas)
            destino = _commit(texto, [remoto, local], f"learning: join {RAMA}", cwd)
            if _git("update-ref", REF, destino, local, cwd=cwd).returncode != 0:
                continue   # an emit landed meanwhile: start over
        r = _git("push", "-q", REMOTO, f"{destino}:{REF}", cwd=cwd)
        if r.returncode == 0:
            return f"{RAMA} pushed to {REMOTO}"
        if not re.search(r"\[rejected\]|fetch first|non-fast-forward", r.stderr):
            # Not a race (no auth, a protected ref, a hook): retrying does not fix it, git's reason does
            raise LearningError(f"could not push {RAMA}: {r.stderr.strip() or 'git push failed'}")
    raise LearningError(f"could not push {RAMA}: {REMOTO} kept moving")


# --- report: the effect of each rule per cell (kit/ADR-012 D12), in learning_report.py ---

def eventos_del_store(cwd=None):
    """The text of the store's events.jsonl (the main checkout's file, or the data branch), or "" if there is none."""
    if store(cwd) == "branch":
        rev = _rev(REF, cwd) or _rev(f"refs/remotes/{REMOTO}/{RAMA}", cwd)
        return _contenido(rev, cwd) if rev else ""
    try:
        with open(os.path.join(raiz_principal(cwd), ".barrilete", "learning", ARCHIVO), encoding="utf-8") as fh:
            return fh.read()
    except FileNotFoundError:
        return ""


def informe(args):
    import learning_report as lr
    html, por_rol, url = None, False, None
    args = list(args)
    while args:
        a = args.pop(0)
        if a == "--html" and args:
            html = args.pop(0)
        elif a == "--url" and args:
            url = args.pop(0)
        elif a == "--by" and args:
            if args.pop(0) != "role":
                raise UsoError("--by takes only role")
            por_rol = True
        else:
            raise UsoError("usage: learning.py report [--html <file>] [--by role] [--url <git url of barrilete-rules>]")
    eventos = lr.leer_eventos(eventos_del_store(), problemas)
    medidas, sin_medir, mapeo = lr.reglas(raiz(), url, LearningError)
    filas, fuera, avisos = lr.calcular(eventos, medidas, por_rol, mapeo)
    sys.stdout.write(lr.texto(filas, fuera, sin_medir, por_rol, avisos))
    if html:
        try:
            with open(html, "w", encoding="utf-8") as fh:
                fh.write(lr.pagina(filas, fuera, sin_medir, por_rol, time.strftime("%Y-%m-%d", time.gmtime()), avisos))
        except OSError as e:
            raise LearningError(f"cannot write {html}: {e.__class__.__name__}")
    return 0



# --- propose: the rules a class that repeats proposes, and the silent-stream alert (kit/ADR-012 D10, learning_propose.py) ---

def propuesta(args):
    import learning_propose as lp
    import learning_report as lr
    out = None
    if len(args) == 2 and args[0] == "--out":
        out = args[1]
    elif args:
        raise UsoError("usage: learning.py propose [--out <dir>]")
    store()   # an invalid learning.json is 3, like in emit
    principal = raiz_principal()
    eventos = lr.leer_eventos(eventos_del_store(), problemas)
    mapeo = lr._mapeo_desvios(os.path.join(principal, "docs", "agents", "classes.yml"))
    ahora = lp.ahora_utc()
    r = _git("log", f"--since={lp.inicio_silencio(ahora)}", "--format=%H", cwd=principal)
    commits = len(r.stdout.split()) if r.returncode == 0 else 0   # a repo without commits has none
    try:
        validas = clases()
    except (OSError, ValueError) as e:
        raise UsoError(f"cannot read docs/agents/classes.yml: {e.__class__.__name__}")
    existentes = os.path.join(principal, ".barrilete", "rules")
    if out:
        os.makedirs(out, exist_ok=True)
    repiten = lp.propuestas(eventos, mapeo, ahora, validas)
    for rid, texto in repiten:
        if os.path.exists(os.path.join(existentes, rid + ".md")):
            print(f"already there: {os.path.relpath(os.path.join(existentes, rid + '.md'), principal)}")
        elif out:
            dest = os.path.join(out, rid + ".md")
            try:
                with open(dest, "x", encoding="utf-8") as fh:
                    fh.write(texto)
                print(f"proposed: {dest}")
            except FileExistsError:
                print(f"already there: {dest}")
        else:
            print(f"--- {rid}.md (proposed)")
            print(texto, end="")
    if not repiten:
        print(f"no class repeats ({lp.UMBRAL} times in {lp.VENTANA_DIAS} days)")
    alerta = lp.silencio(eventos, commits, ahora)
    if alerta:
        print(alerta)
    return 0


# --- CLI ---

def _valor(campo, texto):
    return int(texto) if campo == "pr" and re.fullmatch(r"\d{1,9}", texto) else texto


def main(argv):
    if not argv or argv[0] in ("-h", "--help"):
        print(__doc__.strip())
        return 0 if argv else 64
    cmd, args = argv[0], argv[1:]
    try:
        if cmd == "validate" and len(args) == 1:
            ok, errores, heredadas = validar_archivo(args[0])
            for e in errores:
                print(e)
            if errores:
                return 3
            print(f"ok: {ok} event(s)" + (f", {heredadas} legacy v0 line(s) (#323)" if heredadas else ""))
            return 0
        if cmd == "emit" and args:
            campos = {}
            for a in args[1:]:
                k, sep, v = a.partition("=")
                if not sep:
                    print(f"learning.py: {a!r} is not field=value", file=sys.stderr)
                    return 64
                campos[k] = _valor(k, v)
            ctx = contexto()
            malos = ajenos(campos, ctx, args[0])
            if malos:
                print(f"learning.py: emit does not set {', '.join(malos)}: it sets {', '.join(PROPIOS)} (task_id only in a "
                      "task_end of an Orca worker), and inside a bk task not role, pr or task_id (they come from task.json); "
                      "rules_ref is computed", file=sys.stderr)
                return 64
            escribir([evento(args[0], campos, ctx)])
            return 0
        if cmd == "emit-findings" and len(args) == 2:
            if not re.fullmatch(r"[1-9]\d{0,8}", args[0]):
                raise UsoError(f"{args[0]!r} is not a PR number")
            etiquetas = hallazgos(args[1])
            ctx = contexto()
            pr = int(args[0])
            if "pr" in ctx and ctx["pr"] != pr:
                raise UsoError(f"PR {pr} is not the one of this bk task ({ctx['pr']})")
            campos = {} if "pr" in ctx else {"pr": pr}   # inside a bk task the pr already comes from task.json
            # One `review` per published review, with or without findings: it is the round the report counts (kit/ADR-012 D12)
            escribir([evento("review", dict(campos), ctx)] + [evento("finding", {"class": c, **campos}, ctx) for c in etiquetas])
            return 0
        if cmd == "push" and not args:
            store()   # an invalid learning.json is 3, like in emit; only a git failure of the push is 1
            try:
                print(push())
            except LearningError as e:
                print(f"learning.py: {e}", file=sys.stderr)
                return 1
            return 0
        if cmd == "report":
            return informe(args)
        if cmd == "propose":
            return propuesta(args)
        if cmd == "ab":
            import learning_ab
            return learning_ab.main(sys.modules[__name__], args)
        if cmd == "rules-ref" and len(args) <= 1:
            ref = rules_ref(args[0] if args else None)
            if not ref:
                print("learning.py: there is no .barrilete/rules.lock with a sha", file=sys.stderr)
                return 1
            print(ref)
            return 0
    except UsoError as e:
        print(f"learning.py: {e}", file=sys.stderr)
        return 64
    except LearningError as e:
        print(f"learning.py: {e}", file=sys.stderr)
        return 3
    except (OSError, ValueError) as e:   # a file that cannot be read, or is not UTF-8
        print(f"learning.py: {e.__class__.__name__}: {e}", file=sys.stderr)
        return 3
    print(__doc__.strip(), file=sys.stderr)
    return 64


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
