#!/usr/bin/env bash
# shellcheck disable=SC2154,SC2016,SC2319  # out lo asigna tap_run
# Tests de `learning.py report` (#432, ADR-007 D5, ADR-012 D12): el efecto de cada regla por celda (regla × modelo × harness),
# con 20 rondas como mínimo. Sin red: barrilete-rules es un repo git local (--url).
# Uso: bash scripts/agents/test-learning-report.sh
set -uo pipefail
RAIZ=$(cd "$(dirname "$0")/../.." && pwd)
TMP=$(cd "$(mktemp -d "${TMPDIR:-/tmp}/test-learning-report-XXXXXX")" && pwd -P)
# shellcheck source=/dev/null
. "$RAIZ/scripts/agents/tap.sh"
tap_begin "$0"
tap_at_exit "rm -rf \"\$TMP\""
export PYTHONDONTWRITEBYTECODE=1 GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
unset BK_TASK_DIR BK_HARNESS BK_MODEL BK_PROVIDER BARRILETE_MODEL BARRILETE_PROVIDER CLAUDECODE CLAUDE_PROJECT_DIR
out=""

# --- barrilete-rules de mentira: dos reglas aceptadas el 2026-11-10, una con check, y otras que no se miden ---
R="$TMP/rules"
mkdir -p "$R/rules"
regla() { # id estado scope classes [check]
  { printf -- '---\nid: %s\nstatus: %s\napplies_to: implementer\nscope: %s\nclasses: [%s]\naccepted: 2026-11-10\n' "$1" "$2" "$3" "$4"
    [ -z "${5:-}" ] || printf 'check: %s\nfail_message: arreglalo\n' "$5"
    printf -- '---\nTexto de %s.\n' "$1"; } >"$R/rules/$1.md"
}
regla r-docs accepted '"*"' stale-docs
regla r-meta accepted '"*"' pr-metadata pr-metadata
regla r-propuesta proposed '"*"' wrong-command
regla r-ajena accepted '[otro-proyecto]' wrong-command
# classes.yml: guardrail-block cuenta para stale-docs; en-dos-clases está en dos clases y cuenta solo para la primera, stale-docs
# (r-propia es de uncovered-case, la segunda); user-correction no tiene clase (no se mide)
printf -- '- id: stale-docs\n  description: docs\n  deviations: [guardrail-block, en-dos-clases]\n- id: uncovered-case\n  description: caso\n  deviations: [en-dos-clases]\n' >"$R/classes.yml"
git -C "$R" init -q -b main && git -C "$R" add -A && git -C "$R" commit -qm reglas
SHA=$(git -C "$R" rev-parse HEAD)

P="$TMP/proyecto"
mkdir -p "$P/scripts" "$P/.barrilete/rules" "$P/.barrilete/learning"
cp -R "$RAIZ/scripts/agents" "$P/scripts/"
rm -rf "$P/scripts/agents/__pycache__"
printf 'repo=o/barrilete-rules\nsha=%s\n' "$SHA" >"$P/.barrilete/rules.lock"
printf '{"project": "proyecto"}\n' >"$P/.agent-kit.json"
printf -- '---\nid: r-propia\nstatus: accepted\napplies_to: implementer\nscope: "*"\nclasses: [uncovered-case]\naccepted: 2026-11-10\n---\nTexto propio.\n' >"$P/.barrilete/rules/r-propia.md"
git -C "$P" init -q -b main && git -C "$P" add -A && git -C "$P" commit -qm base
cd "$P" || exit 2
L="$P/scripts/agents/learning.py"
EVL="$P/.barrilete/learning/events.jsonl"

# gen.py <celda> …: escribe eventos. Una celda es "modelo:rol:antes:findings_antes:despues:findings_despues[:check]":
# un PR por ronda (task_end del implementer con pr, review y findings de stale-docs; los de review y finding dicen model
# unknown: la celda es la del implementer del PR). Antes = ts antes del 2026-11-10, después = desde esa fecha.
cat >"$TMP/gen.py" <<'PY'
import json, sys
out = open(sys.argv[1], "w")
n = 100
def ev(kind, ts, model, **kw):
    e = {"v": 1, "ts": ts, "project": "proyecto", "kind": kind, "model": model, "harness": "claude-code" if model != "unknown" else "unknown"}
    e.update(kw)
    out.write(json.dumps(e) + "\n")
for spec in sys.argv[2:]:
    modelo, rol, rb, fb, ra, fa = spec.split(":")[:6]
    for lado, rondas, hall, dia in (("antes", int(rb), int(fb), "2026-11-05"), ("despues", int(ra), int(fa), "2026-11-20")):
        for i in range(rondas):
            n += 1
            ts = dia + "T10:00:00Z"
            ev("task_end", ts, modelo, task_id="task_x%d" % n, role=rol, pr=n, outcome="completed")
            ev("review", ts, "unknown", pr=n)
            # findings: reparte `hall` hallazgos entre las rondas (uno por ronda, y los que sobren en la primera)
            k = 1 if i < hall else 0
            if i == 0 and hall > rondas:
                k += hall - rondas
            for _ in range(k):
                ev("finding", ts, "unknown", pr=n, **{"class": "stale-docs"})
    if len(spec.split(":")) > 6:
        for outcome, ts in (("fail", "2026-11-05T10:00:00Z"), ("fail", "2026-11-05T11:00:00Z"), ("pass", "2026-11-05T12:00:00Z"), ("pass", "2026-11-05T13:00:00Z"),
                            ("pass", "2026-11-20T10:00:00Z"), ("pass", "2026-11-20T11:00:00Z"), ("pass", "2026-11-20T12:00:00Z"), ("pass", "2026-11-20T13:00:00Z"),
                            ("skipped", "2026-11-20T14:00:00Z")):
            ev("check_run", ts, modelo, rule_id="r-meta", outcome=outcome)
PY
informe() { tap_run out 0 python3 "$L" report --url "$R" "$@"; }
# fila <regla> <modelo>: la fila de esa celda en $l ("" si no está); awk termina siempre en 0
fila() { l=$(awk -v r="$1" -v m="$2" '$1 == r && $2 == m' <<<"$out"); }

# --- 1. el borde de las 20 rondas por celda ---
python3 "$TMP/gen.py" "$EVL" m19:implementer:10:5:9:2 m20:implementer:10:5:10:2
informe
[ "$TAP_RC" -eq 0 ]; tap_check $? "432 report: termina en 0"
fila r-docs m19; [[ "$l" == *"small sample"* ]]; tap_check $? "432 report: una celda con 19 rondas dice small sample"
fila r-docs m19; [[ -n "$l" && "$l" != *improves* && "$l" != *"no effect"* ]]; tap_check $? "432 report: una celda con 19 rondas no da veredicto"
fila r-docs m20; [[ "$l" == *improves* ]]; tap_check $? "432 report: una celda con 20 rondas da veredicto (improves: de 0.50 a 0.20 por ronda)"
fila r-docs m20; [[ -n "$l" && "$l" != *"small sample"* ]]; tap_check $? "432 report: una celda con 20 rondas no dice small sample"
fila r-docs m20; [[ "$l" == *"0.50 (10)"* ]]; tap_check $? "432 report: los hallazgos por ronda antes de accepted, con las rondas entre paréntesis"
fila r-docs m20; [[ "$l" == *"0.20 (10)"* ]]; tap_check $? "432 report: los hallazgos por ronda después de accepted"
fila r-docs m20; [[ "$l" == *"20 "* ]]; tap_check $? "432 report: la fila dice las 20 rondas"
fila r-docs m19; [[ "$l" == *" 19 "* ]]; tap_check $? "432 report: la fila dice las 19 rondas"

# --- 2. el umbral de 10 por ciento y la regla de celda ---
python3 "$TMP/gen.py" "$EVL" m-igual:implementer:10:10:10:10 m-diez:implementer:10:10:10:9 m-poco:implementer:10:20:10:19
informe
fila r-docs m-igual; [[ "$l" == *"no effect"* ]]; tap_check $? "432 report: sin baja de hallazgos por ronda es no effect"
fila r-docs m-diez; [[ "$l" == *improves* ]]; tap_check $? "432 report: una baja de exactamente 10 por ciento ya es improves"
fila r-docs m-poco; [[ "$l" == *"no effect"* ]]; tap_check $? "432 report: una baja de 5 por ciento es no effect"
python3 "$TMP/gen.py" "$EVL" m-nuevo:implementer:0:0:20:3
informe
fila r-docs m-nuevo; [[ "$l" == *"no baseline"* ]]; tap_check $? "432 report: sin rondas antes de accepted no hay con qué comparar (no baseline)"

# --- 3. solo cuenta lo que se puede unir al implementer del PR ---
python3 "$TMP/gen.py" "$EVL" unknown:implementer:15:5:15:5 m20:implementer:10:5:10:2
python3 - "$EVL" <<'PY'
import json, sys
with open(sys.argv[1], "a") as f:
    # un PR sin task_end con pr: su review no cuenta para ninguna celda
    f.write(json.dumps({"v": 1, "ts": "2026-11-20T10:00:00Z", "project": "proyecto", "kind": "review", "model": "claude-sonnet-5-5", "harness": "claude-code", "pr": 9999}) + "\n")
    f.write(json.dumps({"v": 1, "ts": "2026-11-20T10:00:00Z", "project": "proyecto", "kind": "finding", "model": "claude-sonnet-5-5", "harness": "claude-code", "pr": 9999, "class": "stale-docs"}) + "\n")
PY
informe
[[ "$out" == *r-docs* && "$out" != *unknown* ]]; tap_check $? "432 report: lo de un implementer con model unknown no cuenta para ninguna celda"
[[ "$out" == *r-docs* && "$out" != *claude-sonnet-5-5* ]]; tap_check $? "432 report: una review de un PR sin implementer conocido no abre una celda"

# --- 4. dos reviews del mismo PR son dos rondas ---
python3 - "$EVL" <<'PY'
import json, sys
with open(sys.argv[1], "w") as f:
    def ev(kind, ts, model, **kw):
        e = {"v": 1, "ts": ts, "project": "proyecto", "kind": kind, "model": model, "harness": "claude-code"}
        e.update(kw); f.write(json.dumps(e) + "\n")
    for pr in range(1, 11):
        ev("task_end", "2026-11-20T10:00:00Z", "m-dos", task_id="task_y%d" % pr, role="implementer", pr=pr, outcome="completed")
        ev("review", "2026-11-20T10:00:00Z", "unknown", pr=pr)
        ev("review", "2026-11-21T10:00:00Z", "unknown", pr=pr)
PY
informe
fila r-docs m-dos; [[ "$l" == *" 20 "* ]]; tap_check $? "432 report: dos reviews publicadas de un PR son dos rondas"

# el implementer de un PR es el task_end más temprano que lleva su pr (un arreglo posterior no cambia la celda)
python3 - "$EVL" <<'PY'
import json, sys
with open(sys.argv[1], "w") as f:
    def ev(kind, ts, model, **kw):
        e = {"v": 1, "ts": ts, "project": "proyecto", "kind": kind, "model": model, "harness": "claude-code"}
        e.update(kw); f.write(json.dumps(e) + "\n")
    for pr in range(1, 21):
        ev("task_end", "2026-11-25T10:00:00Z", "m-segundo", task_id="task_z%d" % pr, role="implementer", pr=pr, outcome="completed")
        ev("task_end", "2026-11-19T10:00:00Z", "m-primero", task_id="task_w%d" % pr, role="implementer", pr=pr, outcome="completed")
        ev("review", "2026-11-26T10:00:00Z", "unknown", pr=pr)
PY
informe
fila r-docs m-primero; [[ "$l" == *" 20 "* ]]; tap_check $? "432 report: la celda es la del task_end más temprano del PR"
fila r-docs m-segundo; [[ "$out" == *m-primero* && -z "$l" ]]; tap_check $? "432 report: un task_end posterior del mismo PR no abre otra celda"

# vuelta de /code-review: el task_end de un reviewer con pr no es el del implementer, y una línea rota no tira el reporte
python3 - "$EVL" <<'PY'
import json, sys
with open(sys.argv[1], "w") as f:
    def ev(kind, ts, model, **kw):
        e = {"v": 1, "ts": ts, "project": "proyecto", "kind": kind, "model": model, "harness": "claude-code"}
        e.update(kw); f.write(json.dumps(e) + "\n")
    for pr in range(1, 21):
        ev("task_end", "2026-11-19T10:00:00Z", "m-reviewer", task_id="reviewer-%d" % pr, role="reviewer", pr=pr, outcome="completed")
        ev("task_end", "2026-11-20T10:00:00Z", "m-impl", task_id="task_i%d" % pr, role="implementer", pr=pr, outcome="completed")
        ev("review", "2026-11-26T10:00:00Z", "unknown", pr=pr)
    f.write('{"v": 1, "ts": "2026-11-20T10:00:00Z", "kind": "task_end", "pr": 5}\n')
    f.write('{"v": 1, "ts": "2026-11-20T10:00:00Z", "kind": "check_run", "rule_id": "r-meta", "outcome": "pass"}\n')
    f.write('{"v": 1, "ts": "2026-11-20T10:00:00Z", "kind": "review", "pr": [1], "model": "x", "harness": "y", "project": "p"}\n')
    f.write('esto no es json\n')
PY
# run.py corre learning.main(...) en este proceso y dice su estado, o "crash:<Excepción>": un traceback es un caso que falla, no un bail out
cat >"$TMP/run.py" <<'PY'
import contextlib, io, os, sys
sys.path.insert(0, os.path.join(os.getcwd(), "scripts", "agents"))
import learning
buf = io.StringIO()
try:
    with contextlib.redirect_stdout(buf), contextlib.redirect_stderr(buf):
        rc = learning.main(sys.argv[1:])
except BaseException as e:
    rc = "crash:" + type(e).__name__
print("rc=%s" % rc)
sys.stdout.write(buf.getvalue())
PY
tap_run out 0 python3 "$TMP/run.py" report --url "$R"
fila r-docs m-impl; [[ "$l" == *" 20 "* ]]; tap_check $? "432 report: el implementer es el task_end que no es de un reviewer"
[[ "$out" == rc=0* ]]; tap_check $? "432 report: una línea con campos que faltan o de otro tipo no tira el reporte"
fila r-docs m-reviewer; [[ "$out" == *m-impl* && -z "$l" ]]; tap_check $? "432 report: el task_end de un reviewer con pr no abre una celda"
tap_run out 0 python3 "$TMP/run.py" report --url "$R" --html "$TMP/no-existe/r.html"
[[ "$out" == *"rc=3"* && "$out" == *"cannot write"* ]]; tap_check $? "432 report: un --html que no se puede escribir es 3 con un mensaje, no un traceback"

# --- 5. el check de la regla: tasa de fallos antes y después de accepted ---
python3 "$TMP/gen.py" "$EVL" m-check:implementer:10:1:10:1:check
informe
fila r-meta m-check; [[ "$l" == *"2/4 -> 0/4"* ]]; tap_check $? "432 report: la tasa de fallos del check, antes y después (skipped no cuenta)"
fila r-docs m-check; [[ "$l" == *" -  "* ]]; tap_check $? "432 report: una regla sin check muestra - en esa columna"

# --- 6. qué reglas se miden: las de rules.lock que aplican y las propias; no las proposed ni las de otro proyecto ---
python3 "$TMP/gen.py" "$EVL" m20:implementer:10:5:10:2
informe
grep -q '^r-propia ' <<<"$out"; tap_check $? "432 report: mide las reglas propias de .barrilete/rules/"
grep -q '^r-meta ' <<<"$out"; tap_check $? "432 report: mide las reglas de barrilete-rules en el sha de rules.lock"
[[ "$out" == *r-docs* && "$out" != *r-propuesta* ]]; tap_check $? "432 report: una regla proposed no se mide"
[[ "$out" == *r-docs* && "$out" != *r-ajena* ]]; tap_check $? "432 report: una regla de otro proyecto no se mide"

# --- 7. --by role corta la celda por el rol del implementer ---
python3 "$TMP/gen.py" "$EVL" m-rol:implementer:5:2:5:1 m-rol:implementer-light:5:2:5:1
informe
fila r-docs m-rol; [[ "$l" == *" 20 "* ]]; tap_check $? "432 report: sin --by role la celda junta los dos roles (20 rondas)"
informe --by role
[ "$(awk '$1 == "r-docs" && $2 == "m-rol" && / 10 / { n++ } END { print n + 0 }' <<<"$out")" -eq 2 ]; tap_check $? "432 report: con --by role hay una fila por rol, con 10 rondas cada una"
fila r-docs m-rol; [[ "$l" == *implementer* ]]; tap_check $? "432 report: con --by role la fila dice el rol"
[ "$(awk '$1 == "r-docs" && $2 == "m-rol" && /implementer-light/ && /small sample/ { n++ } END { print n + 0 }' <<<"$out")" -eq 1 ]; tap_check $? "432 report: con --by role la fila de implementer-light, de 10 rondas, es small sample"

# --- 8. el HTML ---
python3 "$TMP/gen.py" "$EVL" m19:implementer:10:5:9:2 m20:implementer:10:5:10:2
informe --html "$TMP/informe.html"
printf 'import os, sys\nprint(open(sys.argv[1], encoding="utf-8").read() if os.path.exists(sys.argv[1]) else "")\n' >"$TMP/cat.py"
tap_run h 0 python3 "$TMP/cat.py" "$TMP/informe.html"
[ -n "${h//[[:space:]]/}" ]; tap_check $? "432 report: --html escribe el archivo"
[[ "$h" == *"<table"* ]]; tap_check $? "432 report: el HTML tiene la tabla"
[[ "$h" == *"small sample"* ]]; tap_check $? "432 report: el HTML dice small sample"
[[ "$h" == *m20* && "$h" == *r-docs* ]]; tap_check $? "432 report: el HTML tiene las celdas"
grep -q 'r-docs' <<<"$out"; tap_check $? "432 report: con --html la tabla sale también en la terminal"

# --- 9. solo lee: no escribe el store, y sin rules.lock falla con 3 ---
antes=$(cksum <"$EVL")
informe
[[ "$out" == *r-docs* && "$(cksum <"$EVL")" = "$antes" ]]; tap_check $? "432 report: no cambia el store"
mv "$P/.barrilete/rules.lock" "$TMP/rules.lock.bak"
tap_run out 3 python3 "$L" report --url "$R"
[ "$TAP_RC" -eq 3 ]; tap_check $? "432 report: sin rules.lock es 3"
mv "$TMP/rules.lock.bak" "$P/.barrilete/rules.lock"
tap_run out 64 python3 "$L" report --by modelo --url "$R"
[[ "$TAP_RC" -eq 64 && "$out" == *"--by takes only role"* ]]; tap_check $? "432 report: --by solo acepta role"

# --- 10. los desvíos mapados a las clases de la regla, por tarea, aparte de los hallazgos por ronda (ADR-007 D5, #434) ---
# dev.py <store> <desvíos>: 20 tareas del implementer antes de accepted (solo 10 con review) y 10 después, y un solo grupo de
# desvíos, así cada caso mira una cosa. unidos: 10 guardrail-block de tareas de antes (escritos después de accepted: cuenta el lado
# de la tarea, no el del desvío). dos-clases: lo mismo con en-dos-clases. sin-clase: 10 user-correction (sin clase, no se mide).
# sueltos: 5 guardrail-block sin task_id (como los de un worker de Orca) y 3 con un task_id que no es de ningún implementer.
cat >"$TMP/dev.py" <<'PY'
import json, sys
out = open(sys.argv[1], "w")
def ev(kind, ts, model, **kw):
    e = {"v": 1, "ts": ts, "project": "proyecto", "kind": kind, "model": model, "harness": "claude-code"}
    e.update(kw)
    out.write(json.dumps(e) + "\n")
for i in range(1, 21):
    ev("task_end", "2026-11-05T10:00:00Z", "m-dev", task_id="task_a%d" % i, role="implementer", pr=i, outcome="completed")
    if i <= 10:
        ev("review", "2026-11-05T11:00:00Z", "unknown", pr=i)
for i in range(21, 31):
    ev("task_end", "2026-11-20T10:00:00Z", "m-dev", task_id="task_a%d" % i, role="implementer", pr=i, outcome="completed")
    ev("review", "2026-11-20T11:00:00Z", "unknown", pr=i)
grupo = sys.argv[2]
if grupo in ("unidos", "dos-clases"):
    for i in range(1, 11):
        ev("deviation", "2026-11-20T12:00:00Z", "claude-sonnet-5-5", task_id="task_a%d" % i, **{"class": "guardrail-block" if grupo == "unidos" else "en-dos-clases"})
elif grupo == "sin-clase":
    for i in range(11, 21):
        ev("deviation", "2026-11-05T12:00:00Z", "claude-sonnet-5-5", task_id="task_a%d" % i, **{"class": "user-correction"})
elif grupo == "sueltos":
    for _ in range(5):
        ev("deviation", "2026-11-05T13:00:00Z", "claude-sonnet-5-5", **{"class": "guardrail-block"})
    for _ in range(3):
        ev("deviation", "2026-11-05T13:00:00Z", "claude-sonnet-5-5", task_id="task_nadie", **{"class": "guardrail-block"})
else:
    sys.exit("grupo desconocido: " + grupo)
PY
# desv <regla> <modelo>: la columna de desvíos de esa celda en $d ("" si la fila no está)
desv() { d=$(awk -F'  +' -v r="$1" -v m="$2" '$1 == r && $2 == m { print $8 }' <<<"$out"); }
python3 "$TMP/dev.py" "$EVL" unidos
informe
desv r-docs m-dev; [ "$d" = "0.50 (20) -> 0.00 (10)" ]; tap_check $? "434 report: un desvío mapado cuenta en su celda por tarea y por el lado de la tarea (0.50 por tarea antes, 20 tareas)"
fila r-docs m-dev; [[ "$l" == *" 20 "* ]]; tap_check $? "434 report: los desvíos no suman rondas (las 20 rondas siguen)"
informe --html "$TMP/desvios.html"
tap_run h 0 python3 "$TMP/cat.py" "$TMP/desvios.html"
[[ "$h" == *"0.50 (20)"* ]]; tap_check $? "434 report: el HTML tiene la columna de desvíos"
python3 "$TMP/dev.py" "$EVL" sin-clase
informe
desv r-docs m-dev; [ "$d" = "0.00 (20) -> 0.00 (10)" ]; tap_check $? "434 report: un tipo sin clase (user-correction) no cuenta"
[[ "$out" == *": user-correction (10)."* ]]; tap_check $? "434 report: la nota dice qué tipo no tiene clase"
python3 "$TMP/dev.py" "$EVL" sueltos
informe
desv r-docs m-dev; [ "$d" = "0.00 (20) -> 0.00 (10)" ]; tap_check $? "434 report: un desvío sin task_id o de otra tarea no cuenta (5 y 3 sobran)"
[[ "$out" == *$'\n'"8 mapped deviation(s) not joined"* ]]; tap_check $? "434 report: la nota dice cuántos desvíos no se pudieron unir a una tarea"
python3 "$TMP/dev.py" "$EVL" dos-clases
informe
desv r-docs m-dev; [ "$d" = "0.50 (20) -> 0.00 (10)" ]; tap_check $? "434 report: un tipo en dos clases de classes.yml cuenta para la primera"
desv r-propia m-dev; [ "$d" = "-" ]; tap_check $? "434 report: un tipo en dos clases de classes.yml no cuenta para la segunda"

# una celda con menos de 20 tareas (en total, antes y después) no da tasa: small sample en la columna de desvíos
python3 - "$EVL" <<'PY'
import json, sys
with open(sys.argv[1], "w") as f:
    def ev(kind, ts, model, **kw):
        e = {"v": 1, "ts": ts, "project": "proyecto", "kind": kind, "model": model, "harness": "claude-code"}
        e.update(kw); f.write(json.dumps(e) + "\n")
    for i in range(1, 11):   # 10 tareas con dos reviews cada una: 20 rondas, pero solo 10 tareas
        ev("task_end", "2026-11-05T10:00:00Z" if i <= 5 else "2026-11-20T10:00:00Z", "m-pocas", task_id="task_p%d" % i, role="implementer", pr=i, outcome="completed")
        ev("review", "2026-11-06T10:00:00Z", "unknown", pr=i)
        ev("review", "2026-11-21T10:00:00Z", "unknown", pr=i)
    ev("deviation", "2026-11-05T12:00:00Z", "claude-sonnet-5-5", task_id="task_p1", **{"class": "guardrail-block"})
PY
informe
fila r-docs m-pocas; [ "$(awk '{ for (i = 1; i <= NF; i++) if ($i == "small") n++ } END { print n + 0 }' <<<"$l")" -eq 1 ]; tap_check $? "434 report: con menos de 20 tareas la columna de desvíos dice small sample (la de rondas no)"

# --- 11. un PR con dos tareas del implementer: cada task_end es una tarea, y un desvío cuenta con la suya (revisión de #454) ---
python3 - "$EVL" <<'PY'
import json, sys
with open(sys.argv[1], "w") as f:
    def ev(kind, ts, model, **kw):
        e = {"v": 1, "ts": ts, "project": "proyecto", "kind": kind, "model": model, "harness": "claude-code"}
        e.update(kw); f.write(json.dumps(e) + "\n")
    for i in range(1, 11):   # PR i con dos tareas del implementer: task_x<i> (la primera) y task_y<i>
        ev("task_end", "2026-11-05T10:00:00Z", "m-dos-tareas", task_id="task_x%d" % i, role="implementer", pr=i, outcome="completed")
        ev("task_end", "2026-11-05T12:00:00Z", "m-dos-tareas", task_id="task_y%d" % i, role="implementer", pr=i, outcome="completed")
    for i in range(11, 21):  # 10 PR después, con una tarea cada uno
        ev("task_end", "2026-11-20T10:00:00Z", "m-dos-tareas", task_id="task_x%d" % i, role="implementer", pr=i, outcome="completed")
    for i in range(1, 11):   # un desvío de cada segunda tarea (task_y): cuenta, aunque su PR ya tenga otra tarea
        ev("deviation", "2026-11-05T13:00:00Z", "claude-sonnet-5-5", task_id="task_y%d" % i, **{"class": "guardrail-block"})
PY
informe
fila r-docs m-dos-tareas; [[ "$l" == *"0.50 (20) -> 0.00 (10)"* ]]; tap_check $? "434 report: cada task_end del implementer de un PR es una tarea: 20 tareas antes, y el desvío de la segunda cuenta"

# --- 12. la tarea de un reviewer no es del implementer, y una tarea con dos task_end es una sola (review de #454) ---
# rev.py: 10 tareas del implementer antes de accepted y 10 después; en los 10 PR de antes, además, el task_end de su reviewer
# (worker-done.sh --role reviewer … pr <n>) con un guardrail-block cada uno.
cat >"$TMP/rev.py" <<'PY'
import json, sys
with open(sys.argv[1], "w") as f:
    def ev(kind, ts, model, **kw):
        e = {"v": 1, "ts": ts, "project": "proyecto", "kind": kind, "model": model, "harness": "claude-code"}
        e.update(kw); f.write(json.dumps(e) + "\n")
    for i in range(1, 21):
        ev("task_end", "2026-11-05T10:00:00Z" if i <= 10 else "2026-11-20T10:00:00Z", "m-impl", task_id="task_i%d" % i, role="implementer", pr=i, outcome="completed")
        ev("review", "2026-11-05T11:00:00Z" if i <= 10 else "2026-11-20T11:00:00Z", "unknown", pr=i)
    for i in range(1, 11):
        ev("task_end", "2026-11-05T12:00:00Z", "m-reviewer", task_id="task_r%d" % i, role="reviewer", pr=i, outcome="completed")
        ev("deviation", "2026-11-05T11:30:00Z", "m-reviewer", task_id="task_r%d" % i, **{"class": "guardrail-block"})
PY
python3 "$TMP/rev.py" "$EVL"
informe
desv r-docs m-impl; [[ "$d" == "0.00 ("*" -> 0.00 ("* ]]; tap_check $? "434 report: un desvío de la tarea de un reviewer con pr no cuenta en la celda del implementer"
desv r-docs m-impl; [[ "$d" == *" (10) -> "*" (10)" ]]; tap_check $? "434 report: la tarea de un reviewer con pr no suma a las tareas del implementer"
[[ "$out" == *$'\n'"10 mapped deviation(s) not joined"* ]]; tap_check $? "434 report: los desvíos de la tarea de un reviewer salen en el aviso de los que no se unieron"

# 10 tareas con dos task_end, uno antes y otro después de accepted: cuentan una vez, por el más temprano (en 5 está segundo en el store)
python3 - "$EVL" <<'PY'
import json, sys
with open(sys.argv[1], "w") as f:
    def ev(kind, ts, model, **kw):
        e = {"v": 1, "ts": ts, "project": "proyecto", "kind": kind, "model": model, "harness": "claude-code"}
        e.update(kw); f.write(json.dumps(e) + "\n")
    for i in range(1, 21):
        dias = ["2026-11-20"] if i > 10 else ["2026-11-20", "2026-11-05"] if i <= 5 else ["2026-11-05", "2026-11-20"]
        for dia in dias:
            ev("task_end", dia + "T10:00:00Z", "m-repite", task_id="task_t%d" % i, role="implementer", pr=i, outcome="completed")
    for i in range(1, 11):
        ev("deviation", "2026-11-21T10:00:00Z", "claude-sonnet-5-5", task_id="task_t%d" % i, **{"class": "guardrail-block"})
PY
informe
desv r-docs m-repite; [ "$d" = "1.00 (10) -> 0.00 (10)" ]; tap_check $? "434 report: una tarea con dos task_end cuenta una vez, por el día del más temprano"

tap_done
