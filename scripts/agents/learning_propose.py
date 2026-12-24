"""Rule proposals and the silent-stream alert of a project's store (kit/ADR-012 D10, #431). Used by `learning.py propose`.

A class repeats when its events in VENTANA_DIAS days (14) come from UMBRAL (3) or more distinct units. A unit is the event's PR, or
its task_id when it has no PR (#431: the owner's decision, the task counts as a PR); an event with neither does not count. A
`finding` names its class, and a `deviation` counts for the class its type maps to in the `deviations` lists of classes.yml (ADR-007 D5). `other` is reserved and never
repeats. The events of an A/B run (its task_id is in an `ab_run`) are an experiment and do not count. For each class that repeats, the command writes .barrilete/rules/<class>-observed.md with status: proposed, its
evidence (only the day, the kind, the deviation type and the PR of each event: never text) and the class in `classes`. It never
overwrites a file that is already there, and it writes nothing else. Opening the PR to the project is the weekly automation's job
(ADR-012 D10), not this module's: the person accepts a proposal by merging that PR.

The silent-stream alert says so when the project has commits in the last SILENCIO_DIAS (3) days and no learning event in that span.
"""
import datetime as dt

VENTANA_DIAS = 14
UMBRAL = 3
SILENCIO_DIAS = 3


def ahora_utc():
    return dt.datetime.now(dt.timezone.utc)


def inicio_silencio(ahora):
    """The first moment of the silent-stream span, as git's --since takes it."""
    return (ahora - dt.timedelta(days=SILENCIO_DIAS)).strftime("%Y-%m-%dT%H:%M:%SZ")


def fecha(ts):
    """The moment of an event's ts (`YYYY-MM-DDTHH:MM:SS[.ffffff]Z`, UTC; the validator has already checked its form)."""
    return dt.datetime.strptime(ts[:19], "%Y-%m-%dT%H:%M:%S").replace(tzinfo=dt.timezone.utc)


def unidad(ev):
    """What an event counts as: ("pr", n), or else ("task", task_id); None when it has neither."""
    if "pr" in ev:
        return ("pr", ev["pr"])
    if "task_id" in ev:
        return ("task", ev["task_id"])
    return None


def repetidas(eventos, mapeo, ahora, validas):
    """{class id: [its events in the window that have a unit]} for the classes that repeat, in UMBRAL distinct units. `mapeo` is
    {deviation type: class id}; `validas` the ids of classes.yml: the store only checks the form of a class, so a finding can name
    one the project does not list. The events of the runs of an A/B (#433: their task_id is in an `ab_run`) do not count."""
    desde = ahora - dt.timedelta(days=VENTANA_DIAS)
    por_clase = {}
    ab = {e["task_id"] for e in eventos if e.get("kind") == "ab_run" and "task_id" in e}
    for ev in eventos:
        if fecha(ev["ts"]) < desde or unidad(ev) is None or ev.get("task_id") in ab:
            continue
        if ev.get("kind") == "finding":
            clase = ev.get("class")
        elif ev.get("kind") == "deviation":
            clase = mapeo.get(ev.get("class"))
        else:
            continue
        if clase in validas and clase != "other":
            por_clase.setdefault(clase, []).append(ev)
    return {c: sorted(evs, key=lambda e: e["ts"]) for c, evs in por_clase.items()
            if len({unidad(e) for e in evs}) >= UMBRAL}


def contenido(clase, evs):
    """The file of a proposal. The first line after the frontmatter is the rule itself, so it says the person still has to write it."""
    evidencia = []
    for ev in evs:
        linea = f"- {ev['ts'][:10]} {ev['kind']}"
        if ev["kind"] == "deviation":
            linea += f" {ev['class']}"
        if "pr" in ev:
            linea += f" pr #{ev['pr']}"
        elif "task_id" in ev:
            linea += f" task {ev['task_id']}"
        evidencia.append(linea)
    return "\n".join([
        "---",
        f"id: {clase}-observed",
        "status: proposed",
        "origin: observed",
        "applies_to: implementer",
        'scope: "*"',
        f"classes: [{clase}]",
        "---",
        "TODO: write the rule in one line (the person does it).",
        "",
        f"Proposed by `learning.py propose` (kit/ADR-012 D10): the class `{clase}` repeated {len(evs)} times in "
        f"{VENTANA_DIAS} days. To accept it, set `status: accepted` and write the why below the rule, in the PR that adds this "
        "file, and merge it: the person decides.",
        "",
        "Evidence (metadata only, from the project's learning store):",
        *evidencia,
        "",
    ])


def propuestas(eventos, mapeo, ahora, validas):
    """[(id, text of its file)] of the classes that repeat, in order. It writes nothing: the caller prints them or writes them."""
    return [(f"{clase}-observed", contenido(clase, evs))
            for clase, evs in sorted(repetidas(eventos, mapeo, ahora, validas).items())]


def silencio(eventos, commits, ahora):
    """The alert text when there are commits in the last SILENCIO_DIAS days and no event in that span; None otherwise."""
    if commits <= 0:
        return None
    desde = ahora - dt.timedelta(days=SILENCIO_DIAS)
    if any(fecha(ev["ts"]) >= desde for ev in eventos):
        return None
    return (f"silent stream: {commits} commit(s) in the last {SILENCIO_DIAS} days and no learning event in that span; "
            "check that the agents write their events (learning.py validate, and the store in .barrilete/learning.json)")
