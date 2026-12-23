#!/usr/bin/env bash
# shellcheck disable=SC2154,SC2016,SC2319  # out is set by tap_run
# Tests of `learning.py propose` (kit/ADR-012 D10, #431): a class that repeats 3 times in 14 days (its findings, and the
# deviations mapped to it) gets .barrilete/rules/<class>-observed.md with status: proposed, and a project with commits in the
# last 3 days and no learning event in that span gets the silent-stream alert. No network: the events are written relative to now.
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

# ev.py <events.jsonl> <días>:<kind>:<class> …: appends one event per spec, dated that many days before now (a float is fine)
cat >"$TMP/ev.py" <<'PY'
import datetime as d, json, sys
ahora = d.datetime.now(d.timezone.utc)
with open(sys.argv[1], "a") as f:
    for spec in sys.argv[2:]:
        dias, kind, clase = spec.split(":")
        ts = (ahora - d.timedelta(days=float(dias))).strftime("%Y-%m-%dT%H:%M:%SZ")
        e = {"v": 1, "ts": ts, "project": "p", "kind": kind, "model": "claude-sonnet-5-5", "harness": "claude-code"}
        e["class"] = clase
        f.write(json.dumps(e) + "\n")
PY

# --- 1. a class that repeats: 3 findings in 14 days, 2 findings and a mapped deviation, and the cases that must not propose ---
P="$TMP/repite"
proyecto repite 0
cd "$P" || exit 2
EVL="$P/.barrilete/learning/events.jsonl"
python3 "$TMP/ev.py" "$EVL" 1:finding:stale-docs 3:finding:stale-docs 3:finding:stale-docs \
  2:finding:unhandled-input 2:finding:unhandled-input 5:deviation:user-correction \
  1:finding:wrong-command 2:finding:wrong-command 20:finding:wrong-command 3:deviation:user-denied \
  1:finding:other 1:finding:other 1:finding:other \
  1:finding:no-listed 2:finding:no-listed 3:finding:no-listed
ANTES=$(python3 -c 'import sys; print(sum(1 for _ in open(sys.argv[1])))' "$EVL")
tap_run out 0 python3 "$P/scripts/agents/learning.py" propose
tap_check $? "propose exits 0"
R="$P/.barrilete/rules"
[ -f "$R/stale-docs-observed.md" ]; tap_check $? "3 findings in 14 days write .barrilete/rules/stale-docs-observed.md"
[ -f "$R/unhandled-input-observed.md" ]; tap_check $? "2 findings and a deviation mapped to their class in 14 days count as 3"
[ ! -e "$R/wrong-command-observed.md" ]; tap_check $? "2 findings in 14 days and one 20 days old do not repeat the class"
[ ! -e "$R/other-observed.md" ]; tap_check $? "the reserved class other is never proposed"
[ ! -e "$R/no-listed-observed.md" ]; tap_check $? "a class that classes.yml does not list is never proposed, whatever its findings say"
linea "$R/stale-docs-observed.md" "status: proposed"; tap_check $? "the proposal has status: proposed"
linea "$R/stale-docs-observed.md" "id: stale-docs-observed"; tap_check $? "the proposal id is <class>-observed, the same as its file name"
linea "$R/stale-docs-observed.md" "classes: [stale-docs]"; tap_check $? "the proposal names its class in classes"
linea "$R/stale-docs-observed.md" "origin: observed"; tap_check $? "the proposal says it was observed"
contiene "$R/stale-docs-observed.md" "3 times in 14 days"; tap_check $? "the body says how many times the class repeated"
[[ "$out" == *"stale-docs-observed"* ]]; tap_check $? "the output names the proposal it wrote"
[ "$(python3 -c 'import sys; print(sum(1 for _ in open(sys.argv[1])))' "$EVL")" -eq "$ANTES" ]; tap_check $? "propose writes no learning event"

# --- 2. an existing proposal is not overwritten ---
X="$TMP/existente"
proyecto existente 0
cd "$X" || exit 2
mkdir -p "$X/.barrilete/rules"
printf 'KEEP\n' >"$X/.barrilete/rules/stale-docs-observed.md"
python3 "$TMP/ev.py" "$X/.barrilete/learning/events.jsonl" 1:finding:stale-docs 2:finding:stale-docs 3:finding:stale-docs 1:finding:unhandled-input 2:finding:unhandled-input 3:finding:unhandled-input
tap_run out 0 python3 "$X/scripts/agents/learning.py" propose
[ -f "$X/.barrilete/rules/unhandled-input-observed.md" ]; tap_check $? "a class that repeats next to an existing proposal is proposed"
linea "$X/.barrilete/rules/stale-docs-observed.md" "KEEP"; tap_check $? "a class that repeats does not overwrite a proposal that is already there"

# --- 3. the silent-stream alert: commits in the last 3 days and no learning event in that span ---
S="$TMP/silencio"
proyecto silencio 0
cd "$S" || exit 2
tap_run out 0 python3 "$S/scripts/agents/learning.py" propose
[[ "$out" == *"silent stream"* ]]; tap_check $? "commits in the last 3 days and no event at all: the alert shows"

C="$TMP/con-eventos"
proyecto con-eventos 0
cd "$C" || exit 2
python3 "$TMP/ev.py" "$C/.barrilete/learning/events.jsonl" 1:finding:stale-docs
tap_run out 0 python3 "$C/scripts/agents/learning.py" propose
[[ "$out" != *"silent stream"* ]]; tap_check $? "commits and an event in the last 3 days: no alert"

E="$TMP/evento-viejo"
proyecto evento-viejo 0
cd "$E" || exit 2
python3 "$TMP/ev.py" "$E/.barrilete/learning/events.jsonl" 4:finding:stale-docs
tap_run out 0 python3 "$E/scripts/agents/learning.py" propose
[[ "$out" == *"silent stream"* ]]; tap_check $? "the only event is 4 days old, outside the 3-day span: the alert shows"

V="$TMP/viejo"
proyecto viejo 10
cd "$V" || exit 2
tap_run out 0 python3 "$V/scripts/agents/learning.py" propose
[[ "$out" != *"silent stream"* ]]; tap_check $? "no commit in the last 3 days and no event: no alert"

tap_done
