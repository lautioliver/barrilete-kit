#!/usr/bin/env bash
# shellcheck disable=SC2154,SC2016,SC2319  # out lo asigna tap_run
# Tests de `learning.py ab` (#433, ADR-012 D12): el A/B de una regla sobre tareas del git del proyecto. Sin red: el remoto es un
# repo bare, barrilete-rules un repo local (--url), `gh` un falso en PATH y los transcripts, archivos en un config dir de mentira.
# Uso: bash scripts/agents/test-learning-ab.sh
set -uo pipefail
RAIZ=$(cd "$(dirname "$0")/../.." && pwd)
TMP=$(cd "$(mktemp -d "${TMPDIR:-/tmp}/test-learning-ab-XXXXXX")" && pwd -P)
# shellcheck source=/dev/null
. "$RAIZ/scripts/agents/tap.sh"
tap_begin "$0"
# el juez es verify.py: el perfil --small no lo trae, y ahí no hay A/B
[ -f "$RAIZ/scripts/agents/verify.py" ] || tap_skip_all "Sin scripts/agents/verify.py (perfil --small) no hay A/B."
tap_at_exit "rm -rf \"\$TMP\""
export PYTHONDONTWRITEBYTECODE=1 GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
unset BK_TASK_DIR BK_HARNESS BK_MODEL BK_PROVIDER BARRILETE_MODEL BARRILETE_PROVIDER CLAUDECODE CLAUDE_PROJECT_DIR BASE
export HOME="$TMP/home" CLAUDE_CONFIG_DIR="$TMP/config"
mkdir -p "$HOME" "$CLAUDE_CONFIG_DIR" "$TMP/bin" "$TMP/gh"
out=""

# --- barrilete-rules de mentira ---
R="$TMP/rules"
mkdir -p "$R/rules"
regla() { # id extra-frontmatter clases
  printf -- '---\nid: %s\nstatus: accepted\napplies_to: implementer\nscope: "*"\nclasses: [%s]\naccepted: 2026-11-10\n%b---\nTexto de %s.\n' "$1" "$3" "$2" "$1" >"$R/rules/$1.md"
}
regla r-juez '' ''
regla r-desvio 'origin_ref: 11\n' stale-docs
regla r-check 'check: falso\nfail_message: arreglalo\n' ''
regla r-nada '' ''
printf -- '- id: stale-docs\n  description: docs\n  deviations: [guardrail-block]\n' >"$R/classes.yml"
git -C "$R" init -q -b main && git -C "$R" add -A && git -C "$R" commit -qm reglas
SHA=$(git -C "$R" rev-parse HEAD)

# --- un proyecto con su remoto y tres PRs mergeados (11, 12, 13) ---
git init -q --bare -b main "$TMP/proyecto.git"
git clone -q "$TMP/proyecto.git" "$TMP/proyecto" 2>/dev/null
P="$TMP/proyecto"
WT="$TMP/proyecto-wt"
mkdir -p "$P/scripts/agents" "$P/.barrilete" "$P/docs" "$P/.claude/agents"
cp "$RAIZ"/scripts/agents/*.py "$RAIZ/scripts/agents/sync-rules" "$P/scripts/agents/"
mkdir -p "$P/scripts/agents/checks"
# el check falla (3) si hay un archivo `repite`
printf '#!/usr/bin/env bash\n[ ! -e repite-check ] || exit 3\n' >"$P/scripts/agents/checks/falso"
chmod +x "$P/scripts/agents/checks/falso"
printf 'repo=o/barrilete-rules\nsha=%s\n' "$SHA" >"$P/.barrilete/rules.lock"
printf '{"project": "proyecto"}\n' >"$P/.agent-kit.json"
printf '{"verify": [{"name": "tests", "always": true, "run": "test ! -e roto"}]}\n' >"$P/docs/agents-map.json"
printf '# Proyecto\n\n- Otra regla. (`otra`)\n- Texto de r-juez. (`r-juez`)\n' >"$P/AGENTS.md"
printf '# implementer\n\n- Texto de r-juez. (`r-juez`) validated by `verify.py`: x\n' >"$P/.claude/agents/implementer.md"
git -C "$P" switch -q -c main
git -C "$P" add -A && git -C "$P" commit -qm base && git -C "$P" push -q origin main 2>/dev/null
for n in 11 12 13; do
  git -C "$P" switch -q -c "f$n" && printf 'x\n' >"$P/hecho-$n" && git -C "$P" add -A && git -C "$P" commit -qm "tarea $n"
  git -C "$P" switch -q main && git -C "$P" merge -q --no-ff "f$n" -m "merge $n"
  M=$(git -C "$P" rev-parse HEAD)
  printf '{"state": "MERGED", "mergeCommit": {"oid": "%s"}, "closingIssuesReferences": [{"number": 1%s}], "commits": []}\n' "$M" "$n" >"$TMP/gh/pr-$n.json"
  printf '{"title": "Issue de %s", "body": "Hacé la tarea %s del issue."}\n' "$n" "$n" >"$TMP/gh/issue-1$n.json"
done
git -C "$P" push -q origin main 2>/dev/null
printf '{"state": "OPEN", "mergeCommit": null, "closingIssuesReferences": [{"number": 111}], "commits": []}\n' >"$TMP/gh/pr-20.json"
printf '#!/usr/bin/env bash\ncase "$1 $2" in\n  "pr view") f="%s/gh/pr-$3.json" ;;\n  "issue view") f="%s/gh/issue-$3.json" ;;\n  *) exit 1 ;;\nesac\n[ -f "$f" ] || exit 1\ncat "$f"\n' "$TMP" "$TMP" >"$TMP/bin/gh"
chmod +x "$TMP/bin/gh"
export PATH="$TMP/bin:$PATH"
cd "$P" || exit 2
L="$P/scripts/agents/learning.py"
EVL="$P/.barrilete/learning/events.jsonl"

ab() { tap_run out 0 python3 "$L" ab "$@"; }
ab64() { tap_run out 64 python3 "$L" ab "$@"; }
spec() { ab spec "$@" --url "$R" --out "$TMP/specs"; }
contenido() { if [ -f "$1" ]; then cat "$1"; fi; }
dir_git() { if [ -d "$1" ]; then git -C "$1" rev-parse --absolute-git-dir; else echo "$TMP/no-hay"; fi; }
# trabaja <worktree> <task id> <archivo…>: lo que haría el worker (modelo, task id, un commit, un transcript)
trabaja() {
  local w=$1 tid=$2 g slug f
  shift 2
  [ -d "$w" ] || return 0
  g=$(git -C "$w" rev-parse --absolute-git-dir)
  printf 'sonnet\n' >"$g/barrilete-model"
  printf '%s\n' "$tid" >"$g/barrilete-task-id"
  if [ $# -gt 0 ]; then
    for f in "$@"; do printf 'x\n' >"$w/$f"; done
    git -C "$w" add -A && git -C "$w" commit -qm trabajo
  fi
  : >"$g/barrilete-ab-done"
  slug=$(python3 -c 'import re, sys; print(re.sub(r"[^A-Za-z0-9]", "-", sys.argv[1]))' "$w")
  mkdir -p "$CLAUDE_CONFIG_DIR/projects/$slug"
  # el mismo mensaje dos veces (así lo escribe Claude Code) y uno anterior a la corrida, que no cuenta
  python3 - "$CLAUDE_CONFIG_DIR/projects/$slug/s.jsonl" <<'PY'
import json, sys
def linea(ts, mid, i, o):
    return json.dumps({"type": "assistant", "timestamp": ts, "message": {"id": mid, "usage": {"input_tokens": i, "cache_creation_input_tokens": 10, "cache_read_input_tokens": 100, "output_tokens": o}}}) + "\n"
open(sys.argv[1], "w").write(linea("2000-01-01T00:00:00.000Z", "viejo", 999, 999) + linea("2099-01-01T00:00:00.000Z", "m1", 1, 5) * 2)
PY
}
# evs <filtro python sobre e>: cuántos eventos del store lo cumplen
evs() {
  python3 - "$EVL" "$1" <<'PY'
import json, os, sys
n = 0
if os.path.exists(sys.argv[1]):
    for l in open(sys.argv[1]):
        e = json.loads(l)
        n += bool(eval(sys.argv[2], {"e": e}))
print(n)
PY
}
vaciar() { mkdir -p "$(dirname "$EVL")"; : >"$EVL"; }
ramas() { git -C "$P" for-each-ref --format='%(refname) %(objectname)'; }
RAMAS=$(ramas)

# --- 1. spec: dos corridas de la etapa 1, en worktrees aparte, con y sin la regla ---
spec r-juez 11 12 13 --judge 'test ! -e repite'
[ "$TAP_RC" -eq 0 ]; tap_check $? "433 ab spec: termina en 0"
[ -d "$WT/ab-r-juez-11-with" ] && [ -d "$WT/ab-r-juez-11-without" ]; tap_check $? "433 ab spec: la etapa 1 crea los worktrees ab- con y sin la regla"
[[ -d "$WT/ab-r-juez-11-with" && ! -d "$WT/ab-r-juez-12-with" ]]; tap_check $? "433 ab spec: la etapa 1 solo corre la primera tarea"
[[ "$(contenido "$WT/ab-r-juez-11-with/AGENTS.md")" == *'Texto de r-juez.'* ]]; tap_check $? "433 ab spec: el brazo with tiene la regla en AGENTS.md"
a=$(contenido "$WT/ab-r-juez-11-without/AGENTS.md")
[[ "$a" == *'Otra regla.'* && "$a" != *r-juez* ]]; tap_check $? "433 ab spec: el brazo without no tiene la regla en AGENTS.md y conserva las otras"
a=$(contenido "$WT/ab-r-juez-11-without/.claude/agents/implementer.md")
[[ "$a" == *'# implementer'* && "$a" != *r-juez* ]]; tap_check $? "433 ab spec: el brazo without no tiene la regla en el agente"
[[ -d "$WT/ab-r-juez-11-with" && ! -e "$WT/ab-r-juez-11-with/hecho-11" ]]; tap_check $? "433 ab spec: la base es el padre del merge del PR (sin la solución)"
s=""
for f in "$TMP"/specs/*11-with*; do s+=$(contenido "$f"); done
[[ "$s" == *"Hacé la tarea 11 del issue."* ]]; tap_check $? "433 ab spec: la spec lleva el texto del issue"
[[ "$s" == *"$WT/ab-r-juez-11-with"* && "$s" == *barrilete-model* && "$s" == *barrilete-task-id* && "$s" == *sonnet* ]]; tap_check $? "433 ab spec: la spec dice el worktree, el modelo y los archivos de modelo y task id"
[[ "$s" == *"Do not push"* ]]; tap_check $? "433 ab spec: la spec prohíbe pushear"
[[ -d "$WT/ab-r-juez-11-with" && "$(ramas)" == "$RAMAS" ]]; tap_check $? "433 ab spec: no crea ni mueve ramas"

# --- 2. read de la etapa 1: resultados distintos, hay señal ---
trabaja "$WT/ab-r-juez-11-with" task_con1 bien
trabaja "$WT/ab-r-juez-11-without" task_sin1 repite
ab read r-juez
[ "$TAP_RC" -eq 0 ]; tap_check $? "433 ab read: termina en 0"
[ "$(evs 'e["kind"]=="ab_run" and e.get("arm")=="with" and e["outcome"]=="pass" and e["rule_id"]=="r-juez" and e["pr"]==11 and e["task_id"]=="task_con1" and e["model"]=="sonnet"')" = 1 ]
tap_check $? "433 ab read: deja el resultado de la corrida con la regla (arm, pr, task_id, modelo)"
[ "$(evs 'e["kind"]=="ab_run" and e.get("arm")=="without" and e["outcome"]=="fail"')" = 1 ]
tap_check $? "433 ab read: el juez que sale distinto de 0 hace fallar la corrida sin la regla"
[ "$(evs 'e["kind"]=="ab_run" and e.get("tokens_in")==111 and e.get("tokens_out")==5')" = 2 ]
tap_check $? "433 ab read: cada corrida registra sus tokens, sin contar dos veces el mismo mensaje ni los de antes"
[ "$(evs 'e["kind"]=="ab_test" and e["rule_id"]=="r-juez" and e["outcome"]=="signal"')" = 1 ]
tap_check $? "433 ab read: deja el agregado ab_test signal"
[[ "$TAP_RC" -eq 0 && ! -e "$WT/ab-r-juez-11-with" && ! -e "$WT/ab-r-juez-11-without" ]]; tap_check $? "433 ab read: saca los worktrees al terminar"
[[ "$TAP_RC" -eq 0 && "$(ramas)" == "$RAMAS" ]]; tap_check $? "433 ab read: no crea ni mueve ramas"
tap_run out 0 python3 "$L" validate "$EVL"
[[ "$out" == "ok: "* && "$(evs 'e["kind"]=="ab_test"')" != 0 ]]; tap_check $? "433 ab read: los eventos pasan el validador"

# --- 3. etapa 1 ambigua y etapa 2 ---
vaciar
spec r-juez 11 12 13 --stage 2 --judge 'test ! -e repite'
ab64 spec r-juez 11 12 13 --stage 2 --url "$R" --judge true
[[ "$out" == *"stage 1"* ]]; tap_check $? "433 ab spec: la etapa 2 sin etapa 1 ambigua se rechaza"
spec r-juez 11 12 13 --judge 'test ! -e repite'
trabaja "$WT/ab-r-juez-11-with" task_con2 bien
trabaja "$WT/ab-r-juez-11-without" task_sin2 bien
ab read r-juez
[[ "$out" == *ambiguous* && "$out" == *"--stage 2"* ]]; tap_check $? "433 ab read: etapa 1 igual en los dos brazos es ambigua y dice cómo seguir"
[[ "$(evs 'e["kind"]=="ab_run"')" = 2 && "$(evs 'e["kind"]=="ab_test"')" = 0 ]]; tap_check $? "433 ab read: una etapa 1 ambigua no deja ab_test"
spec r-juez 11 12 13 --stage 2 --judge 'test ! -e repite'
[[ -d "$WT/ab-r-juez-12-with" && -d "$WT/ab-r-juez-13-without" && ! -e "$WT/ab-r-juez-11-with" ]]; tap_check $? "433 ab spec: la etapa 2 crea las cuatro corridas de las otras dos tareas"
trabaja "$WT/ab-r-juez-12-with" task_con3 bien
trabaja "$WT/ab-r-juez-12-without" task_sin3 roto
trabaja "$WT/ab-r-juez-13-with" task_con4 bien
trabaja "$WT/ab-r-juez-13-without" task_sin4
ab read r-juez
[ "$(evs 'e["kind"]=="ab_run" and e["pr"]==12 and e["arm"]=="without" and e["outcome"]=="fail"')" = 1 ]
tap_check $? "433 ab read: verify.py en rojo hace fallar la corrida"
[ "$(evs 'e["kind"]=="ab_run" and e["pr"]==13 and e["arm"]=="without" and e["outcome"]=="fail"')" = 1 ]
tap_check $? "433 ab read: una corrida sin commits falla"
[ "$(evs 'e["kind"]=="ab_test" and e["outcome"]=="signal"')" = 1 ]; tap_check $? "433 ab read: la etapa 2 suma las tres tareas y dice signal"

# --- 4. rompe algo: falla con la regla y pasa sin ella ---
vaciar
spec r-juez 11 12 13 --judge 'test ! -e repite'
trabaja "$WT/ab-r-juez-11-with" task_con5 repite
trabaja "$WT/ab-r-juez-11-without" task_sin5 bien
ab read r-juez
[ "$(evs 'e["kind"]=="ab_test" and e["outcome"]=="no-signal"')" = 1 ]; tap_check $? "433 ab read: fallar con la regla y pasar sin ella es no-signal"

# --- 5. los detectores: desvíos mapeados y el check de la regla ---
vaciar
spec r-desvio 11 12 13
trabaja "$WT/ab-r-desvio-11-with" task_con6 bien
trabaja "$WT/ab-r-desvio-11-without" task_sin6 bien
printf '{"v": 1, "ts": "2026-11-20T10:00:00Z", "project": "proyecto", "kind": "deviation", "model": "sonnet", "harness": "claude-code", "class": "guardrail-block", "task_id": "task_sin6"}\n' >>"$EVL"
ab read r-desvio
[ "$(evs 'e["kind"]=="ab_run" and e["arm"]=="without" and e["outcome"]=="fail"')" = 1 ]; tap_check $? "433 ab read: un desvío mapeado a la clase de la regla con el task_id de la corrida la hace fallar"
[ "$(evs 'e["kind"]=="ab_run" and e["arm"]=="with" and e["outcome"]=="pass"')" = 1 ]; tap_check $? "433 ab read: el desvío de una corrida no hace fallar a la otra"
vaciar
spec r-check 11 12 13
trabaja "$WT/ab-r-check-11-with" task_con7 bien
trabaja "$WT/ab-r-check-11-without" task_sin7 repite-check
ab read r-check
[ "$(evs 'e["kind"]=="ab_run" and e["arm"]=="without" and e["outcome"]=="fail"')" = 1 ]; tap_check $? "433 ab read: el check de la regla en rojo hace fallar la corrida"

# --- 6. lo que se rechaza ---
ab64 spec r-nada 11 12 13 --url "$R"
[[ "$out" == *detect* ]]; tap_check $? "433 ab spec: una regla sin check, sin desvíos mapeados y sin --judge se rechaza"
ab64 spec r-desvio 12 11 13 --url "$R"
[[ "$out" == *origin_ref* ]]; tap_check $? "433 ab spec: la primera tarea tiene que ser la de origin_ref"
ab64 spec r-juez 20 12 13 --url "$R" --judge true
[[ "$out" == *merged* ]]; tap_check $? "433 ab spec: un PR sin mergear se rechaza"
ab64 spec r-juez 11 11 13 --url "$R" --judge true
[[ "$out" == *different* ]]; tap_check $? "433 ab spec: las tres tareas son distintas"
spec r-juez 11 12 13 --judge true
ab64 spec r-juez 11 12 13 --url "$R" --judge true
[[ "$out" == *exists* ]]; tap_check $? "433 ab spec: no pisa los worktrees de una corrida sin leer"
ab64 read r-juez
[[ "$out" == *"task id"* && -d "$WT/ab-r-juez-11-with" ]]; tap_check $? "433 ab read: sin el task id de la corrida no lee ni saca el worktree"
trabaja "$WT/ab-r-juez-11-with" task_con8 bien
trabaja "$WT/ab-r-juez-11-without" task_sin8 bien
if [ -d "$WT/ab-r-juez-11-with" ]; then printf 'sin commit\n' >>"$WT/ab-r-juez-11-with/bien"; fi
ab64 read r-juez
[[ "$out" == *uncommitted* && -d "$WT/ab-r-juez-11-with" ]]; tap_check $? "433 ab read: con cambios sin commitear no lee"
ab discard r-juez
[[ "$TAP_RC" -eq 0 && ! -e "$WT/ab-r-juez-11-with" && ! -e "$WT/ab-r-juez-11-without" ]]; tap_check $? "433 ab discard: saca los worktrees sin leer"
printf -- '---\nid: r-mala\nstatus: accepted\napplies_to: implementer\nscope: "*"\norigin_ref: el PR de ayer\n---\nTexto.\n' >"$TMP/r-mala.md"
tap_run out 0 python3 -c 'import sys, importlib.machinery, importlib.util
l = importlib.machinery.SourceFileLoader("sr", sys.argv[1])
sr = importlib.util.module_from_spec(importlib.util.spec_from_loader("sr", l))
l.exec_module(sr)
try:
    sr.parse_rule(sys.argv[2], "rules/r-mala.md")
except sr.Problem as e:
    print(e)' "$P/scripts/agents/sync-rules" "$TMP/r-mala.md"
[[ "$out" == *origin_ref* ]]; tap_check $? "433 sync-rules: un origin_ref que no es un commit ni un PR se rechaza"

# --- 7. el reporte no cuenta los check_run de las corridas A/B ---
vaciar
python3 - "$EVL" <<'PY'
import json, sys
with open(sys.argv[1], "w") as f:
    def ev(kind, **kw):
        e = {"v": 1, "ts": "2026-11-20T10:00:00Z", "project": "proyecto", "kind": kind, "model": "m-ab", "harness": "claude-code"}
        e.update(kw); f.write(json.dumps(e) + "\n")
    ev("check_run", rule_id="r-check", outcome="pass", task_id="task_real")
    ev("check_run", rule_id="r-check", outcome="fail", task_id="task_ab")
    ev("ab_run", rule_id="r-check", outcome="fail", task_id="task_ab", arm="with", pr=11)
PY
tap_run out 0 python3 "$L" report --url "$R"
l=$(awk '$1 == "r-check" && $2 == "m-ab"' <<<"$out")
[[ "$l" == *"0/1"* ]]; tap_check $? "433 report: los check_run de una corrida A/B no cuentan"

# --- 8. vuelta de /code-review ---
# una corrida sin la marca de fin no se lee: el worker puede estar trabajando
vaciar
spec r-juez 11 12 13 --judge true
trabaja "$WT/ab-r-juez-11-with" task_r1 bien
trabaja "$WT/ab-r-juez-11-without" task_r2
rm -f "$(dir_git "$WT/ab-r-juez-11-without")/barrilete-ab-done"
ab64 read r-juez
[[ "$out" == *"not finished"* && -d "$WT/ab-r-juez-11-without" ]]; tap_check $? "433 ab read: una corrida sin la marca de fin no se lee ni se borra"
s=""
for f in "$TMP"/specs/*11-without*; do s+=$(contenido "$f"); done
[[ "$s" == *barrilete-ab-done* ]]; tap_check $? "433 ab spec: la spec pide dejar la marca de fin antes de worker_done"
ab discard r-juez

# nada se juzga si una corrida no se puede leer
printf '{"verify": [{"name": "tests", "always": true, "run": "echo corrio >>%s/verify-corridas"}]}\n' "$TMP" >"$TMP/mapa-marca.json"
rm -f "$TMP/verify-corridas"
spec r-juez 11 12 13 --judge true
for w in "$WT/ab-r-juez-11-with" "$WT/ab-r-juez-11-without"; do
  if [ -d "$w" ]; then cp "$TMP/mapa-marca.json" "$w/docs/agents-map.json"; fi
done
trabaja "$WT/ab-r-juez-11-with" task_r3 bien
trabaja "$WT/ab-r-juez-11-without" task_r4 bien
if [ -d "$WT/ab-r-juez-11-without" ]; then printf 'sin commit\n' >>"$WT/ab-r-juez-11-without/bien"; fi
ab64 read r-juez
[[ "$out" == *uncommitted* && ! -e "$TMP/verify-corridas" ]]; tap_check $? "433 ab read: con una corrida que no se puede leer no juzga ninguna"
ab discard r-juez

# el entorno de quien lee no se le pega a la corrida
vaciar
spec r-juez 11 12 13 --judge true
trabaja "$WT/ab-r-juez-11-with" task_r5 bien
trabaja "$WT/ab-r-juez-11-without" task_r6 bien
mkdir -p "$TMP/bk"
printf '{"id": "1-implementer", "role": "implementer", "pr": 99}\n' >"$TMP/bk/task.json"
tap_run out 0 env BARRILETE_MODEL=opus BK_TASK_DIR="$TMP/bk" python3 "$L" ab read r-juez
[ "$(evs 'e["kind"]=="ab_run" and e["model"]=="sonnet" and e["harness"]=="claude-code" and e["pr"]==11')" = 2 ]
tap_check $? "433 ab read: el modelo y la tarea de quien lee no van a las corridas"

# el brazo sin la regla no recibe su mensaje por checks.json
printf '{"checks": [{"id": "falso", "rule": "r-check", "fail_message": "arreglalo"}]}\n' >"$P/.barrilete/checks.json"
git -C "$P" add -A .barrilete/checks.json && git -C "$P" commit -qm checks
printf 'x\n' >"$P/hecho-14" && git -C "$P" add -A hecho-14 && git -C "$P" commit -qm "tarea 14"
M=$(git -C "$P" rev-parse HEAD)
printf '{"state": "MERGED", "mergeCommit": {"oid": "%s"}, "closingIssuesReferences": [{"number": 111}], "commits": [{"oid": "%s", "messageHeadline": "tarea 14"}]}\n' "$M" "$M" >"$TMP/gh/pr-14.json"
spec r-check 14 12 13
a=$(contenido "$WT/ab-r-check-14-without/.barrilete/checks.json")
[[ "$a" == *'"checks"'* && "$a" != *r-check* ]]; tap_check $? "433 ab spec: checks.json de la corrida no trae el check de la regla"
ab discard r-check

# rebase and merge: la base es la anterior al primer commit del PR
ANTES=$(git -C "$P" rev-parse HEAD)
printf 'x\n' >"$P/parte-1" && git -C "$P" add -A parte-1 && git -C "$P" commit -qm "parte uno"
C1=$(git -C "$P" rev-parse HEAD)
printf 'x\n' >"$P/parte-2" && git -C "$P" add -A parte-2 && git -C "$P" commit -qm "parte dos"
C2=$(git -C "$P" rev-parse HEAD)
printf '{"state": "MERGED", "mergeCommit": {"oid": "%s"}, "closingIssuesReferences": [{"number": 111}], "commits": [{"oid": "%s", "messageHeadline": "parte uno"}, {"oid": "%s", "messageHeadline": "parte dos"}]}\n' "$C2" "$C1" "$C2" >"$TMP/gh/pr-15.json"
spec r-juez 15 12 13 --judge true
w="$WT/ab-r-juez-15-with"
[[ -d "$w" && ! -e "$w/parte-1" && ! -e "$w/parte-2" ]]; tap_check $? "433 ab spec: con rebase and merge la base no tiene ningún commit del PR"
p=""
[ ! -d "$w" ] || p=$(git -C "$w" rev-parse HEAD^)
[[ "$p" == "$ANTES" ]]; tap_check $? "433 ab spec: con rebase and merge el padre del setup es la punta anterior al PR"
ab discard r-juez

# un check que no puede verificar en la corrida no sirve de detector: se dice antes de lanzar workers
printf '#!/usr/bin/env bash\nexit 4\n' >"$P/scripts/agents/checks/mudo"
chmod +x "$P/scripts/agents/checks/mudo"
mkdir -p "$P/.barrilete/rules"
printf -- '---\nid: r-mudo\nstatus: accepted\napplies_to: implementer\nscope: "*"\ncheck: mudo\nfail_message: x\n---\nTexto.\n' >"$P/.barrilete/rules/r-mudo.md"
ab64 spec r-mudo 11 12 13 --url "$R"
[[ "$out" == *"could not verify"* && ! -e "$WT/ab-r-mudo-11-with" ]]; tap_check $? "433 ab spec: un check que no puede verificar, sin otro detector, se rechaza antes de crear corridas"

# una tarea cuya base tiene un learning.py anterior a barrilete-task-id recibe el actual, para que sus eventos lleven el task_id
cp "$P/scripts/agents/learning.py" "$TMP/learning-actual.py"
printf '# learning viejo\n' >"$P/scripts/agents/learning.py"
git -C "$P" add -A scripts/agents/learning.py && git -C "$P" commit -qm viejo
printf 'x\n' >"$P/hecho-16" && git -C "$P" add -A hecho-16 && git -C "$P" commit -qm "tarea 16"
M=$(git -C "$P" rev-parse HEAD)
printf '{"state": "MERGED", "mergeCommit": {"oid": "%s"}, "closingIssuesReferences": [{"number": 111}], "commits": [{"oid": "%s", "messageHeadline": "tarea 16"}]}\n' "$M" "$M" >"$TMP/gh/pr-16.json"
cp "$TMP/learning-actual.py" "$P/scripts/agents/learning.py"
git -C "$P" add -A scripts/agents/learning.py && git -C "$P" commit -qm actual
spec r-juez 16 12 13 --judge true
[[ "$(contenido "$WT/ab-r-juez-16-with/scripts/agents/learning.py")" == *barrilete-task-id* ]]; tap_check $? "433 ab spec: una base con un learning.py viejo recibe el actual"
ab discard r-juez

# una tarea cuya base no tiene verify.py no se puede juzgar: se dice antes de lanzar workers
git -C "$P" rm -q scripts/agents/verify.py && git -C "$P" commit -qm sin-verify
printf 'x\n' >"$P/hecho-17" && git -C "$P" add -A hecho-17 && git -C "$P" commit -qm "tarea 17"
M=$(git -C "$P" rev-parse HEAD)
printf '{"state": "MERGED", "mergeCommit": {"oid": "%s"}, "closingIssuesReferences": [{"number": 111}], "commits": [{"oid": "%s", "messageHeadline": "tarea 17"}]}\n' "$M" "$M" >"$TMP/gh/pr-17.json"
ab64 spec r-juez 17 12 13 --url "$R" --judge true
[[ "$out" == *"verify.py"* && ! -e "$WT/ab-r-juez-17-with" ]]; tap_check $? "433 ab spec: una tarea sin verify.py en su base se rechaza antes de crear corridas"

tap_done
