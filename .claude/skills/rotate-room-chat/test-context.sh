#!/usr/bin/env bash
# shellcheck disable=SC2154,SC2319  # out lo asigna tap_run; el $? de una aserción es el de la aserción
# Tests de .claude/skills/rotate-room-chat/context.py: cuánto contexto lleva el chat de sala de cada bot (#426).
# Arma una base como la de Orca (agent-session-domain.db) y sesiones de Claude de ejemplo; un orca falso en PATH dice qué
# chats están cerrados.
# Uso: bash .claude/skills/rotate-room-chat/test-context.sh
set -uo pipefail
RAIZ=$(cd "$(dirname "$0")/../../.." && pwd)
# shellcheck source=/dev/null
. "$RAIZ/scripts/agents/tap.sh"
tap_begin "$0"
CONTEXT="$RAIZ/.claude/skills/rotate-room-chat/context.py"
TMP=$(mktemp -d "${TMPDIR:-/tmp}/test-context-XXXXXX")
# shellcheck disable=SC2016  # se expande al salir, no ahora
tap_at_exit 'rm -rf "$TMP"'
mkdir -p "$TMP/bin" "$TMP/bots/coord" "$TMP/bots/rev" "$TMP/bots/enc" "$TMP/acct/projects/-bots-coord" "$TMP/acct/projects/-bots-rev"
cat >"$TMP/bin/orca" <<'FAKE'
#!/usr/bin/env bash
printf '%s\n' "$@" >>"$LOG"
[ -z "${FAKE_SLEEP:-}" ] || sleep "$FAKE_SLEEP"
case " $* " in *" --bot gone "*) echo "orca: no bot named gone" >&2; exit 3 ;; esac
[ "${FAKE_ORCA_RC:-0}" = 0 ] || { echo "orca: runtime is not reachable" >&2; exit "$FAKE_ORCA_RC"; }
case "$1 $2" in
  "bot chats") printf '%s\n' '{"ok": true, "result": {"chats": [{"id": "bot-group-member-C1", "closed": false}, {"id": "bot-group-member-R1", "closed": false}, {"id": "bot-group-member-OLD", "closed": true}, {"id": "bot-group-member-NEW", "closed": false}]}}' ;;
  *) echo "orca falso: no conozco $*" >&2; exit 3 ;;
esac
FAKE
chmod +x "$TMP/bin/orca"
export PATH="$TMP/bin:$PATH" LOG="$TMP/orca.log"
unset FAKE_ORCA_RC FAKE_SLEEP ORCA_CLI_COMMAND ORCA_SESSION_DB
printf '%s\n' '{"name": "Coordinador x"}' >"$TMP/bots/coord/bot.json"
printf '%s\n' '{"name": "Reviewer x"}' >"$TMP/bots/rev/bot.json"
printf '%s\n' '{"name": "Encargado x"}' >"$TMP/bots/enc/bot.json"

# Sesión del coordinador: un turno viejo más grande, el último del hilo principal (10 + 260000 + 5000 = 265010) y uno
# de un subagente (isSidechain) después, más chico. Cuenta el último del hilo principal.
cat >"$TMP/acct/projects/-bots-coord/S1.jsonl" <<'JSONL'
{"type": "user", "isSidechain": false, "message": {"role": "user", "content": "hola"}}
{"type": "assistant", "isSidechain": false, "message": {"role": "assistant", "usage": {"input_tokens": 5, "cache_read_input_tokens": 400000, "cache_creation_input_tokens": 1000, "output_tokens": 50}}}
{"type": "system", "subtype": "compact_boundary"}
{"type": "assistant", "isSidechain": false, "message": {"role": "assistant", "usage": {"input_tokens": 10, "cache_read_input_tokens": 260000, "cache_creation_input_tokens": 5000, "output_tokens": 80}}}
{"type": "assistant", "isSidechain": true, "message": {"role": "assistant", "usage": {"input_tokens": 3, "cache_read_input_tokens": 9000, "cache_creation_input_tokens": 0, "output_tokens": 10}}}
JSONL
# Sesión del reviewer: 120000.
cat >"$TMP/acct/projects/-bots-rev/S2.jsonl" <<'JSONL'
{"type": "assistant", "isSidechain": false, "message": {"role": "assistant", "usage": {"input_tokens": 0, "cache_read_input_tokens": 100000, "cache_creation_input_tokens": 20000, "output_tokens": 80}}}
JSONL
cp "$TMP/acct/projects/-bots-coord/S1.jsonl" "$TMP/acct/projects/-bots-coord/S9.jsonl"
# Sesión del encargado: 249600, justo debajo del umbral.
printf '%s\n' '{"type": "assistant", "isSidechain": false, "message": {"role": "assistant", "usage": {"input_tokens": 0, "cache_read_input_tokens": 249600, "cache_creation_input_tokens": 0}}}' >"$TMP/acct/projects/-bots-rev/S3.jsonl"
cat >"$TMP/mkdb.py" <<'PY'
import json, sqlite3, sys
t = sys.argv[1]
db = sqlite3.connect(t + "/orca.db")
db.execute("CREATE TABLE agent_session_records (session_id TEXT PRIMARY KEY, record_json TEXT NOT NULL)")
def rec(sid, bot, chain, title="Sala x"):
    r = {"sessionId": sid, "launchDirectory": t + "/bots/" + bot, "accountHome": {"variable": "CLAUDE_CONFIG_DIR", "path": t + "/acct"},
         "conversationName": title, "providerHandleChain": [{"handle": {"provider": "claude", "sessionId": s}} for s in chain]}
    db.execute("INSERT INTO agent_session_records VALUES (?, ?)", (sid, json.dumps(r)))
rec("bot-group-member-C1", "coord", ["S0", "S1"])
rec("bot-group-member-R1", "rev", ["S2"])
rec("bot-group-member-NEW", "rev", [])
rec("bot-group-member-OLD", "coord", ["S9"])
rec("bot-group-member-E1", "enc", ["S3"])
rec("home-chat-1", "coord", ["S1"], "Home")
db.commit()
PY
python3 "$TMP/mkdb.py" "$TMP"
DB="$TMP/orca.db"
cp "$DB" "$TMP/orca.db.antes"
printf '%s\n' 'import sqlite3, sys' 'db = sqlite3.connect(sys.argv[1])' 'db.executescript(open(sys.argv[2]).read())' 'db.commit()' >"$TMP/sql.py"

# Por defecto: bot, chat de sala y contexto de cada chat abierto; marca los que pasan 250k.
: >"$LOG"; tap_run out 0 python3 "$CONTEXT" --db "$DB"
grep -q 'Coordinador x' <<<"$out"; tap_check $? "muestra el nombre del bot (de su bot.json)"
grep -q 'bot-group-member-C1' <<<"$out"; tap_check $? "muestra el chat de sala"
grep -q 'Coordinador x.*bot-group-member-C1.*265k' <<<"$out"; tap_check $? "muestra el contexto del último turno del hilo principal"
grep -q 'bot-group-member-C1.*OVER' <<<"$out"; tap_check $? "marca el chat que pasa el umbral"
grep -q 'bot-group-member-R1.*120k' <<<"$out"; tap_check $? "mide cada chat con su propia sesión"
[[ $out != *"bot-group-member-R1"*OVER* ]]; tap_check $? "no marca un chat debajo del umbral"
[[ $out != *home-chat-1* ]]; tap_check $? "no lista chats que no son de sala"
[[ $out != *bot-group-member-OLD* ]]; tap_check $? "no lista un chat de sala cerrado"
grep -q 'bot-group-member-NEW.*no session' <<<"$out"; tap_check $? "un chat que no corrió todavía dice no session"
grep -qx -- --all "$LOG"; tap_check $? "pregunta a orca qué chats están cerrados"
cmp -s "$DB" "$TMP/orca.db.antes"; tap_check $? "no cambia la base de Orca"

# Justo debajo del umbral no se muestra como si lo alcanzara (redondea para abajo).
grep -q 'bot-group-member-E1.*249k' <<<"$out"; tap_check $? "redondea el contexto para abajo"

# El umbral se configura.
tap_run out 0 python3 "$CONTEXT" --db "$DB" --threshold 100000
grep -q 'bot-group-member-R1.*OVER' <<<"$out"; tap_check $? "--threshold cambia el umbral"
tap_run out 0 python3 "$CONTEXT" --db "$DB" --threshold 100k
grep -q 'bot-group-member-R1.*OVER' <<<"$out"; tap_check $? "--threshold acepta k"

# --all suma los cerrados; --json da los números exactos.
tap_run out 0 python3 "$CONTEXT" --db "$DB" --all
grep -q 'bot-group-member-OLD' <<<"$out"; tap_check $? "--all lista también los cerrados"
tap_run out 0 python3 "$CONTEXT" --db "$DB" --json
grep -q '"context": 265010' <<<"$out"; tap_check $? "--json da el contexto exacto"
grep -q '"over": true' <<<"$out"; tap_check $? "--json marca los que pasan el umbral"

# La base sale de ORCA_SESSION_DB si no hay --db.
ORCA_SESSION_DB="$DB" tap_run out 0 python3 "$CONTEXT"
grep -q 'bot-group-member-C1' <<<"$out"; tap_check $? "toma la base de ORCA_SESSION_DB"

# Si orca no contesta, mide igual y avisa que no sabe cuáles están cerrados.
export FAKE_ORCA_RC=3
tap_run out 0 python3 "$CONTEXT" --db "$DB"
grep -q 'bot-group-member-C1.*OVER' <<<"$out"; tap_check $? "sin orca mide igual"
grep -qi 'closed' <<<"$out"; tap_check $? "sin orca avisa que no sabe cuáles están cerrados"
unset FAKE_ORCA_RC

# Si orca falla para un bot (su casa ya no está), los chats cerrados de los otros siguen sin listarse.
printf '%s\n' "INSERT INTO agent_session_records VALUES ('bot-group-member-G1', json_object('launchDirectory', '$TMP/bots/gone', 'accountHome', json_object('path', '$TMP/acct'), 'providerHandleChain', json_array()));" >"$TMP/gone.sql"
cp "$DB" "$TMP/gone.db"
python3 "$TMP/sql.py" "$TMP/gone.db" "$TMP/gone.sql"
tap_run out 0 python3 "$CONTEXT" --db "$TMP/gone.db"
[[ $out != *bot-group-member-OLD* ]]; tap_check $? "si orca falla para un bot, los cerrados de los otros siguen ocultos"

# Si orca no contesta a tiempo, mide igual y avisa.
export FAKE_SLEEP=5
tap_run out 0 python3 "$CONTEXT" --db "$DB" --timeout 1
grep -q 'Could not ask' <<<"$out"; tap_check $? "si orca no contesta a tiempo avisa y mide igual"
unset FAKE_SLEEP

# Un transcript con un usage que no es un número no rompe el medidor: ese turno no cuenta.
printf '%s\n' '{"type": "assistant", "isSidechain": false, "message": {"role": "assistant", "usage": {"input_tokens": "x", "cache_read_input_tokens": null}}}' >"$TMP/acct/projects/-bots-rev/S4.jsonl"
printf '%s\n' "INSERT INTO agent_session_records VALUES ('bot-group-member-B1', json_object('launchDirectory', '$TMP/bots/rev', 'accountHome', json_object('path', '$TMP/acct'), 'providerHandleChain', json_array(json_object('handle', json_object('sessionId', 'S4')))));" >"$TMP/raro.sql"
cp "$DB" "$TMP/raro.db"
python3 "$TMP/sql.py" "$TMP/raro.db" "$TMP/raro.sql"
tap_run out 0 python3 "$CONTEXT" --db "$TMP/raro.db"
grep -q 'bot-group-member-B1.*no turns yet' <<<"$out"; tap_check $? "un usage que no es un número no cuenta y no rompe el medidor"

# Si Orca cambió el esquema, no adivina: 65 con un mensaje claro.
cp "$DB" "$TMP/otra.db"
printf '%s\n' 'ALTER TABLE agent_session_records RENAME TO otra;' >"$TMP/rename.sql"
python3 "$TMP/sql.py" "$TMP/otra.db" "$TMP/rename.sql"
tap_run out 65 python3 "$CONTEXT" --db "$TMP/otra.db"
[ "$TAP_RC" = 65 ]; tap_check $? "esquema cambiado: termina con 65"
grep -qi 'schema' <<<"$out"; tap_check $? "esquema cambiado: dice que cambió el esquema"

# Un registro sin launchDirectory también es un esquema que cambió.
printf '%s\n' "UPDATE agent_session_records SET record_json = json_remove(record_json, '\$.launchDirectory') WHERE session_id = 'bot-group-member-R1';" >"$TMP/sin-dir.sql"
cp "$DB" "$TMP/sin-dir.db"
python3 "$TMP/sql.py" "$TMP/sin-dir.db" "$TMP/sin-dir.sql"
tap_run out 65 python3 "$CONTEXT" --db "$TMP/sin-dir.db"
[ "$TAP_RC" = 65 ]; tap_check $? "registro sin launchDirectory: termina con 65"

# Un registro sin providerHandleChain también: no se toma como un chat que no corrió todavía.
printf '%s\n' "UPDATE agent_session_records SET record_json = json_remove(record_json, '\$.providerHandleChain') WHERE session_id = 'bot-group-member-R1';" >"$TMP/sin-cadena.sql"
cp "$DB" "$TMP/sin-cadena.db"
python3 "$TMP/sql.py" "$TMP/sin-cadena.db" "$TMP/sin-cadena.sql"
tap_run out 65 python3 "$CONTEXT" --db "$TMP/sin-cadena.db"
[ "$TAP_RC" = 65 ]; tap_check $? "registro sin providerHandleChain: termina con 65"
grep -q 'providerHandleChain' <<<"$out"; tap_check $? "registro sin providerHandleChain: dice qué falta"

# Sin la base: 66, y no la crea.
tap_run out 66 python3 "$CONTEXT" --db "$TMP/no-existe.db"
[ "$TAP_RC" = 66 ]; tap_check $? "sin la base termina con 66"
[ ! -e "$TMP/no-existe.db" ]; tap_check $? "sin la base no la crea"

tap_done
