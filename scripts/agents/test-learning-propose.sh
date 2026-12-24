#!/usr/bin/env bash
# shellcheck disable=SC2154,SC2016,SC2319  # out is set by tap_run
# Tests of `learning.py propose` (kit/ADR-012 D10, #431): a class that repeats in the store gets a draft rule. The command writes
# nothing into the main checkout: it prints each draft, or writes them into the --out directory the caller gives (the weekly
# automation's worktree). A project with commits in the last 3 days and no learning event in that span gets the silent-stream
# alert. No network: the events are written relative to now.
# Usage: bash scripts/agents/test-learning-propose.sh
set -uo pipefail
RAIZ=$(cd "$(dirname "$0")/../.." && pwd)
TMP=$(cd "$(mktemp -d "${TMPDIR:-/tmp}/test-learning-propose-XXXXXX")" && pwd -P)
# shellcheck source=/dev/null
. "$RAIZ/scripts/agents/tap.sh"
tap_begin "$0"
tap_at_exit "rm -rf \"\$TMP\""
export PYTHONDONTWRITEBYTECODE=1 GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
unset BK_TASK_DIR BK_HARNESS BK_MODEL BK_PROVIDER BARRILETE_MODEL BARRILETE_PROVIDER CLAUDECODE CLAUDE_PROJECT_DIR
out=""

# proyecto <nombre> <días del commit>: a project with the kit's scripts, a docs/agents/classes.yml that maps user-correction to
# unhandled-input, and one commit dated that many days ago (0 is now). Its store is still empty.
proyecto() {
  local p="$TMP/$1" fecha
  fecha=$(python3 -c 'import datetime as d, sys; print((d.datetime.now(d.timezone.utc) - d.timedelta(days=int(sys.argv[1]))).strftime("%Y-%m-%dT%H:%M:%SZ"))' "$2")
  mkdir -p "$p/scripts" "$p/docs/agents" "$p/.barrilete/learning"
  cp -R "$RAIZ/scripts/agents" "$p/scripts/"
  rm -rf "$p/scripts/agents/__pycache__"
  printf -- '- id: stale-docs\n  description: docs\n- id: unhandled-input\n  description: input\n  deviations: [user-correction]\n- id: wrong-command\n  description: command\n' >"$p/docs/agents/classes.yml"
  printf '{"project": "%s"}\n' "$1" >"$p/.agent-kit.json"
  git -C "$p" init -q -b main && git -C "$p" add -A && GIT_AUTHOR_DATE="$fecha" GIT_COMMITTER_DATE="$fecha" git -C "$p" commit -qm base
}

# linea <archivo> <texto>: the file has a line that is exactly that text; contiene: it has that text somewhere. A missing file is a
# failed case (status 1), not a crash: the grep runs only when the file is there
linea() { [ -f "$1" ] && grep -Fqx -- "$2" "$1"; }
contiene() { [ -f "$1" ] && grep -Fq -- "$2" "$1"; }

# ev.py <events.jsonl> <días>:<kind>:<class>[:<pr>|:<task_id>] …: appends one event per spec, dated that many days before now (a
# float is fine); the fourth field is a PR number, or a task id (task_…) for an event with no PR
cat >"$TMP/ev.py" <<'PY'
import datetime as d, json, sys
ahora = d.datetime.now(d.timezone.utc)
with open(sys.argv[1], "a") as f:
    for spec in sys.argv[2:]:
        partes = spec.split(":")
        dias, kind, clase = partes[:3]
        ts = (ahora - d.timedelta(days=float(dias))).strftime("%Y-%m-%dT%H:%M:%SZ")
        e = {"v": 1, "ts": ts, "project": "p", "kind": kind, "model": "claude-sonnet-5-5", "harness": "claude-code"}
        e["class"] = clase
        if len(partes) > 3 and partes[3].startswith("task_"):
            e["task_id"] = partes[3]
        elif len(partes) > 3:
            e["pr"] = int(partes[3])
        f.write(json.dumps(e) + "\n")
PY

# --- 1. draft rules go to stdout, or to the --out directory the caller gives; the main checkout gets nothing ---
P="$TMP/repite"
proyecto repite 0
cd "$P" || exit 2
EVL="$P/.barrilete/learning/events.jsonl"
python3 "$TMP/ev.py" "$EVL" 1:finding:stale-docs:1 3:finding:stale-docs:2 3:finding:stale-docs:3 \
  2:finding:unhandled-input:4 2:finding:unhandled-input:5 5:deviation:user-correction:6 \
  1:finding:wrong-command:7 2:finding:wrong-command:8 20:finding:wrong-command:9 3:deviation:user-denied:10 \
  1:finding:other:11 1:finding:other:12 1:finding:other:13 \
  1:finding:no-listed:14 2:finding:no-listed:15 3:finding:no-listed:16
ANTES=$(python3 -c 'import sys; print(sum(1 for _ in open(sys.argv[1])))' "$EVL")
O="$TMP/salida"
tap_run out 0 python3 "$P/scripts/agents/learning.py" propose --out "$O"
[ "$TAP_RC" -eq 0 ]; tap_check $? "propose --out exits 0"
[ -f "$O/stale-docs-observed.md" ]; tap_check $? "3 findings in 14 days are drafted into the --out directory as stale-docs-observed.md"
[ -f "$O/unhandled-input-observed.md" ]; tap_check $? "2 findings and a deviation mapped to their class in 14 days count as 3"
[ ! -e "$O/wrong-command-observed.md" ]; tap_check $? "2 findings in 14 days and one 20 days old do not repeat the class"
[ ! -e "$O/other-observed.md" ]; tap_check $? "the reserved class other is never drafted"
[ ! -e "$O/no-listed-observed.md" ]; tap_check $? "a class that classes.yml does not list is never drafted, whatever its findings say"
linea "$O/stale-docs-observed.md" "status: proposed"; tap_check $? "the draft has status: proposed"
linea "$O/stale-docs-observed.md" "id: stale-docs-observed"; tap_check $? "the draft id is <class>-observed, the same as its file name"
linea "$O/stale-docs-observed.md" "classes: [stale-docs]"; tap_check $? "the draft names its class in classes"
linea "$O/stale-docs-observed.md" "origin: observed"; tap_check $? "the draft says it was observed"
linea "$O/stale-docs-observed.md" "applies_to: implementer"; tap_check $? "the draft defaults to applies_to: implementer, which the person adjusts when merging"
linea "$O/stale-docs-observed.md" 'scope: "*"'; tap_check $? "the draft defaults to scope: \"*\", which the person adjusts when merging"
contiene "$O/stale-docs-observed.md" "3 times in 14 days"; tap_check $? "the body says how many times the class repeated"
[ ! -d "$P/.barrilete/rules" ]; tap_check $? "propose --out writes nothing into the main checkout's .barrilete/rules"
tap_run out 0 python3 "$P/scripts/agents/learning.py" propose
[ "$TAP_RC" -eq 0 ]; tap_check $? "propose without --out exits 0"
[[ "$out" == *"id: unhandled-input-observed"* ]]; tap_check $? "without --out the drafts are printed on stdout"
[[ "$out" == *"status: proposed"* ]]; tap_check $? "the stdout drafts carry their status"
[ ! -d "$P/.barrilete/rules" ]; tap_check $? "printing the drafts writes nothing into the main checkout"
[ "$(python3 -c 'import sys; print(sum(1 for _ in open(sys.argv[1])))' "$EVL")" -eq "$ANTES" ]; tap_check $? "propose writes no learning event"

# --- 1b. a class repeats in 3 distinct PRs: the same PR three times is not a repeat, and an event with no PR does not count ---
M="$TMP/mismo-pr"
proyecto mismo-pr 0
cd "$M" || exit 2
python3 "$TMP/ev.py" "$M/.barrilete/learning/events.jsonl" 1:finding:stale-docs:7 2:finding:stale-docs:7 3:finding:stale-docs:7
tap_run out 0 python3 "$M/scripts/agents/learning.py" propose --out "$TMP/mismo-pr-salida"
[ ! -e "$TMP/mismo-pr-salida/stale-docs-observed.md" ]; tap_check $? "3 findings in the same PR in 14 days are not a repeat: the class needs 3 distinct PRs"

N="$TMP/sin-pr"
proyecto sin-pr 0
cd "$N" || exit 2
python3 "$TMP/ev.py" "$N/.barrilete/learning/events.jsonl" 1:finding:stale-docs:1 2:finding:stale-docs:2 3:finding:stale-docs
tap_run out 0 python3 "$N/scripts/agents/learning.py" propose --out "$TMP/sin-pr-salida"
[ ! -e "$TMP/sin-pr-salida/stale-docs-observed.md" ]; tap_check $? "an event with neither a PR nor a task_id does not count toward the 3 distinct units"

# --- 1c. an event with no PR counts by its task_id, as if that task were a PR; with neither, it does not count ---
T="$TMP/tarea-sin-pr"
proyecto tarea-sin-pr 0
cd "$T" || exit 2
python3 "$TMP/ev.py" "$T/.barrilete/learning/events.jsonl" 1:deviation:user-correction:task_a1 2:deviation:user-correction:task_b2 3:deviation:user-correction:task_c3
tap_run out 0 python3 "$T/scripts/agents/learning.py" propose --out "$TMP/tarea-salida"
[ -f "$TMP/tarea-salida/unhandled-input-observed.md" ]; tap_check $? "3 deviations from 3 distinct task_ids with no PR repeat the class: each task counts as a PR"
contiene "$TMP/tarea-salida/unhandled-input-observed.md" "task task_a1"; tap_check $? "the evidence names the task of an event with no PR"

M2="$TMP/mixto"
proyecto mixto 0
cd "$M2" || exit 2
python3 "$TMP/ev.py" "$M2/.barrilete/learning/events.jsonl" 1:finding:stale-docs:1 2:finding:stale-docs:2 3:finding:stale-docs:task_d4
tap_run out 0 python3 "$M2/scripts/agents/learning.py" propose --out "$TMP/mixto-salida"
[ -f "$TMP/mixto-salida/stale-docs-observed.md" ]; tap_check $? "two PRs and one task with no PR make 3 distinct units"

R3="$TMP/misma-tarea"
proyecto misma-tarea 0
cd "$R3" || exit 2
python3 "$TMP/ev.py" "$R3/.barrilete/learning/events.jsonl" 1:finding:stale-docs:task_e5 2:finding:stale-docs:task_e5 3:finding:stale-docs:task_e5
tap_run out 0 python3 "$R3/scripts/agents/learning.py" propose --out "$TMP/misma-tarea-salida"
[ ! -e "$TMP/misma-tarea-salida/stale-docs-observed.md" ]; tap_check $? "3 events from the same task with no PR are one unit, not a repeat"

# --- 2. a rule already in the main checkout is not drafted again, and a draft already in --out is not overwritten ---
X="$TMP/existente"
proyecto existente 0
cd "$X" || exit 2
mkdir -p "$X/.barrilete/rules"
printf 'KEEP\n' >"$X/.barrilete/rules/stale-docs-observed.md"
python3 "$TMP/ev.py" "$X/.barrilete/learning/events.jsonl" 1:finding:stale-docs:1 2:finding:stale-docs:2 3:finding:stale-docs:3 1:finding:unhandled-input:4 2:finding:unhandled-input:5 3:finding:unhandled-input:6
tap_run out 0 python3 "$X/scripts/agents/learning.py" propose
[[ "$out" == *"already there: .barrilete/rules/stale-docs-observed.md"* ]]; tap_check $? "a class whose rule is already in .barrilete/rules is reported as already there"
[[ "$out" == *"id: unhandled-input-observed"* ]]; tap_check $? "a class that repeats next to an existing rule is still drafted"
linea "$X/.barrilete/rules/stale-docs-observed.md" "KEEP"; tap_check $? "the existing rule in the main checkout is not overwritten"
mkdir -p "$TMP/ya"
printf 'KEEP\n' >"$TMP/ya/stale-docs-observed.md"
tap_run out 0 python3 "$X/scripts/agents/learning.py" propose --out "$TMP/ya"
linea "$TMP/ya/stale-docs-observed.md" "KEEP"; tap_check $? "a draft already in the --out directory is not overwritten"

# --- 3. the silent-stream alert: commits in the last 3 days and no learning event in that span ---
S="$TMP/silencio"
proyecto silencio 0
cd "$S" || exit 2
tap_run out 0 python3 "$S/scripts/agents/learning.py" propose
[[ "$out" == *"silent stream"* ]]; tap_check $? "commits in the last 3 days and no event at all: the alert shows"

C="$TMP/con-eventos"
proyecto con-eventos 0
cd "$C" || exit 2
python3 "$TMP/ev.py" "$C/.barrilete/learning/events.jsonl" 1:finding:stale-docs:1
tap_run out 0 python3 "$C/scripts/agents/learning.py" propose
[[ "$out" != *"silent stream"* ]]; tap_check $? "commits and an event in the last 3 days: no alert"

E="$TMP/evento-viejo"
proyecto evento-viejo 0
cd "$E" || exit 2
python3 "$TMP/ev.py" "$E/.barrilete/learning/events.jsonl" 4:finding:stale-docs:1
tap_run out 0 python3 "$E/scripts/agents/learning.py" propose
[[ "$out" == *"silent stream"* ]]; tap_check $? "the only event is 4 days old, outside the 3-day span: the alert shows"

V="$TMP/viejo"
proyecto viejo 10
cd "$V" || exit 2
tap_run out 0 python3 "$V/scripts/agents/learning.py" propose
[[ "$out" != *"silent stream"* ]]; tap_check $? "no commit in the last 3 days and no event: no alert"

# the events of an A/B run (#433: their task_id is in an ab_run) are an experiment: they do not count towards a proposal
A="$TMP/experimento"
proyecto experimento 0
cd "$A" || exit 2
EVL="$A/.barrilete/learning/events.jsonl"
python3 "$TMP/ev.py" "$EVL" 1:deviation:user-correction:task_ab1 1:deviation:user-correction:task_ab2 1:deviation:user-correction:task_ab3 \
  1:finding:stale-docs:task_ab4 1:finding:stale-docs:task_ab5 1:finding:stale-docs:task_ab6 \
  1:finding:wrong-command:1 1:finding:wrong-command:2 1:finding:wrong-command:3
python3 - "$EVL" <<'PY2'
import json, sys
with open(sys.argv[1], "a") as f:
    for n in range(1, 7):
        f.write(json.dumps({"v": 1, "ts": "2026-01-01T00:00:00Z", "project": "p", "kind": "ab_run", "model": "sonnet", "harness": "claude-code",
                            "rule_id": "r", "arm": "with", "outcome": "pass", "pr": 9, "task_id": "task_ab%d" % n}) + "\n")
PY2
OA="$TMP/salida-ab"
tap_run out 0 python3 "$A/scripts/agents/learning.py" propose --out "$OA"
[[ -f "$OA/wrong-command-observed.md" && ! -e "$OA/unhandled-input-observed.md" ]]; tap_check $? "deviations of A/B runs do not count towards a proposal"
[[ -f "$OA/wrong-command-observed.md" && ! -e "$OA/stale-docs-observed.md" ]]; tap_check $? "findings of A/B runs do not count towards a proposal"

tap_done
