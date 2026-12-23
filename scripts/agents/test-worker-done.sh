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
TMP=$(cd "$(mktemp -d "${TMPDIR:-/tmp}/test-worker-done-XXXXXX")" && pwd -P)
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
unset BK_TASK_DIR ORCA_FALSO_RC BK_MODEL BARRILETE_MODEL BK_HARNESS BK_PROVIDER BARRILETE_PROVIDER
export PYTHONDONTWRITEBYTECODE=1 GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
# Un proyecto de prueba con su copia de los scripts: worker-done.sh deja su task_end en el store de ESTE proyecto, nunca en el real (#440).
P="$TMP/proyecto"
mkdir -p "$P/scripts" "$P/.barrilete" "$P/.claude/agents"
cp -R "$RAIZ/scripts/agents" "$P/scripts/"
rm -rf "$P/scripts/agents/__pycache__"
git init -q -b claude/9-algo "$P"
git -C "$P" add -A && git -C "$P" commit -qm base
cd "$P" || exit 2
DONE="$P/scripts/agents/worker-done.sh"
EVL="$P/.barrilete/learning/events.jsonl"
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

# --- 440 (ADR-012 D11): un worker deja su task_end, con el task_id de Orca, el rules_ref de su rol y el modelo ---
# eventos <archivo>: "n=<líneas>" y, por evento, "kind outcome" y sus campos "k=v".
cat >"$TMP/ev.py" <<'PY'
import json, os, sys
ls = open(sys.argv[1], encoding="utf-8").read().splitlines() if os.path.exists(sys.argv[1]) else []
print("n=%d" % len(ls))
for l in ls:
    e = json.loads(l)
    print("raw=" + l)
    print(e.get("kind"), e.get("outcome"))
    for k in sorted(e):
        print("%s=%s" % (k, e[k]))
PY
eventos() { tap_run ev 0 python3 "$TMP/ev.py" "$EVL"; }
bloque() { printf 'antes\n<!-- rules:begin o/barrilete-rules@9abec4a (generated) -->\n## Rules\n- %s\n<!-- rules:end -->\n' "$1"; }
bloque "común" >"$P/AGENTS.md"
bloque "del implementer" >"$P/.claude/agents/implementer.md"
bloque "del reviewer" >"$P/.claude/agents/reviewer.md"
printf 'repo=o/barrilete-rules\nsha=9abec4a99f6d1dfc7f1d879e9f20427db60500e0\n' >"$P/.barrilete/rules.lock"
tap_run RI 0 python3 "$P/scripts/agents/learning.py" rules-ref implementer
tap_run RR 0 python3 "$P/scripts/agents/learning.py" rules-ref reviewer
OT=(--task task_36acabee2e54 --dispatch ctx_1 --from orca_session_id:w1)
GD=$(git -C "$P" rev-parse --absolute-git-dir)
# Cada caso es un worker nuevo: sin store y sin la marca de cierre que deja worker-done.sh en el git dir.
reinicia() { rm -rf "$P/.barrilete/learning"; rm -f "$GD"/barrilete-task-end-*; }

reinicia; : >"$LOG"
tap_run out 0 "$DONE" "${OT[@]}" --role implementer --model claude-sonnet-5-5 --body "x. y. z." pr 412
eventos
grep -qx 'n=1' <<<"$ev"; tap_check $? "440 pr: deja exactamente un task_end"
grep -qx 'task_end completed' <<<"$ev"; tap_check $? "440 pr: el outcome es completed"
grep -qx 'task_id=task_36acabee2e54' <<<"$ev"; tap_check $? "440 pr: lleva el task id de Orca"
grep -qx "rules_ref=$RI" <<<"$ev"; tap_check $? "440 pr: lleva el rules_ref del rol implementer"
grep -qx 'role=implementer' <<<"$ev"; tap_check $? "440 pr: lleva el rol"
grep -qx 'pr=412' <<<"$ev"; tap_check $? "432 pr: el task_end lleva el número del PR"
grep -qx 'model=claude-sonnet-5-5' <<<"$ev"; tap_check $? "440 pr: lleva el modelo con el que se lanzó"
recibio --type worker_done; tap_check $? "440 pr: manda el worker_done igual"
tap_run chk 0 python3 "$P/scripts/agents/learning.py" validate "$EVL"
[ "$TAP_RC" -eq 0 ]; tap_check $? "440 pr: el task_end pasa el validador"

reinicia
tap_run out 0 "$DONE" "${OT[@]}" --role reviewer --body "x. y. z." blockers
eventos
grep -qx 'task_end completed' <<<"$ev"; tap_check $? "440 blockers: es completed (la revisión terminó)"
[[ "$ev" != *$'\npr='* ]]; tap_check $? "432 blockers: el task_end no lleva pr"
grep -qx "rules_ref=$RR" <<<"$ev"; tap_check $? "440 reviewer: el rules_ref es el del rol reviewer"
reinicia
tap_run out 0 "$DONE" "${OT[@]}" --role implementer --body "x. y. z." dropped "falta decidir"
eventos
grep -qx 'task_end failed' <<<"$ev"; tap_check $? "440 dropped: es failed"
reinicia
tap_run out 0 "$DONE" "${OT[@]}" --role implementer --body "x. y. z." escalate "toca auth"
eventos
grep -qx 'task_end failed' <<<"$ev"; tap_check $? "440 escalate: es failed"
grep -q 'toca auth' <<<"$ev"; [ $? -eq 1 ]; tap_check $? "440 escalate: el motivo no va al evento (solo metadatos)"

# Sin rules.lock no hay rules_ref; sin rol tampoco
reinicia; mv "$P/.barrilete/rules.lock" "$TMP/rules.lock"
tap_run out 0 "$DONE" "${OT[@]}" --role implementer --body "x. y. z." pr 412
eventos
grep -qx 'n=1' <<<"$ev"; tap_check $? "440 sin rules.lock: el task_end se escribe"
grep -q '^rules_ref=' <<<"$ev"; [ $? -eq 1 ]; tap_check $? "440 sin rules.lock: no lleva rules_ref"
mv "$TMP/rules.lock" "$P/.barrilete/rules.lock"
reinicia
tap_run out 0 "$DONE" "${OT[@]}" --body "x. y. z." pr 412
eventos
grep -q '^rules_ref=' <<<"$ev"; [ $? -eq 1 ]; tap_check $? "440 sin --role: no lleva rules_ref"
tap_run out 64 "$DONE" "${OT[@]}" --role "Mal Rol" --body "x. y. z." pr 412
[ "$TAP_RC" -eq 64 ]; tap_check $? "440 un --role que no es un slug se rechaza con 64"

# El modelo: sin --model ni variables, el archivo del worktree; --model manda sobre el archivo; sin nada, unknown
reinicia
tap_run out 0 "$DONE" "${OT[@]}" --role implementer --body "x. y. z." pr 412
eventos
grep -qx 'model=unknown' <<<"$ev"; tap_check $? "440 modelo: sin --model, variable ni archivo es unknown"
reinicia; printf 'claude-haiku-5-5\n' >"$GD/barrilete-model"
tap_run out 0 "$DONE" "${OT[@]}" --role implementer --body "x. y. z." pr 412
eventos
grep -qx 'model=claude-haiku-5-5' <<<"$ev"; tap_check $? "440 modelo: sin --model lo toma del archivo del worktree"
reinicia
tap_run out 0 "$DONE" "${OT[@]}" --role implementer --model claude-opus-5-5 --body "x. y. z." pr 412
eventos
grep -qx 'model=claude-opus-5-5' <<<"$ev"; tap_check $? "440 modelo: --model manda sobre el archivo"
reinicia
tap_run out 0 "$DONE" "${OT[@]}" --role implementer --model "no es un modelo" --body "x. y. z." pr 412
eventos
grep -qx 'model=unknown' <<<"$ev"; tap_check $? "440 modelo: un --model inválido da unknown, no se adivina"
rm -f "$GD/barrilete-model"

# Un check_run escrito en ese worker lleva el mismo modelo (lo lee learning.py del mismo archivo)
reinicia; printf 'claude-haiku-5-5\n' >"$GD/barrilete-model"
tap_run out 0 python3 "$P/scripts/agents/learning.py" emit check_run rule_id=r outcome=pass
eventos
grep -qx 'model=claude-haiku-5-5' <<<"$ev"; tap_check $? "440 modelo: un check_run del mismo worker lleva el mismo modelo"
rm -f "$GD/barrilete-model"

# El archivo del modelo es de este worker: al cerrar se borra, así la sesión siguiente del worktree no hereda su modelo
reinicia; printf 'claude-haiku-5-5\n' >"$GD/barrilete-model"
tap_run out 0 "$DONE" "${OT[@]}" --role implementer --body "x. y. z." pr 412
[ ! -e "$GD/barrilete-model" ]; tap_check $? "440 cierre: borra el archivo barrilete-model del worktree"
reinicia; tap_run out 0 python3 "$P/scripts/agents/learning.py" emit check_run rule_id=r outcome=pass
eventos
grep -qx 'model=unknown' <<<"$ev"; tap_check $? "440 cierre: un evento posterior en el worktree no hereda el modelo del worker"

# El archivo del task id es de este worker (#455): al cerrar se borra; el de otra tarea no se toca
reinicia; printf 'task_36acabee2e54\n' >"$GD/barrilete-task-id"
tap_run out 0 "$DONE" "${OT[@]}" --role implementer --body "x. y. z." pr 412
eventos
grep -qx 'task_id=task_36acabee2e54' <<<"$ev"; tap_check $? "455 cierre: con el archivo presente el task_end se escribe con su task id"
[ ! -e "$GD/barrilete-task-id" ]; tap_check $? "455 cierre: borra el archivo barrilete-task-id de su tarea"
reinicia; tap_run out 0 python3 "$P/scripts/agents/learning.py" emit check_run rule_id=r outcome=pass
eventos
grep -q '^task_id=' <<<"$ev"; [ $? -eq 1 ]; tap_check $? "455 cierre: un evento posterior en el worktree no hereda el task id"
reinicia; printf 'task_deotro1\n' >"$GD/barrilete-task-id"
tap_run out 0 "$DONE" "${OT[@]}" --role implementer --body "x. y. z." dropped "el candado es de otro"
[ -e "$GD/barrilete-task-id" ]; tap_check $? "455 cierre: no borra el archivo de otra tarea"
rm -f "$GD/barrilete-task-id"

# Si el evento no se puede escribir, worker_done sale igual y con su estado
printf '{"store": "nube"}\n' >"$P/.barrilete/learning.json"
: >"$LOG"; reinicia
tap_run out 0 "$DONE" "${OT[@]}" --role implementer --body "x. y. z." pr 412
[ "$TAP_RC" -eq 0 ]; tap_check $? "440 escritura fallida: worker-done.sh sale con 0"
recibio --type worker_done; tap_check $? "440 escritura fallida: worker_done se manda igual"
grep -q 'task_end' <<<"$out"; tap_check $? "440 escritura fallida: avisa en una línea que no dejó el task_end"
rm -f "$P/.barrilete/learning.json"

# Si orca falla y el worker repite el cierre, no queda un segundo task_end
reinicia
export ORCA_FALSO_RC=3
tap_run out 3 "$DONE" "${OT[@]}" --role implementer --body "x. y. z." pr 412
unset ORCA_FALSO_RC
tap_run out 0 "$DONE" "${OT[@]}" --role implementer --body "x. y. z." pr 412
eventos
grep -qx 'n=1' <<<"$ev"; tap_check $? "440 reintento: repetir el cierre tras un fallo de orca no duplica el task_end"

# Una entrada inválida (64) no deja task_end
reinicia
tap_run out 64 "$DONE" "${OT[@]}" --role implementer --body "x. y. z." pr abc
eventos
grep -qx 'n=0' <<<"$ev"; tap_check $? "440 entrada inválida: no deja task_end"

tap_done
