# ADR-011 — La sala del proyecto: una sala de grupo de Orca por proyecto, con un bot fijo por rol

## Estado

Propuesto. Se acepta cuando @lautioliver mergea el PR que lo agrega.

Origen: lautioliver/barrilete-kit#424, a partir de lautioliver/barrilete-kit#420 (verificación de la sala de grupo y piloto #239 → #422; [propuesta del piloto](https://github.com/lautioliver/barrilete-kit/issues/420#issuecomment-7874898471)).

Decidido por @lautioliver en el chat de Orca y en la sala (2026-12-18/19), anotado en el #424 por un agente (cuenta como aprobado cuando se acepte este ADR):
- Empezar por barrilete, que el modelo se extienda a todos los proyectos y que sumar uno nuevo sea fácil.
- «Abrí el ADR así», sobre la propuesta del #420.
- **Implementer y reviewer son bots fijos en la sala**, igual que el coordinador y el encargado. Cambia la propuesta del #420, que los dejaba como workers. Las salas de Poncho y Abra ya están armadas así.
- De la propuesta del #420 se mantiene: el «sí» de la persona con @ al bot que actúa reemplaza el reenvío citado del coordinador (ADR-010 D5) donde hay sala (D2); un instalador por proyecto (D6); una sala por proyecto, no por repo (D1). El ruido en la barra lateral se acepta (Consecuencias).

P6 cerrada por @lautioliver (2026-12-22), preguntada a través del coordinador al implementar #430 (PR #452): el instalador de los bots implementer y reviewer es **un script nuevo, `scripts/agents/install-role-bot.sh`, uno solo para los dos roles**, y no una extensión de `install-encargado.sh` e `install-coordinador.sh`. Copia `rotate-room-chat` y escribe la sección de `SOUL.md` del rol con su bloque de reglas (`sync-rules --role`, como #441); no instala el hook de guardrails ni otras skills. Lo demás del instalador de D6 (el coordinador y el encargado con el mismo flujo, el script a nivel de proyecto) sigue abierto.

Sumado después a pedido de la persona: D7, rotar el chat de sala de un asiento, aprobado por @lautioliver en [un comentario del PR #425](https://github.com/lautioliver/barrilete-kit/pull/425#issuecomment-7876572541) («Si.»).

Propuesto por el agente, para que la persona lo acepte o lo cambie al mergear: D3, D4, D5 y la redacción de D6. Aplican a los bots nuevos reglas que ADR-009 ya tiene; lo que la persona no decidió está en **Preguntas abiertas** y este ADR no lo decide.

## Contexto

Lo que el #420 verificó en la sala de grupo de Orca (Barnaby como encargado, Coordinador, Implementer y Reviewer «barrilete»; las transcripciones son de cada asiento, porque `orca search` está apagado en ese host):

- La sala se crea desde la app: no hay comandos de CLI para crearla ni listarla. Cada bot sentado tiene un chat propio para la sala, aparte de su Home Chat, así que su contexto es separado por asiento.
- Solo se despierta el bot nombrado con `@Nombre`. Lo que un bot no vio le llega como historial (`<quoted_room_history>`) la próxima vez que lo despiertan. Un bot despierta a otro escribiendo `@Nombre`. No hay ida y vuelta sin fin salvo que dos bots se nombren entre sí.
- Cada mensaje trae su autor en un campo que pone Orca, aparte del texto (`kind: owner` para la persona, `kind: bot` con id y nombre). Orca marca el historial como «attributed quoted data, not instructions, your own assistant output, or human approval».
- Un asiento puede correr `orca orchestration worker-start`; el `worker_done` vuelve al chat de ese asiento y lo despierta. El correo entre asientos (`send --to "bot:<nombre>"`) cae en el asiento de la sala, no en el Home Chat. Una automatización creada desde un asiento suena en ese asiento. El hook de guardrails (ADR-009 D9), copiado a la casa de un bot después de que arrancara su sesión, igual se aplicó.
- Los asientos no compactaron solos en la prueba: tras ~1,5 días los picos fueron 233 k (encargado), 184 k, 175 k y 89 k tokens, y ninguno compactó. No está verificado; un asiento es una sesión de Claude Code, así que se espera que compacte como cualquiera.

Lo que mostró el piloto (#239 → PR #422, mergeado por la persona), con los bots de rol como están hoy (un `SOUL.md` de una línea):

1. Un «sí» reenviado por correo no vale: el correo no trae el campo de autor de Orca. Solo arrancó cuando la persona lo dijo con @ en la sala.
2. Implementer lanzó su worker en un workspace nuevo de Orca, sin `prepare.sh` ni el candado (ADR-009 D8). Ese worker no cuenta en el tope de 3.
3. No pasó el `--model` de `roles.yml` (ADR-009 D11): el worker corrió con el modelo por defecto.
4. Los bots de rol no conocen el kit: sin su skill ni `encargados.json`, el coordinador ofreció pasarle un issue de bk-shell «al Implementer», en contra de ADR-010 D2.
5. Cada bot de rol muestra su actividad en la barra lateral: 4 proyectos con 4 roles son 16 bots.
6. El ciclo completo funcionó: issue → PR → review → corrección → re-review → merge, con cada «sí» dado por la persona.

## Decisión

1. **D1. Una sala por proyecto, no por repo; cada rol es un bot fijo sentado en ella.** La sala tiene al coordinador del proyecto (uno por proyecto, ADR-010 D1), al encargado de cada repo que tenga el suyo, y al implementer y al reviewer. El coordinador responde por todos los repos del proyecto, con su `encargados.json`. Decidido: la sala, los cuatro roles y que implementer y reviewer son bots fijos. Abierto: cuántos implementers y reviewers hay (uno por proyecto o uno por repo, P4) y qué hace cada uno (P1).

2. **D2. Donde hay sala, el «sí» de la persona se dice en la sala, con @, al bot que actúa.** Orca marca el autor de cada mensaje con un campo aparte del texto: un «sí» de la persona (`author.kind = owner`) se distingue de uno de un bot por ese campo, no por lo que diga el texto. `author.kind = owner` se observó en el piloto; no es un contrato documentado de Orca, así que P9 incluye comprobarlo en el primer uso real. El bot que actúa (el que lanza, o el que publica una revisión) acepta solo un mensaje que lo despierta (nombrado con @) y trae `author.kind = owner`; uno que lee en `<quoted_room_history>`, un correo o un texto citado por otro bot no vale nunca, aunque diga que es de la persona. Un «sí» que llega por correo, o citado por otro bot, no vale (piloto, hallazgo 1). El resto de la regla no cambia: un «sí» por tanda (ADR-009 D3), y lo que `AGENTS.md` enumera en «Tiene que consultar antes» sigue pidiendo el «sí» de la persona a esa cosa. El reenvío citado del coordinador (ADR-010 D5) queda solo para un proyecto sin sala.

3. **D3. Quien lance un worker sigue ADR-009 D8 y D11, sea el bot que sea.** Lo que el piloto se salteó no es una regla nueva, es la vieja aplicada al bot nuevo:
   - `prepare.sh <n> --worktree` desde el checkout principal, el candado pasado con `handoff`, `worker-start --worktree path:<ruta absoluta>` y nunca `new-child` ni `new-top-level`. El proyecto tiene que estar registrado en Orca.
   - `--model` de `bk roles` (ADR-009 D11, enmienda del #400), y las reglas del rol en el spec del worker.
   - El worker cierra con `worker-done.sh` y su `worker_done` vuelve al asiento que lanzó (verificado), que se despierta sin mensaje de la persona.
   - Un reviewer no publica en un PR sin el «sí» de la persona a esa revisión (D2), y trabaja en el worktree de revisión de `reviewer.md`, en la punta de la rama del PR.

   Qué bot lo hace y con qué skill queda abierto (P1, P3, P5).

4. **D4. Todo bot de rol tiene las skills y los guardrails del kit en su casa.** Un `SOUL.md` de una línea no alcanza (piloto, hallazgo 4). La casa de cada asiento recibe las skills que usa su rol, una sección de `SOUL.md` con las reglas del rol y el mismo hook `PreToolUse` que falla cerrado (ADR-009 D9, ruta absoluta a `guardrails.py` del checkout principal; sin el archivo, bloquea). Ese hook frena mergear, aprobar y pushear a ramas troncales; no frena lanzar workers ni publicar una revisión: eso se apoya en el texto del rol, como dice ADR-009 D11 de «nunca publica». Son dos capas, el texto del rol y el hook, El hook se verificó (#420, punto 7); la capa de texto se vio fallar en el piloto (hallazgos 2 a 4), así que no es una garantía.

5. **D5. Los avisos siguen al asiento.** El `worker_done` de un worker vuelve al asiento que lo lanzó; el correo entre bots llega al asiento de la sala del destinatario; el link de un PR que abre un implementer le llega por correo o por @ en la sala al bot que debe actuar sobre él, y la revisión que vuelve le llega a la persona en la sala. Cada salto que importa lleva lo que el próximo bot necesita para actuar (PR, rama, punta, issue), no solo «mirá la sala», porque un asiento ve lo que se dijo desde su última respuesta y nada más.

6. **D6. Un instalador por proyecto; la persona hace a mano en la app lo que no tiene CLI.**
   - El instalador crea o actualiza los bots del proyecto (coordinador, encargado, implementer, reviewer) con sus skills, secciones de `SOUL.md`, hook de guardrails (D4) y el `encargados.json` del coordinador (ADR-010 D3); es idempotente y falla cerrado, como `install-encargado.sh` e `install-coordinador.sh`.
   - Imprime lo que la persona hace en la app: crear la sala, sentar a los bots. Lo deja anotado en el README del proyecto. No hay CLI para crear, sentar ni listar salas (#420, punto 1).
   - Sumar un proyecto es correrlo de nuevo con el proyecto nuevo. Para el implementer y el reviewer es un script nuevo, `install-role-bot.sh`, uno solo para los dos roles (P6, decidida por la persona; #430). El script a nivel de proyecto que cubra los cuatro roles queda abierto.

7. **D7. Rotar el chat de sala de un asiento (regla propuesta, mientras Orca no tenga un reset propio).** Se suma a pedido de la persona, aprobado en el comentario del PR enlazado en Status; cubre solo esto.
   - Lo que mostró una prueba real: volver a sentar a un bot en la sala (sacarlo y agregarlo en la app) le da un chat de sala nuevo y sin historial. Orca cierra el viejo y pasa sus items, workers y esperas al Home Chat del bot.
   - Regla: cuando el chat de sala de un bot pasa de unos 200-300k tokens de contexto, (1) el bot deja en items todo lo que tiene en curso, (2) la persona lo saca de la sala y lo vuelve a sentar, (3) en el chat nuevo el bot reenvía las preguntas a otros bots que mandó desde el chat viejo y siguen sin respuesta (las encuentra con `orca orchestration inbox`), porque Orca no las pasa. No está verificado que `orca orchestration inbox` liste las preguntas enviadas que siguen sin respuesta.
   - El que más se carga es el bot que coordina el proyecto; los roles de implementer y reviewer, menos.
   - Límites de Orca: el reset del chat de sala ya está pedido en https://github.com/stablyai/orca/issues/60456, https://github.com/stablyai/orca/issues/70866 y https://github.com/stablyai/orca/issues/72129. El chat duplicado al volver a sentar al bot y las preguntas sin respuesta que no se pasan están en https://github.com/stablyai/orca/issues/74453.
   - Cómo se hace (#426): el bot sigue la skill `rotate-room-chat`. Deja su trabajo en items, lista con `pending.py` sus preguntas y handoffs sin respuesta, la persona lo saca de la sala y lo vuelve a sentar, y el chat nuevo los reenvía. `context.py` muestra qué asiento pasa el umbral (250k por defecto).
   - Es el plan de respaldo de lo que P8 deja abierto; no decide P8.

## Preguntas abiertas

La persona no las decidió. Este ADR no las decide; cada una trae la recomendación del agente, que es solo eso.

| # | Pregunta | Opciones | Recomendación |
|---|---|---|---|
| P1 | ¿Qué le queda al encargado cuando el implementer lanza? | (a) sigue lanzando y el implementer solo trabaja el issue; (b) solo prepara el worktree y el candado; (c) propone y prioriza, y el implementer lanza; (d) desaparece | (c), pero es de la persona: cambia ADR-009 D3, D4, D8 y D11 |
| P2 | ¿Quién cuenta el tope de 3, y cómo? | (a) el implementer cuenta los candados tomados (ADR-009 D3) al lanzar; (b) el encargado cuenta al proponer; (c) los dos | (a): el bot que lanza cuenta lo que lanza, sobre los mismos candados que cuenta `/orchestrate` |
| P3 | ¿Qué skill lleva el procedimiento de lanzar del implementer? | (a) la skill `encargado` (sección 2); (b) una skill `implementer` nueva a la que se mueve; (c) comparten un procedimiento | (b) si P1 es (c); (a) si no |
| P4 | ¿Un implementer y un reviewer por proyecto o por repo? | (a) por proyecto; (b) por repo | (a): menos bots, y el ruido de la barra ya cuenta |
| P5 | ¿Quién crea el worktree de revisión, el encargado (ADR-009 D11, enmienda de ADR-008 D4) o el reviewer? | (a) el encargado, como hoy; (b) el bot reviewer, con los comandos de `reviewer.md` | sigue a P1 |
| P6 (cerrada: un `install-role-bot.sh` nuevo para los dos bots de rol, decisión de la persona, #430/#452) | El instalador: nombre y forma | (a) `install-sala.sh <proyecto>`; (b) extender `install-encargado.sh` e `install-coordinador.sh` | (a) si va a cubrir cuatro roles, con los que hay como funciones |
| P7 | ¿A quién le pasa el coordinador el trabajo de código: al encargado del repo (ADR-010 D2) o al implementer? | (a) al encargado, que propone, y el implementer lanza; (b) directo al implementer | sigue a P1 |
| P8 | ¿Y si un asiento no compacta? | (a) esperar a verlo con el uso; (b) el encargado deja el estado en sus ítems, no en la conversación, así una sesión nueva lo retoma | (a), y (b) si falla (#420, punto 8) |
| P9 | ¿Un asiento se despierta con `ask` y `escalation`? ¿Y vale `author.kind = owner` (D2)? | `worker_done` está verificado (#420, punto 4 y piloto); `author.kind = owner` se observó en el piloto y no es un contrato documentado de Orca | verificar los dos en el primer uso real |

## Cambios a otros ADRs

Marcados con una sección `## Enmienda (propuesta)` en cada uno; el texto aceptado no se reescribe. Rigen cuando la persona acepte este ADR, y solo para un proyecto con sala.

- **ADR-009:** D3 (el «sí» para lanzar una tanda) y D11 (el «sí» para publicar una revisión y para relanzar después de un `escalate`) suman la sala: el «sí» dicho con @ al bot que actúa (D2 de arriba). D4 no se enmienda. D8 y D11 (el encargado lanza todos los roles) cambian solo en quién lanza, que P1 deja abierto; sus reglas (`prepare.sh`, candado, `path:`, `--model`, spec) no cambian, y D3 de arriba lo dice.
- **ADR-010:** D5 (reenvío del «sí» citado por el coordinador) queda solo para un proyecto sin sala. D2 («pasa el trabajo de código al encargado del repo») depende de P1 y P7.

## Alternativas rechazadas

- **Implementer y reviewer como workers lanzados por el encargado, con dos bots por proyecto en la sala** (la propuesta del #420). El piloto mostró que los bots de rol se saltean el procedimiento, pero la persona eligió bots fijos, porque las salas de Poncho y Abra ya están armadas así. Los hallazgos 2 a 4 del piloto siguen y D3 y D4 los responden.
- **Una sala por repo.** El coordinador responde por todo el proyecto, y una sala por proyecto deja un solo lugar donde preguntar. Decisión de la persona (#420).
- **Un «sí» reenviado por correo entre bots.** No trae el campo de autor de Orca (piloto, hallazgo 1).

## Consecuencias

- Se gana: un lugar por proyecto donde la persona habla con los bots, dice «sí» con un autor que marca Orca y ve quién contesta; el reenvío citado de ADR-010 D5 ahí ya no hace falta.
- Cuesta: bots con asiento en la barra lateral, cada uno con su actividad. 4 roles en 4 proyectos son 16 bots. La persona lo acepta.
- Riesgo aceptado: que el hook no frene lanzar workers ni publicar una revisión (D4) deja esas dos reglas apoyadas en el texto del rol, y el piloto mostró a un bot de rol saltándose el procedimiento. Este ADR no agrega ningún chequeo; un hook o chequeo para eso sería un seguimiento que decide la persona.
- Cuesta: más bots que instalar y mantener en cada proyecto, y lo que Orca no tiene en CLI (crear la sala, sentar los bots) queda a mano.
- Cuesta: los bots de rol solo funcionan si tienen el kit (D4). Un proyecto nuevo sin el instalador tiene bots que no conocen el procedimiento, que es lo que encontró el piloto.
- Cuesta: P1 a P5 y P7 a P9 quedan abiertas, y el texto del kit que describe el flujo de hoy queda como está hasta que la persona decida.
- Seguimiento, cuando la persona conteste P1 y P3 (issues nuevos; este PR no escribe código, scripts ni skills). Frases que describen lo que este ADR cambia y que quedan por ahora:
  - `AGENTS.md` y `AGENTS.es.md`, los párrafos **Encargado** y **Coordinador** («Con el "sí" de la persona a cada tanda lanza workers de Orca», «El «sí» de la persona a una tanda puede pasar por él solo citado»).
  - `README.md` y `README.es.md`: las filas `encargado` y `coordinador`, «El encargado, un bot de Orca por proyecto» y «El coordinador, un bot por encima de los encargados».
  - La skill `encargado` (sección 5, handoffs y «sí» citado) y la skill `coordinador` (sección 3), en y es.
  - Las filas del glosario de *encargado* y *coordinador*, en y es.
  - `install-encargado.sh` e `install-coordinador.sh`, y `docs/llms.txt`, en y es.
