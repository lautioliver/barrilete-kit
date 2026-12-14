#!/usr/bin/env bash
# shellcheck disable=SC2154,SC2319  # out lo asigna tap_run; el $? de una aserción es el de la aserción
# Tests de scripts/agents/worker-done.sh: un worker de Orca cierra con worker_done (ADR-009 D10, #392).
# Un orca falso en PATH anota sus argumentos, uno por línea, en $LOG (vacío si no lo llamaron).
# Uso: bash scripts/agents/test-worker-done.sh
set -uo pipefail
RAIZ=$(cd "$(dirname "$0")/../.." && pwd)
# shellcheck source=/dev/null
. "$RAIZ/scripts/agents/tap.sh"
tap_begin "$0"
DONE="$RAIZ/scripts/agents/worker-done.sh"
TMP=$(mktemp -d "${TMPDIR:-/tmp}/test-worker-done-XXXXXX")
# shellcheck disable=SC2016  # se expande al salir, no ahora
tap_at_exit 'rm -rf "$TMP"'
mkdir "$TMP/bin"
cat >"$TMP/bin/orca" <<'FAKE'
#!/usr/bin/env bash
printf '%s\n' "$@" >>"$LOG"
exit "${ORCA_FALSO_RC:-0}"
FAKE
chmod +x "$TMP/bin/orca"
export PATH="$TMP/bin:$PATH" LOG="$TMP/orca.log"
unset BK_TASK_DIR ORCA_FALSO_RC
IDS=(--task task_1 --dispatch ctx_1 --from orca_session_id:w1)

# La línea "<opción>\n<valor>" está en lo que recibió el orca falso.
recibio() {
  local prev="" hit=no l
  while IFS= read -r l; do
    case "$prev" in "$1") case "$l" in "$2") hit=yes ;; esac ;; esac
    prev=$l
  done <"$LOG"
  [ "$hit" = yes ]
}
# Cuántas líneas de $LOG son exactamente "$1".
veces() {
  local n=0 l
  while IFS= read -r l; do case "$l" in "$1") n=$((n + 1)) ;; esac; done <"$LOG"
  echo "$n"
}

# pr <n>: el trabajo terminó, worker_done con succeeded y el resultado en el subject.
: >"$LOG"; tap_run out 0 "$DONE" "${IDS[@]}" --body "Hice X. Encontré Y. Falta Z." pr 412
[ "$TAP_RC" = 0 ]; tap_check $? "pr: termina con 0"
recibio --type worker_done; tap_check $? "pr: manda un worker_done"
recibio --subject "pr 412"; tap_check $? "pr: el subject es pr <n>"
recibio --outcome succeeded; tap_check $? "pr: outcome succeeded"
recibio --task-id task_1; tap_check $? "pr: pasa el task id"
recibio --dispatch-id ctx_1; tap_check $? "pr: pasa el dispatch id"
recibio --from orca_session_id:w1; tap_check $? "pr: pasa el from"
recibio --body "Hice X. Encontré Y. Falta Z."; tap_check $? "pr: pasa el body"
[ "$(veces --environment)" = 0 ]; tap_check $? "pr: no fuerza un environment (usa el comando del preámbulo)"
[ "$(veces orchestration)" = 1 ]; tap_check $? "pr: manda worker_done una sola vez"
[ "$(veces --report-path)" = 0 ]; tap_check $? "pr: sin --report-path no lo pasa"
head -n2 "$LOG" | tr '\n' ' ' | grep -qxF "orchestration send "; tap_check $? "pr: usa orca orchestration send"

# blockers: la revisión terminó, aunque con bloqueantes: succeeded.
: >"$LOG"; tap_run out 0 "$DONE" "${IDS[@]}" --body "Revisé. Hay bloqueantes. Falta arreglarlos." blockers
recibio --subject blockers; tap_check $? "blockers: el subject es blockers"
recibio --outcome succeeded; tap_check $? "blockers: outcome succeeded"

# dropped y escalate: no se pudo terminar: failed, con el motivo en el subject.
: >"$LOG"; tap_run out 0 "$DONE" "${IDS[@]}" --body "Empecé. Falta una decisión. Queda todo." dropped "falta decidir el formato"
recibio --subject "dropped: falta decidir el formato"; tap_check $? "dropped: el subject lleva el motivo"
recibio --outcome failed; tap_check $? "dropped: outcome failed"
: >"$LOG"; tap_run out 0 "$DONE" "${IDS[@]}" --body "Leí el issue. Toca auth. No empecé." escalate "toca auth"
recibio --subject "escalate: toca auth"; tap_check $? "escalate: el subject lleva el motivo"
recibio --outcome failed; tap_check $? "escalate: outcome failed"

# --report-path: el revisor dice dónde dejó el texto de la revisión (campo del payload de Orca).
: >"$LOG"; tap_run out 0 "$DONE" "${IDS[@]}" --body "Revisé. Sin bloqueantes. Nada." --report-path /tmp/revision-412.md pr 412
recibio --report-path /tmp/revision-412.md; tap_check $? "report-path: lo pasa a orca"

# Sin IDs de Orca no es un worker: no llama a orca (el cierre de hoy, bk done, no cambia).
: >"$LOG"; tap_run out 64 "$DONE" --from orca_session_id:w1 --body "x. y. z." pr 412
[ "$TAP_RC" = 64 ]; tap_check $? "sin ids: termina con 64"
[ ! -s "$LOG" ]; tap_check $? "sin ids: no llama a orca"
export BK_TASK_DIR="$TMP/tarea"
: >"$LOG"; tap_run out 64 "$DONE" --from orca_session_id:w1 --body "x. y. z." pr 412
[ ! -s "$LOG" ]; tap_check $? "sin ids con BK_TASK_DIR: no llama a orca"
unset BK_TASK_DIR
# Con uno solo de los dos IDs tampoco.
: >"$LOG"; tap_run out 64 "$DONE" --task task_1 --from orca_session_id:w1 --body "x. y. z." pr 412
[ ! -s "$LOG" ]; tap_check $? "solo task: no llama a orca"
: >"$LOG"; tap_run out 64 "$DONE" --dispatch ctx_1 --from orca_session_id:w1 --body "x. y. z." pr 412
[ ! -s "$LOG" ]; tap_check $? "solo dispatch: no llama a orca"

# Entradas inválidas: 64 y no manda nada.
for args in "pr" "pr abc" "pr 412 413" "dropped" "dropped a b" "escalate" "escalate a b" "blockers extra" "otro" ""; do
  : >"$LOG"
  # shellcheck disable=SC2086  # se parte a propósito en palabras
  tap_run out 64 "$DONE" "${IDS[@]}" --body "x. y. z." $args
  [ "$TAP_RC" = 64 ]; tap_check $? "entrada inválida: termina con 64" "$args"
  [ ! -s "$LOG" ]; tap_check $? "entrada inválida: no manda nada" "$args"
done
: >"$LOG"; tap_run out 64 "$DONE" "${IDS[@]}" --body "x. y. z." dropped ""
[ ! -s "$LOG" ]; tap_check $? "motivo vacío: no manda nada"
: >"$LOG"; tap_run out 64 "$DONE" "${IDS[@]}" --body "x. y. z." escalate "toca auth
y pagos"
[ ! -s "$LOG" ]; tap_check $? "motivo con salto de línea: no manda nada"
: >"$LOG"; tap_run out 64 "$DONE" "${IDS[@]}" pr 412
[ ! -s "$LOG" ]; tap_check $? "sin body: no manda nada"
: >"$LOG"; tap_run out 64 "$DONE" --task task_1 --dispatch ctx_1 --body "x. y. z." pr 412
[ ! -s "$LOG" ]; tap_check $? "sin from: no manda nada"

# Si orca falla, worker-done.sh devuelve su estado (el worker sigue la recuperación que imprime orca).
export ORCA_FALSO_RC=3
: >"$LOG"; tap_run out 3 "$DONE" "${IDS[@]}" --body "x. y. z." pr 412
[ "$TAP_RC" = 3 ]; tap_check $? "orca falla: devuelve su estado"
unset ORCA_FALSO_RC

tap_done
