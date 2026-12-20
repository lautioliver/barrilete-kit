#!/usr/bin/env bash
# shellcheck disable=SC2154,SC2319  # out lo asigna tap_run; el $? de una aserción es el de la aserción
# Tests de .claude/skills/rotate-room-chat/pending.py: las preguntas y handoffs que mandó un chat de sala y siguen
# sin respuesta (#426). Un orca falso en PATH contesta con los JSON de $FAKE y anota sus argumentos en $LOG.
# Uso: bash .claude/skills/rotate-room-chat/test-pending.sh
set -uo pipefail
RAIZ=$(cd "$(dirname "$0")/../../.." && pwd)
# shellcheck source=/dev/null
. "$RAIZ/scripts/agents/tap.sh"
tap_begin "$0"
PENDING="$RAIZ/.claude/skills/rotate-room-chat/pending.py"
TMP=$(mktemp -d "${TMPDIR:-/tmp}/test-pending-XXXXXX")
# shellcheck disable=SC2016  # se expande al salir, no ahora
tap_at_exit 'rm -rf "$TMP"'
mkdir "$TMP/bin" "$TMP/fake"
cat >"$TMP/bin/orca" <<'FAKE'
#!/usr/bin/env bash
printf '%s\n' "$@" >>"$LOG"
[ -z "${FAKE_SLEEP:-}" ] || sleep "$FAKE_SLEEP"
case "$1 $2" in
  "orchestration inbox") [ "${FAKE_INBOX_RC:-0}" = 0 ] || { echo "orca: runtime is not reachable" >&2; exit "$FAKE_INBOX_RC"; }; cat "$FAKE/inbox.json" ;;
  "bot list") cat "$FAKE/list.json" ;;
  "bot chats")
    bot=self; prev=""
    for a in "$@"; do [ "$prev" = --bot ] && bot=$a; prev=$a; done
    cat "$FAKE/chats-${bot// /_}.json" ;;
  *) echo "orca falso: no conozco $*" >&2; exit 3 ;;
esac
FAKE
chmod +x "$TMP/bin/orca"
export PATH="$TMP/bin:$PATH" LOG="$TMP/orca.log" FAKE="$TMP/fake"
unset FAKE_INBOX_RC FAKE_SLEEP ORCA_CLI_COMMAND
YO=orca_session_id:bot-group-member-OLD
REV=orca_session_id:bot-group-member-REV
IMP=orca_session_id:bot-group-member-IMP
REV2=orca_session_id:bot-group-member-REV2

# El buzón: q1 (pregunta) y h1 (handoff) sin respuesta; q2 con respuesta por thread_id; q3 con respuesta por requestId;
# s1 es un status; o1 es una pregunta de otro; q4 tiene un mensaje mío en su hilo, que no es una respuesta. Las
# respuestas de q2, q3, q6, q9 y qa son del destinatario: van aparte, no como pendientes.
cat >"$FAKE/inbox.json" <<JSON
{"ok": true, "result": {"count": 39, "messages": [
 {"id": "msg_q1", "from_handle": "$YO", "to_handle": "$REV", "type": "question", "subject": "Review del PR 9", "body": "Mirá el PR 9.", "thread_id": null, "payload": null, "created_at": "2026-12-19T10:00:00Z"},
 {"id": "msg_h1", "from_handle": "$YO", "to_handle": "$IMP", "type": "handoff", "subject": "Implementá el 8", "body": "Te paso el 8.", "thread_id": null, "payload": null, "created_at": "2026-12-19T10:01:00Z"},
 {"id": "msg_q2", "from_handle": "$YO", "to_handle": "$REV", "type": "question", "subject": "Ya contestada", "body": "x", "thread_id": null, "payload": null, "created_at": "2026-12-19T10:02:00Z"},
 {"id": "msg_r2", "from_handle": "$REV", "to_handle": "$YO", "type": "status", "subject": "Re: Ya contestada", "body": "listo", "thread_id": "msg_q2", "payload": null, "created_at": "2026-12-19T10:03:00Z"},
 {"id": "msg_q3", "from_handle": "$YO", "to_handle": "$REV", "type": "question", "subject": "Contestada por requestId", "body": "x", "thread_id": null, "payload": null, "created_at": "2026-12-19T10:04:00Z"},
 {"id": "msg_r3", "from_handle": "$REV", "to_handle": "$YO", "type": "status", "subject": "Re", "body": "sí", "thread_id": null, "payload": "{\"requestId\":\"msg_q3\"}", "created_at": "2026-12-19T10:05:00Z"},
 {"id": "msg_s1", "from_handle": "$YO", "to_handle": "$REV", "type": "status", "subject": "Un aviso", "body": "x", "thread_id": null, "payload": null, "created_at": "2026-12-19T10:06:00Z"},
 {"id": "msg_o1", "from_handle": "$REV", "to_handle": "$IMP", "type": "question", "subject": "De otro", "body": "x", "thread_id": null, "payload": null, "created_at": "2026-12-19T10:07:00Z"},
 {"id": "msg_q4", "from_handle": "$YO", "to_handle": "$REV", "type": "question", "subject": "Con seguimiento mío", "body": "x", "thread_id": null, "payload": null, "created_at": "2026-12-19T10:08:00Z"},
 {"id": "msg_f4", "from_handle": "$YO", "to_handle": "$REV", "type": "status", "subject": "Re: Con seguimiento mío", "body": "¿y?", "thread_id": "msg_q4", "payload": null, "created_at": "2026-12-19T10:09:00Z"},
 {"id": "msg_q5", "from_handle": "$YO", "to_handle": "$REV", "type": "question", "subject": "Sin respuesta, con aviso de Orca", "body": "x", "thread_id": null, "payload": null, "created_at": "2026-12-19T10:10:00Z"},
 {"id": "msg_n5", "from_handle": "run:run_R", "to_handle": "$YO", "type": "status", "subject": "Re: Sin respuesta, con aviso de Orca", "body": "Reviewer barrilete ended its turn without answering your question, so do it yourself or tell your owner.", "thread_id": "msg_q5", "payload": null, "created_at": "2026-12-19T10:11:00Z"},
 {"id": "msg_q6", "from_handle": "$YO", "to_handle": "run:run_R", "type": "question", "subject": "Contestada desde un run", "body": "x", "thread_id": null, "payload": null, "created_at": "2026-12-19T10:12:00Z"},
 {"id": "msg_r6", "from_handle": "run:run_R", "to_handle": "$YO", "type": "status", "subject": "Re: Contestada desde un run", "body": "sí", "thread_id": "msg_q6", "payload": "{\"requestId\":\"msg_q6\",\"botAnswer\":{\"from\":\"Reviewer barrilete\"}}", "created_at": "2026-12-19T10:13:00Z"},
 {"id": "msg_q7", "from_handle": "$YO", "to_handle": "run:run_R", "type": "question", "subject": "A un bot por la sala", "body": "x", "thread_id": null, "payload": null, "created_at": "2026-12-19T10:14:00Z"},
 {"id": "msg_q8", "from_handle": "$YO", "to_handle": "dispatch:ctx_1", "type": "question", "subject": "A un worker", "body": "x", "thread_id": null, "payload": null, "created_at": "2026-12-19T10:15:00Z"},
 {"id": "msg_q9", "from_handle": "$YO", "to_handle": "run:run_S", "type": "question", "subject": "Contestada desde un run sin payload", "body": "x", "thread_id": null, "payload": null, "created_at": "2026-12-19T10:16:00Z"},
 {"id": "msg_r9", "from_handle": "run:run_S", "to_handle": "$YO", "type": "status", "subject": "Re: Contestada desde un run sin payload", "body": "hecho", "thread_id": "msg_q9", "payload": null, "created_at": "2026-12-19T10:17:00Z"},
 {"id": "msg_qa", "from_handle": "$YO", "to_handle": "$IMP", "type": "question", "subject": "Con acuse del destinatario", "body": "x", "thread_id": null, "payload": null, "created_at": "2026-12-19T10:18:00Z"},
 {"id": "msg_ra0", "from_handle": "$IMP", "to_handle": "$YO", "type": "status", "subject": "Re: Con acuse", "body": "Recibido, lo miro.", "thread_id": "msg_qa", "payload": null, "created_at": "2026-12-19T10:18:30Z"},
 {"id": "msg_ra", "from_handle": "$IMP", "to_handle": "$YO", "type": "status", "subject": "Re: Con acuse", "body": "Sigo esperando el sí de la persona.\nCuando llegue, lanzo el worker.", "thread_id": null, "payload": "{\"requestId\":\"msg_qa\",\"botAnswer\":{\"from\":\"Implementer barrilete\"}}", "created_at": "2026-12-19T10:19:00Z"},
 {"id": "msg_qb", "from_handle": "$YO", "to_handle": "$IMP", "type": "question", "subject": "Contestada por un tercero", "body": "x", "thread_id": null, "payload": null, "created_at": "2026-12-19T10:20:00Z"},
 {"id": "msg_rb", "from_handle": "$REV", "to_handle": "$YO", "type": "status", "subject": "Re: Contestada por un tercero", "body": "lo vi yo", "thread_id": "msg_qb", "payload": null, "created_at": "2026-12-19T10:21:00Z"},
 {"id": "msg_qd", "from_handle": "$YO", "to_handle": "$REV", "type": "question", "subject": "Acuse desde otro chat del mismo bot", "body": "x", "thread_id": null, "payload": null, "created_at": "2026-12-19T10:21:30Z"},
 {"id": "msg_rd", "from_handle": "$REV2", "to_handle": "$YO", "type": "status", "subject": "Re: Acuse desde otro chat", "body": "Rotó y sigue en eso.", "thread_id": "msg_qd", "payload": null, "created_at": "2026-12-19T10:21:40Z"},
 {"id": "msg_qe", "from_handle": "$YO", "to_handle": "run:run_U", "type": "question", "subject": "Por un run, contestada por un chat desconocido", "body": "x", "thread_id": null, "payload": null, "created_at": "2026-12-19T10:21:50Z"},
 {"id": "msg_re", "from_handle": "orca_session_id:bot-group-member-ZZZ", "to_handle": "$YO", "type": "status", "subject": "Re", "body": "otro", "thread_id": "msg_qe", "payload": null, "created_at": "2026-12-19T10:21:55Z"},
 {"id": "msg_qf", "from_handle": "$YO", "to_handle": "run:run_F", "type": "question", "subject": "Por un run, acuse desde el chat del bot", "body": "x", "thread_id": null, "payload": null, "created_at": "2026-12-19T10:24:00Z"},
 {"id": "msg_rf", "from_handle": "$IMP", "to_handle": "$YO", "type": "status", "subject": "Re", "body": "Sigo esperando el «sí» de la persona.", "thread_id": "msg_qf", "payload": "{\"requestId\":\"msg_qf\",\"botAnswer\":{\"from\":\"Implementer barrilete\"}}", "created_at": "2026-12-19T10:25:00Z"},
 {"id": "msg_nf", "from_handle": "run:run_F", "to_handle": "$YO", "type": "status", "subject": "Re", "body": "Implementer barrilete ended its turn without answering your question, so do it yourself or tell your owner.", "thread_id": "msg_qf", "payload": null, "created_at": "2026-12-19T10:25:30Z"},
 {"id": "msg_qg", "from_handle": "$YO", "to_handle": "run:run_G", "type": "question", "subject": "Por un run, acuse de un chat que bot chats no lista", "body": "x", "thread_id": null, "payload": null, "created_at": "2026-12-19T10:26:00Z"},
 {"id": "msg_rg", "from_handle": "orca_session_id:bot-group-member-NEW", "to_handle": "$YO", "type": "status", "subject": "Re", "body": "Te aviso cuando termine.", "thread_id": null, "payload": "{\"requestId\":\"msg_qg\",\"botAnswer\":{\"from\":\"Reviewer barrilete\"}}", "created_at": "2026-12-19T10:27:00Z"},
 {"id": "msg_qh", "from_handle": "$YO", "to_handle": "run:run_H", "type": "question", "subject": "Por un run, acuse sin payload desde el chat del bot", "body": "x", "thread_id": null, "payload": null, "created_at": "2026-12-19T10:28:00Z"},
 {"id": "msg_rh", "from_handle": "$REV", "to_handle": "$YO", "type": "status", "subject": "Re", "body": "Lo miro y te digo.", "thread_id": "msg_qh", "payload": null, "created_at": "2026-12-19T10:29:00Z"},
 {"id": "msg_qj", "from_handle": "$YO", "to_handle": "$IMP", "type": "question", "subject": "Acuse del destinatario y respuesta de otro", "body": "x", "thread_id": null, "payload": null, "created_at": "2026-12-19T10:30:00Z"},
 {"id": "msg_rj", "from_handle": "$IMP", "to_handle": "$YO", "type": "status", "subject": "Re", "body": "Recibido, espero a la persona.", "thread_id": "msg_qj", "payload": null, "created_at": "2026-12-19T10:31:00Z"},
 {"id": "msg_rj2", "from_handle": "$REV", "to_handle": "$YO", "type": "status", "subject": "Re", "body": "Yo no sé nada de eso.", "thread_id": "msg_qj", "payload": null, "created_at": "2026-12-19T10:32:00Z"},
 {"id": "msg_qc", "from_handle": "$YO", "to_handle": "run:run_T", "type": "question", "subject": "Parada sin contestar", "body": "x", "thread_id": null, "payload": null, "created_at": "2026-12-19T10:22:00Z"},
 {"id": "msg_nc", "from_handle": "run:run_T", "to_handle": "$YO", "type": "status", "subject": "Re: Parada sin contestar", "body": "Reviewer barrilete stopped without answering.", "thread_id": "msg_qc", "payload": null, "created_at": "2026-12-19T10:23:00Z"}
]}}
JSON
cat >"$FAKE/chats-self.json" <<'JSON'
{"ok": true, "result": {"bot": "Barnaby", "chats": [
 {"id": "home-1", "title": "Home", "home": true, "self": false, "closed": false},
 {"id": "bot-group-member-OLD", "title": "Barrilete Group", "home": false, "self": true, "closed": false}]}}
JSON
cat >"$FAKE/list.json" <<'JSON'
{"ok": true, "result": {"bots": [{"name": "Barnaby"}, {"name": "Reviewer barrilete"}, {"name": "Implementer barrilete"}]}}
JSON
cat >"$FAKE/chats-Barnaby.json" <"$FAKE/chats-self.json"
cat >"$FAKE/chats-Reviewer_barrilete.json" <<'JSON'
{"ok": true, "result": {"bot": "Reviewer barrilete", "chats": [{"id": "bot-group-member-REV", "title": "Barrilete Group", "home": false, "self": false, "closed": false}, {"id": "bot-group-member-REV2", "title": "Barrilete Group", "home": false, "self": false, "closed": false}]}}
JSON
cat >"$FAKE/chats-Implementer_barrilete.json" <<'JSON'
{"ok": true, "result": {"bot": "Implementer barrilete", "chats": [{"id": "bot-group-member-IMP", "title": "Barrilete Group", "home": false, "self": false, "closed": true}]}}
JSON

# Con --me: lista las preguntas y handoffs míos sin respuesta, y nada más.
: >"$LOG"; tap_run out 0 python3 "$PENDING" --me "$YO"
pend=${out%%with a reply from its recipient*}   # la parte de los pendientes, antes de las contestadas por su destinatario
grep -q msg_q1 <<<"$out"; tap_check $? "lista una pregunta sin respuesta"
grep -q msg_h1 <<<"$out"; tap_check $? "lista un handoff sin respuesta"
grep -q msg_q4 <<<"$out"; tap_check $? "un mensaje mío en el hilo no cuenta como respuesta"
[[ $pend != *msg_q2* ]]; tap_check $? "no lista una pregunta respondida por thread_id"
[[ $pend != *msg_q3* ]]; tap_check $? "no lista una pregunta respondida por requestId"
[[ $out != *msg_s1* ]]; tap_check $? "no lista un status"
[[ $out != *msg_o1* ]]; tap_check $? "no lista una pregunta de otro chat"
grep -qF 'Review del PR 9' <<<"$out"; tap_check $? "muestra el subject"
grep -qF -- '--to "bot:Reviewer barrilete" --chat bot-group-member-REV --type question' <<<"$out"; tap_check $? "dice cómo reenviarla al chat de sala del destinatario"
grep -q 'Implementer barrilete.*closed\|closed.*Implementer barrilete' <<<"$out"; tap_check $? "avisa si el chat del destinatario está cerrado"
grep -qx -- --full "$LOG"; tap_check $? "lee el buzón con --full (el cuerpo entero)"
grep -qx -- --json "$LOG"; tap_check $? "lee el buzón en JSON"

# Un aviso automático de Orca (de un run:, sin payload) en el hilo no es una respuesta: la pregunta sigue pendiente y se
# muestra el aviso. Una respuesta de un run: con payload (requestId) sí cuenta.
grep -q msg_q5 <<<"$out"; tap_check $? "un aviso de Orca sin payload no cuenta como respuesta"
grep -q 'ended its turn without answering' <<<"$out"; tap_check $? "muestra el aviso de Orca de la pregunta"
[[ $pend != *msg_q6* ]]; tap_check $? "una respuesta de un run con requestId cuenta"
# Una pregunta a un bot por la sala (to run:<id>, como guarda Orca un --to bot:<nombre>) se reenvía al bot, no se descarta.
grep -q msg_q7 <<<"$out"; tap_check $? "lista una pregunta mandada por un run"
grep -qF -- '--to "bot:<name>"' <<<"$out"; tap_check $? "una pregunta por un run se reenvía con --to bot:<nombre>"
[[ $out != *"run:run_R is not a chat of any bot"* ]]; tap_check $? "una pregunta por un run no se da por perdida"
grep -q 'dispatch:ctx_1 is a worker' <<<"$out"; tap_check $? "una pregunta a un worker se lo dice a la persona"

# Una pregunta con alguna respuesta de su destinatario (regla «any») puede tener un acuse («sigo esperando…») y no el
# resultado: va aparte, con la última respuesta del destinatario, para que el chat viejo decida. Si solo contestó otro,
# no va (salvo por un run:, donde cualquier bot que conteste cuenta como destinatario).
acked=${out#*with a reply from its recipient}
[[ $out == *"with a reply from its recipient"* ]]; tap_check $? "separa las que tienen alguna respuesta de su destinatario"
grep -q msg_qa <<<"$acked"; tap_check $? "lista aparte una pregunta con solo un acuse del destinatario"
[[ $pend != *msg_qa* ]]; tap_check $? "una pregunta con acuse no va entre las pendientes"
grep -qF 'Sigo esperando el sí de la persona.' <<<"$acked"; tap_check $? "muestra la última respuesta del destinatario"
[[ $acked != *"Recibido, lo miro."* ]]; tap_check $? "muestra solo la última respuesta, no la primera"
grep -q msg_q2 <<<"$acked"; tap_check $? "una respuesta por thread_id del destinatario también va aparte"
[[ $out != *msg_qb* ]]; tap_check $? "una pregunta contestada por otro no se lista"
[[ $out != *msg_qe* ]]; tap_check $? "dos handles sin bot conocido no son el mismo destinatario"
grep -q msg_qd <<<"$acked"; tap_check $? "una respuesta desde otro chat de sala del mismo bot también va aparte"
# Una pregunta por un run: (como guarda Orca un --to bot:<nombre>) con solo un acuse no se pierde: la respuesta del bot
# llega desde su chat de sala, con botAnswer.from, no desde el run:. Va aparte, con el bot que la contestó.
grep -q msg_qf <<<"$acked"; tap_check $? "una pregunta por un run con un acuse desde el chat del bot va aparte"
grep -q 'msg_qf .*to Implementer barrilete' <<<"$acked"; tap_check $? "una pregunta por un run con acuse dice qué bot la contestó"
grep -qF "Orca's notice: Implementer barrilete ended its turn without answering" <<<"$acked"; tap_check $? "una contestada por su destinatario muestra también el aviso de Orca de su hilo"
grep -q msg_qg <<<"$acked"; tap_check $? "una pregunta por un run con un acuse de un chat que no está en bot chats va aparte (botAnswer.from)"
grep -q msg_qh <<<"$acked"; tap_check $? "una pregunta por un run con un acuse sin payload desde el chat de un bot va aparte"
grep -q msg_q9 <<<"$acked"; tap_check $? "una pregunta por un run con una respuesta desde el mismo run va aparte"
# Regla «any»: alcanza con una respuesta del destinatario para listarla aparte, aunque otro también escriba en el hilo.
grep -q msg_qj <<<"$acked"; tap_check $? "any: una pregunta con acuse del destinatario y respuesta de otro va aparte"
grep -qF 'Recibido, espero a la persona.' <<<"$acked"; tap_check $? "any: muestra la última respuesta del destinatario, no la del otro"
grep -q 'and 1 more from others in its thread' <<<"$acked"; tap_check $? "any: avisa cuántas respuestas más hay de otros"
# La skill dice qué hacer con ellas en el chat viejo (paso 1.3) y en el nuevo. Solo en la plantilla, donde conviven
# X.md (en) y X.es.md (es): en un proyecto con --lang el init deja un solo idioma.
SK="$RAIZ/.claude/skills/rotate-room-chat"
if [ -f "$SK/SKILL.es.md" ]; then
  grep -qF "if the last reply is an acknowledgement" "$SK/SKILL.md"; tap_check $? "skill: el chat viejo lee la última respuesta de las contestadas por su destinatario (en)"
  grep -qF "si la última respuesta es un acuse" "$SK/SKILL.es.md"; tap_check $? "skill: el chat viejo lee la última respuesta de las contestadas por su destinatario (es)"
  grep -qF "An acknowledged one the rotation item says you are still waiting on" "$SK/SKILL.md"; tap_check $? "skill: el chat nuevo espera el resultado de una con acuse (en)"
  grep -qF "Una con acuse que el item de la rotación marca como esperada" "$SK/SKILL.es.md"; tap_check $? "skill: el chat nuevo espera el resultado de una con acuse (es)"
  grep -qF "any reply from its recipient" "$SK/SKILL.md"; tap_check $? "skill: anota la regla any (en)"
  grep -qF "alguna respuesta de su destinatario" "$SK/SKILL.es.md"; tap_check $? "skill: anota la regla any (es)"
  grep -qF "check that it is the bot you asked" "$SK/SKILL.md"; tap_check $? "skill: el chat nuevo comprueba el bot de una por un run (en)"
  grep -qF "comprobá que sea el bot al que le preguntaste" "$SK/SKILL.es.md"; tap_check $? "skill: el chat nuevo comprueba el bot de una por un run (es)"
else
  for c in "skill: el chat viejo lee la última respuesta de las contestadas por su destinatario (en)" \
           "skill: el chat viejo lee la última respuesta de las contestadas por su destinatario (es)" \
           "skill: el chat nuevo espera el resultado de una con acuse (en)" \
           "skill: el chat nuevo espera el resultado de una con acuse (es)" \
           "skill: anota la regla any (en)" "skill: anota la regla any (es)" \
           "skill: el chat nuevo comprueba el bot de una por un run (en)" \
           "skill: el chat nuevo comprueba el bot de una por un run (es)"; do
    tap_skip "$c" "no existe SKILL.es.md de rotate-room-chat en este proyecto (un solo idioma)"
  done
fi
# El aviso de Orca se reconoce también por el texto: un run sin payload que contesta otra cosa es una respuesta.
[[ $pend != *msg_q9* ]]; tap_check $? "una respuesta de un run sin payload y sin el aviso cuenta"
grep -q msg_qc <<<"$pend"; tap_check $? "el aviso «stopped without answering» no cuenta como respuesta"

# Sin --me: toma el chat propio (self) de orca bot chats.
: >"$LOG"; tap_run out 0 python3 "$PENDING"
grep -q msg_q1 <<<"$out"; tap_check $? "sin --me usa el chat self de orca bot chats"

# --json: lo mismo, para leerlo con otra herramienta.
tap_run out 0 python3 "$PENDING" --me "$YO" --json
grep -q '"id": "msg_q1"' <<<"$out"; tap_check $? "--json trae el id de cada pendiente"
json=$out
tap_run out 0 python3 -c 'import json,sys; d=json.load(sys.stdin); print(" ".join(a["id"]+"="+a["last_reply"]["id"]+"/"+str(a["other_replies"])+"/"+str(a["to_bot"]) for a in d.get("answered_by_recipient", [])))' <<<"$json"
grep -q 'msg_qa=msg_ra/0/' <<<"$out"; tap_check $? "--json trae la última respuesta de cada contestada por su destinatario"
grep -q 'msg_qj=msg_rj/1/' <<<"$out"; tap_check $? "--json trae cuántas respuestas hay de otros"
grep -q 'msg_qg=msg_rg/0/Reviewer barrilete' <<<"$out"; tap_check $? "--json trae el bot de una pregunta por un run con acuse"
tap_run out 0 python3 -c 'import json,sys; d=json.load(sys.stdin); print(" ".join(a["id"]+"="+str(len(a.get("notices", []))) for a in d["answered_by_recipient"]))' <<<"$json"
grep -q 'msg_qf=1' <<<"$out"; tap_check $? "--json trae los avisos de Orca de una contestada por su destinatario"

# Si el buzón llega al --limit puede haber más viejos: lo avisa.
tap_run out 0 python3 "$PENDING" --me "$YO" --limit 39
grep -q -- '--limit' <<<"$out"; tap_check $? "avisa cuando el buzón llega al límite"

# Si orca falla, termina con 69 y no dice que no hay pendientes.
export FAKE_INBOX_RC=3
tap_run out 69 python3 "$PENDING" --me "$YO"
[ "$TAP_RC" = 69 ]; tap_check $? "si orca falla termina con 69"
[[ $out != *"No pending"* ]]; tap_check $? "si orca falla no dice que no hay pendientes"
unset FAKE_INBOX_RC

# Si orca no contesta a tiempo, termina con 69 (no se queda colgado).
export FAKE_SLEEP=5
tap_run out 69 python3 "$PENDING" --me "$YO" --timeout 1
[ "$TAP_RC" = 69 ]; tap_check $? "si orca no contesta a tiempo termina con 69"
unset FAKE_SLEEP

# Sin --me y sin chat self (no corre desde un chat de bot): 64.
printf '%s\n' '{"ok": true, "result": {"bot": "x", "chats": []}}' >"$FAKE/chats-self.json"
tap_run out 64 python3 "$PENDING"
[ "$TAP_RC" = 64 ]; tap_check $? "sin --me ni chat self termina con 64"

tap_done
