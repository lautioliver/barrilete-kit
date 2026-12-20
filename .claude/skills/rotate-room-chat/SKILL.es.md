---
name: rotate-room-chat
description: Rota el chat de sala de un bot de rol (coordinador, encargado, implementer, reviewer) de una sala de proyecto (#424) cuando se le carga el contexto, sin perder trabajo - deja en items lo que tiene en curso, lista las preguntas y handoffs que mandó y siguen sin respuesta, le pide a la persona que lo saque de la sala y lo vuelva a sentar, y en el primer turno del chat nuevo los reenvía. Usalo en el chat de sala de un bot, con "rotá tu chat", o cuando tu contexto pasa de unos 250k tokens.
---

# Rotar el chat de sala

Orca no tiene un reset para el chat de un bot en una sala (stablyai/orca#60456, #70866, #72129). La única forma de empezar uno nuevo es que la persona saque al bot de la sala y lo vuelva a sentar desde la app: Orca cierra el chat de sala viejo, pasa sus items, workers y esperas al Home Chat del bot, y el bot recibe un chat de sala nuevo, sin historial. Hecho a mano, eso dejó una pregunta a otro bot sin respuesta (stablyai/orca#74453). Esta skill es el procedimiento para que no vuelva a pasar. No podés rotar solo: el paso en la app lo hace la persona.

**Cuándo.** Cuando la persona te lo pide, o cuando tu chat de sala pasa de unos 250k tokens de contexto (el umbral lo decide la persona). `python3 skills/rotate-room-chat/context.py` muestra, por bot, su chat de sala y cuánto contexto lleva, y marca los que pasan el umbral (`--threshold`, 250k por defecto); lo corre la persona o el coordinador. Lee una base interna de Orca sin docs (`agent-session-domain.db`) en solo lectura: si termina con 65, Orca cambió esa base y hay que actualizar el medidor, no adivina. El que antes se carga es el bot que coordina el proyecto.

**Nunca** rotes en medio de una acción: terminá o pará lo que estás corriendo (un comando, una review que estás escribiendo), y no dejes un «sí» de la persona usado a medias. Las reglas de tu rol (`AGENTS.md`, tu `SOUL.md`, la skill de tu rol) no cambian en el chat nuevo.

`pending.py` está en la carpeta de esta skill: en la casa de un bot es `skills/rotate-room-chat/pending.py`. Lee `orca orchestration inbox` e imprime, por cada mensaje que este chat mandó como `question` o `handoff` y sigue sin respuesta, su id, su destinatario (bot y chat de sala, y si ese chat está cerrado), su asunto y su cuerpo, y el comando para reenviarlo. Aparte lista las que solo tienen respuestas de su destinatario en el hilo, con la última respuesta: Orca no distingue una respuesta de un acuse. `--help` explica el resto.

## 1. Antes de rotar (chat viejo)

1. **Tu id.** Corré `"${ORCA_CLI_COMMAND:-orca}" bot chats`: la fila marcada como este chat es tu chat de sala. Tu handle es `orca_session_id:<ese id>`. Anotalo; el chat nuevo lo necesita.
2. **Lo que tenés en curso va a items, no a la conversación.** `"${ORCA_CLI_COMMAND:-orca}" bot item list` muestra tus items abiertos. Cada trabajo en curso (un worker corriendo, un PR esperando review, una pregunta esperando a la persona, una tanda con su «sí») tiene que estar en un item con dónde está y qué sigue: `bot item comment <n> --text-file -` en el que lo cubre, o `bot item add --title … --status in-progress --link <PR o issue>` si no hay ninguno (buscalo antes con `bot item list --link <eso>`). Tu `MEMORY.md` es para reglas y lecciones que duran, no para el estado del trabajo.
3. **Lo que esperás de otros bots.** Corré `python3 skills/rotate-room-chat/pending.py`. Si termina con algo distinto de 0, pará y avisale a la persona: sin esa lista la rotación puede perder una pregunta. Si dice que el buzón llenó el `--limit`, corrolo de nuevo con uno más alto. Orca guarda una pregunta mandada con `--to bot:<nombre>` como mandada a `run:<id>` y no anota a qué bot: para cada una de esas, anotá a qué bot le preguntaste (lo sabés, lo muestra la sala, o lo nombra el aviso de Orca que aparece debajo). Una pregunta con un aviso de Orca («… ended its turn without answering», «… stopped without answering») sigue pendiente: ese bot no la contestó. Después leé las que lista como contestadas solo por su destinatario: si la última respuesta es un acuse («sigo esperando…», «te aviso cuando esté») y no el resultado que pediste, todavía lo esperás: anotala como pendiente, con esa respuesta, para que el chat nuevo espere el resultado o vuelva a preguntar.
4. **El item de la rotación.** `bot item add --title "Rotar chat de sala" --status in-progress --description-file -` con: tu handle viejo, la lista que imprimió `pending.py` (ids, destinatarios, con el bot de cada una por `run:`, asuntos), las del paso 3 con acuse cuyo resultado todavía esperás y los números de los items del paso 2. Es lo primero que lee el chat nuevo.
5. **Pedíselo a la persona, en la sala**, en pocas líneas: tu chat de sala está cargado (cuánto, si lo sabés), qué dejaste en items (sus números), cuántas preguntas o handoffs quedan pendientes, y que te saque de la sala y te vuelva a sentar. Después terminá tu turno y no hagas nada más en este chat.

## 2. Primer turno del chat nuevo

1. **Comprobá que rotaste.** `"${ORCA_CLI_COMMAND:-orca}" bot chats`: tu chat de sala ahora tiene otro id. Si es el mismo que el handle viejo del item de la rotación, la rotación no pasó: avisale a la persona y pará.
2. **Leé el item de la rotación** (`bot item list`, después `bot item show <n>`): el handle viejo y los items con el trabajo en curso. Orca pasó los items del chat viejo al Home Chat; siguen siendo tuyos.
3. **Qué sigue pendiente.** `python3 skills/rotate-room-chat/pending.py --me <handle viejo>`. Puede haber llegado una respuesta entre la rotación y ahora: reenviá solo lo que todavía lista. Una con acuse que el item de la rotación marca como esperada no se reenvía mientras su destinatario la está haciendo: esperá el resultado, y volvé a preguntar solo si después de un rato su última respuesta en la lista sigue siendo el acuse. Si termina con algo distinto de 0, pará y avisale a la persona.
4. **Reenviá cada uno desde este chat**, con el comando que imprime. El cuerpo es el original (`pending.py --me <handle viejo> --json` lo da entero) más una última línea: «Reenviado desde mi chat de sala nuevo; reemplaza a <id del mensaje viejo>, de un chat que se cerró.» Si el chat del destinatario está cerrado (también rotó), elegí su chat de sala abierto en `bot chats --bot "<nombre>"`. Una mandada a un `run:` se reenvía con `--to "bot:<nombre>"`, el bot anotado en el item de la rotación. Una mandada a un worker (`dispatch:`) no se reenvía: anotala en el item de la rotación para la persona, que decide.
5. **Cerrá el item de la rotación**: un comentario con lo que reenviaste (id viejo → id nuevo) y lo que no reenviaste y por qué, y `bot item set <n> --status done`.
6. **Avisale a la persona en la sala**, en una línea: rotaste, cuántos reenviaste y qué le quedó a ella.

## Retro

No tiene retro propia: si algo falló (una pregunta perdida, un chat que no se cerró), avisale a la persona y anotalo en el item de la rotación.
