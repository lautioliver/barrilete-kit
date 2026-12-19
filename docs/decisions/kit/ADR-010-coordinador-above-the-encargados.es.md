# ADR-010 — El coordinador: un bot de Orca por proyecto por encima de los encargados de sus repos

## Estado

Propuesto. Se acepta cuando @lautioliver mergea el PR que lo agrega.

Origen: lautioliver/barrilete-kit#417, pedido por @lautioliver el 2026-12-17.

Decidido por @lautioliver en el chat (2026-12-17), en las respuestas a las preguntas abiertas del issue:
- Un coordinador por proyecto (D1).
- El coordinador sabe qué encargado corresponde a cada repo por un archivo en su casa, no por `orca bot list` (D3).
- El tope de 3 implementando a la vez se cuenta por encargado, como hoy; el coordinador no lanza workers (D2, D4).

- El «sí» de la persona puede pasar por el coordinador **solo para lanzar una tanda**: pasa sus palabras y nunca escribe un «sí» propio, y publicar una revisión, relanzar después de un `escalate`, mergear, aprobar y todo lo de "Tiene que consultar antes" siguen pidiendo el «sí» de la persona en el chat propio del encargado (D5). Esto enmienda ADR-009 D3 y D4 (la pregunta se le hizo a la persona a través del orquestador de #417, y esta es su respuesta; la segunda ronda de #418 acotó el alcance a lanzar y ató la cita al coordinador, también decidido por la persona).

Propuesto por el agente, para que la persona lo acepte o lo cambie al mergear: el formato de `encargados.json` y el instalador (D3, D6).

## Contexto

- El encargado (ADR-009) maneja un solo proyecto: un checkout principal y sus worktrees. Una organización con varios repos (Poncho: `poncho-company-web`, `poncho-company-api` y más adelante otros) termina con un bot por repo. La persona no quiere hablar con cada uno: quiere un solo bot al que consultar sobre todo.
- Orca permite que un bot le mande a otro `orca orchestration send --to bot:<nombre> --type handoff`: el bot que lo recibe se hace cargo y contesta con `orca orchestration reply`, una o más veces, y cada respuesta despierta a quien lo mandó (Orca 1.4.x, `orca orchestration send --help`).
- Sin verificar todavía: que un handoff de un bot llegue bien al chat de un encargado y que este lo conteste. Lo verifica el piloto (ver Consecuencias).

## Decisión

1. **D1. Un coordinador por proyecto.** La skill es `coordinador`; el bot se llama «Coordinador <proyecto>». Cubre los repos de un solo proyecto u organización (Poncho tiene el suyo; si abra y barrilete lo necesitan, cada uno tiene el suyo). No hay un coordinador común a varios proyectos: cada uno tiene su propia org y sus propias decisiones. Un proyecto con un solo repo no necesita coordinador: le alcanza con su encargado.

2. **D2. Consulta y pasa el trabajo; no lanza nada.**
   - Consultar: responde sobre cualquiera de sus repos (issues, PRs, estado, código) leyendo sus checkouts principales (solo lectura; no los cambia de rama ni les hace pull) y `gh --repo`. Para una investigación más larga puede usar subagentes de solo lectura.
   - Pasar el trabajo: el trabajo de código va al encargado del repo con `orca orchestration send --to bot:<encargado> --type handoff`. El encargado propone, lanza y revisa con su skill de siempre (ADR-009).
   - Nunca corre `worker-start`, crea o cambia worktrees, corre `prepare.sh` ni edita un checkout. Nunca mergea, aprueba ni publica en un PR. El hook de guardrails (ADR-009 D9) también va en su casa, igual que el del encargado. Ese hook frena merges, aprobaciones y pushes a ramas troncales, no el lanzamiento de workers: que el coordinador no lance nada se apoya en el texto de la skill, como dice ADR-009 D11 de "nunca publica".

3. **D3. Qué encargado es cuál sale de un archivo en su casa.**
   - `encargados.json` en la casa del bot: `{"project": "…", "repos": [{"repo": "dueño/nombre", "checkout": "/ruta/abs", "encargado": "<nombre del bot>"}]}`. El coordinador lo lee en cada despertar y no deduce un encargado de `orca bot list`. Un repo que no está no está cubierto.
   - `install-coordinador.sh` lo escribe (y la skill, el hook de guardrails y una sección de `SOUL.md`, como `install-encargado.sh` con el encargado). Agregar un repo es crear su encargado y correr el instalador otra vez con `--repo <dueño/nombre> --checkout <ruta> --encargado <nombre del bot>`; un repo que ya está en la lista se reemplaza, no se repite.

4. **D4. El tope de 3 es por encargado.** Cada encargado conserva sus 3 implementando a la vez (ADR-009 D3), contados sobre los worktrees de su repo. El coordinador no lanza workers y no le suma nada a ningún tope, y nada se cuenta entre repos.

5. **D5. Las decisiones siguen siendo de la persona; el coordinador lleva sus palabras, nunca un «sí» propio.**
   - El coordinador trae a su chat los resultados y las preguntas de cada encargado, diciendo de qué repo vienen.
   - Un handoff solo le pide al encargado que proponga; no es un «sí».
   - La persona puede darle su «sí» a una tanda al coordinador, y vale **solo para lanzar** esa tanda. El coordinador se lo pasa entonces al encargado en un `orca orchestration reply`, en el hilo de la propuesta, que **cita las palabras de la propia persona** y dice a qué responden. Nunca escribe un «sí» propio, y nunca resume ni reformula el de la persona.
   - El encargado lo acepta como el «sí» de la persona solo si: `coordinador.txt` en su casa nombra al bot (lo escribe `install-encargado.sh --coordinador <nombre del bot>`; sin el archivo no acepta ningún «sí» reenviado), el mensaje es un `reply` en el hilo de un handoff que recibió, el campo `from` que pone Orca (no el texto) es ese bot, y la cita dice que sí a lo que propuso. En cualquier otro caso no lanza nada y le pregunta a la persona en su propio chat. Esto enmienda ADR-009 D3 y D4 (ver la enmienda ahí).
   - Mergear y aprobar siguen siendo imposibles para los bots (ADR-009 D9, el hook de guardrails). Publicar una revisión en un PR, relanzar después de un `escalate` y lo que `AGENTS.md` enumera en "Tiene que consultar antes" piden el «sí» de la persona en el chat propio del encargado: el reenvío cubre lanzar una tanda y nada más, y el coordinador nunca contesta nada de eso por ella.

6. **D6. Guardrails e instalación.** El instalador escribe en la casa el mismo hook `PreToolUse` que falla cerrado (ruta absoluta a `guardrails.py` del checkout del kit desde el que corre, que tiene que ser un checkout principal), nunca toca `AGENTS.md`, `CLAUDE.md` ni `bot.json`, y es idempotente. Un proyecto `--small` no tiene coordinador.

## Cambios a otros ADRs

**ADR-009** recibe una `## Enmienda` (2026-12-17) para D3 y D4: el «sí» de la persona para lanzar una tanda puede llegar al encargado a través del coordinador, citado palabra por palabra y solo del bot de su `coordinador.txt`, y el "solo actúa sobre sus workers y sobre la persona" del encargado suma ese reenvío y los handoffs del coordinador. Lo demás no cambia: el encargado lanza y revisa como antes, el tope de 3 y el «sí» por lote son los de D3, y mergear, aprobar, publicar y el resto de "Tiene que consultar antes" siguen pidiendo lo que piden ADR-009 y `AGENTS.md`.

## Alternativas rechazadas

- **Un coordinador común a varios proyectos.** Cada proyecto tiene su org y sus decisiones: decisión de la persona.
- **Deducir el encargado de `orca bot list`.** Un nombre no es un repo; un archivo es explícito y lo mantiene el instalador.
- **Un coordinador que lance workers en todos los repos.** Se saltearía el tope, el `MEMORY.md` y las reglas de cada encargado, y habría que compartir el tope de 3 entre repos. Decisión de la persona: lanzan los encargados.
- **Un solo tope de 3 compartido entre los repos.** Decisión de la persona: es por encargado.
- **Que el coordinador decida o resuma el «sí».** Dejaría que un bot apruebe por la persona. Solo pasa sus palabras (D5).
- **Hacer que la persona vaya al chat de cada encargado a aprobar cada tanda.** Le quita el sentido a un solo chat. Decisión de la persona: el «sí» puede pasar por el coordinador, citado (D5).

## Consecuencias

- Se gana: un solo chat para preguntar por todos los repos de un proyecto, con el trabajo de cada repo todavía a cargo de su encargado y las reglas del kit.
- Cuesta: el encargado no puede verificar las palabras de la cita: la pasa un bot, así que un coordinador que lea mal o invente las palabras de la persona pasaría un «sí» que la persona no dio. Por eso solo vale para lanzar (lo que podría causar queda acotado a una tanda que la persona vio) y solo del bot registrado en `coordinador.txt`. Es un aflojamiento deliberado del "«sí» de una persona en el chat" de `AGENTS.md`, decidido por la persona a través del orquestador de #417; rige cuando la persona acepta este ADR al mergear el PR, que lleva `business-logic`. Si prefiere, D5 vuelve a que la persona apruebe en el chat del encargado.
- Cuesta: un chat de Opus más por proyecto, un archivo y un paso de instalación en su casa.
- Abierto para el piloto: que el encargado conteste un handoff con `reply` (su skill no menciona handoffs de otros bots) y que eso despierte al coordinador. Si el encargado necesita una línea en su skill para eso, es un issue nuevo.
- Primer uso: «Coordinador Poncho» por encima de «Encargado poncho-company-web» y «Encargado poncho-company-api»; después se porta a PonchoCapital/poncho-agent-kit.

## Enmienda (propuesta) 2026-12-19 (#424)

Por lautioliver/barrilete-kit#424, en [ADR-011](ADR-011-project-room-with-one-bot-per-role.es.md), **propuesta**: rige cuando @lautioliver acepte el ADR-011 al mergear su PR, y solo para un proyecto con sala de grupo.

- **D5.** El reenvío citado del «sí» de la persona queda solo para un proyecto sin sala. Con sala, la persona dice «sí» en la sala, con @, al bot que actúa (ADR-011 D2).
- **D2.** «El trabajo de código va al encargado del repo» depende de qué le queda al encargado cuando el implementer es un bot de la sala (ADR-011, P1 y P7, abiertas).

El texto aceptado de arriba no se reescribe.
