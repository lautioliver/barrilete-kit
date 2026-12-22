# ADR-012 — Memoria y aprendizaje de agentes sobre Orca

## Estado

Propuesto. Se acepta cuando @lautioliver mergea el PR que lo agrega.

Origen: lautioliver/barrilete-kit#438, a partir de una tarea del coordinador (2026-12-21).

Decidido por @lautioliver en la sala Barrilete Group de Orca, en mensajes al Coordinador barrilete (2026-12-20, según el coordinador), pasado al agente en la tarea del coordinador del 2026-12-21 y anotado en la memoria de Barnaby. Sus palabras: «toda la estructura de barrilete, o sea, el workspace va a ser manejada por lo que tiene orca ... bk-shell como barrilete-workspace quedan deprecados, ya que no se van a utilizar» y «Arranquemos con el ADR, el vault de obsidian lo dejamos todo va a vivir en repositorios». Esos mensajes de la sala no se pueden enlazar (ningún item ni evento de Orca los tiene, y no están en GitHub), así que acá no se puede cumplir el enlace que pide D4: D1 y D2 quedan confirmados cuando @lautioliver acepte este ADR al mergearlo. Las decisiones:
- Orca maneja todo el trabajo de barrilete.
- bk-shell y barrilete-workspace quedan deprecados.
- El vault de Obsidian se deja: reglas, memoria y aprendizaje viven en repositorios.

Decidido por @lautioliver el 2026-12-21, en el item 53 de Barnaby, al contestar las seis preguntas que la primera versión de este ADR dejaba abiertas: Q1 (a) en el evento e1284; Q1 a Q5 anotadas en el evento e1286 como 1a, 2b, 3a, 4c y sí a 5; Q6 (c), las dos, en el evento e1288. Cada respuesta es la opción que recomendaba este ADR. Son D7 a D12 abajo; las opciones no elegidas están en **Alternativas descartadas**.

Propuesto por el agente, para que la persona lo acepte o lo cambie al mergear: D3 (el requisito que tiene que cumplir todo camino para llegar a un bot), D4 (qué cuenta como memoria compartida y su formato), D5 (qué conserva cualquier reemplazo de `bk learn`), los detalles que D7 a D12 suman a las respuestas de la persona (marcados ahí) y las enmiendas de D6, que se siguen de D1, D2 y D7 a D12. Renombrar o archivar repos queda afuera, y también el nombre del repo de memoria (D8).

## Contexto

Cómo llegan hoy las reglas, la memoria y el aprendizaje a los agentes (revisado el 2026-12-21):

- **Reglas globales.** `~/.claude/CLAUDE.md` importa `~/.claude/barrilete-lessons.md`, un enlace a `agents/INDEX.md` del vault, que `bk learn` genera desde las lecciones aceptadas del vault. Cada perfil de Claude de Orca tiene su propia casa, cuyo `CLAUDE.md` importa `~/.claude/CLAUDE.md`, así que las lecciones llegan a todos los bots y workers, pero solo en esta máquina. Según la tarea que originó este ADR, al vault no entra nada desde el 2026-12-04; `INDEX.md` se escribió por última vez el 2026-12-06, ya no se actualiza y todavía pide `bk handoff`. ADR-006 D9 ya decía que el `CLAUDE.md` global iba a dejar de importar lecciones; nunca pasó.
- **Reglas en un proyecto.** `.barrilete/rules.lock` fija `lautioliver/barrilete-rules` en un SHA, y `scripts/agents/sync-rules` genera desde ahí las reglas `applies_to: *` en `AGENTS.md`, las de cada rol en `.claude/agents/<rol>.md`, `.barrilete/checks.json` y la copia de `classes.yml` (ADR-006 D7, D9). Una sesión o un worker en un checkout del proyecto las lee; el CI las verifica con `sync-rules --check`.
- **La casa de un bot de Orca** (`~/.orca/bots/<nombre>/`). Orca escribe su `AGENTS.md`, `CLAUDE.md` y `bot.json` y reemplaza cualquier edición. El kit solo escribe las secciones de `SOUL.md`, las skills y el hook de sus instaladores (ADR-009 D7, D9; ADR-011 D4, D6). Ninguna regla de `barrilete-rules` llega a la casa de un bot si no es por el `CLAUDE.md` global de arriba.
- **Memoria.** Cada bot tiene su propio `MEMORY.md` (una línea por hecho; lo maneja Orca, `orca bot memory forget`), y cada perfil de Claude Code tiene su propia memoria automática por proyecto. La misma decisión de la persona termina escrita en varias, o en una sola: el 2026-12-21 las decisiones de este ADR estaban en el `MEMORY.md` de Barnaby y en el de ningún otro bot. Nada se revisa, se versiona ni se comparte entre máquinas.
- **Aprendizaje.** El store del ADR-007 está en el kit: `verify.py` escribe `check_run`, `guardrails.py` escribe el desvío `guardrail-block` y `task_events.py` escribe `task_end` solo con `BK_TASK_DIR`. El resto vivía en `bk learn` (barrilete-workspace): los otros tipos de desvío (leídos de los transcripts de Claude Code), los hallazgos de las reviews, el patrón que propone una regla (3 en 14 días), las propuestas y el reporte por celda (`bk learn effect`).
- **Los workers de Orca no llevan `BK_TASK_DIR` ni una variable de modelo.** `learning.py` toma `task_id`, `role` y `pr` del `task.json` de `BK_TASK_DIR`, y `model` de `BK_MODEL` o `BARRILETE_MODEL`, que exporta `bk`. Con Orca no hay ninguna (revisado en un worker de Orca el 2026-12-21), así que el trabajo lanzado desde Orca no deja `task_end` ni `rules_ref` (ADR-007 D6), ni `task_id`, y todo evento que sí deja (`check_run`, `guardrail-block`) dice `"model": "unknown"`. ADR-007 D5 mide por celda, regla × modelo × harness, así que esos eventos no cuentan para ninguna celda. `harness` sigue andando en Claude Code (`CLAUDECODE=1`); otro harness escribe `unknown` sin `BK_HARNESS`.
- **Lo que ofrece Orca** (revisado con `orca automations trigger-options` y `orca automations create --help`): automatizaciones que corren como un bot, con horario (`--trigger weekly`) o ante un evento de GitHub (`--on github.pr_merged`, `github.review`, `github.ci_failed`…).
- **Los issues que siguen valiendo** se trajeron al kit: #431 (propuestas por proyecto, de barrilete-workspace#12), #432 (reporte por celda, de #13), #433 (A/B sobre el historial de git, de #14), #434 (desvíos mapeados por celda, de #20), #435 (aprobación humana y hooks por harness, de #37), #436 (`startup_failure` del CI, de #142) y #437 (`bk learn` con clases y propuestas, de bk-shell#19). En el kit se suman a #260 y #261 (fases 2 y 4 del ADR-006) y a la épica #321 (ADR-007).

## Decisión

1. **D1. Orca maneja todo el trabajo de barrilete; bk-shell y barrilete-workspace quedan deprecados.** Lo decidió la persona. Acá significa: nada de reglas, memoria o aprendizaje se construye más sobre `bk`. `bk learn`, `bk lessons`, `bk learn effect` y `bk handoff` no tienen sucesor dentro de `bk`, y los issues que siguen valiendo están en el kit (Contexto). Las otras dependencias del kit con `bk` (ADR-004, ADR-005, `bk roles` en ADR-009 D11, la regla `handoff-con-bk-handoff`) no las toca este ADR: Consecuencias las lista.

2. **D2. El vault se deja.** Lo decidió la persona. Nada lo lee ni lo escribe, ni como fuente ni como vista: ADR-007 D1 lo dejaba como vista personal y como fuente heredada, y las dos se van (D6). Lo que ya tiene no se migra: las lecciones aceptadas están en `barrilete-rules` desde la fase 1 del ADR-006, y ADR-007 D1 no migraba eventos. Lo que depende de él en la máquina de la persona, `~/.claude/barrilete-lessons.md` y su import en `~/.claude/CLAUDE.md`, lo saca la persona cuando las reglas lleguen a los bots por el camino que elige D7, para que ningún bot quede sin reglas en el medio. El kit no escribe en la casa de la persona.

3. **D3. Contexto global: una fuente, fijada por proyecto, y cada consumidor recibe una copia generada.**
   - La única fuente de reglas es `barrilete-rules` en el SHA del `.barrilete/rules.lock` del proyecto, más el `.barrilete/rules/` del proyecto (ADR-006 D2, D7, sin cambios). Ningún archivo fuera de un repo es fuente de reglas.
   - Lo que ya funciona no cambia: una sesión o un worker en un checkout del proyecto lee el bloque de `AGENTS.md` y `.claude/agents/<rol>.md`.
   - Lo que falta es la casa de un bot de Orca (Contexto). El camino que elige D7 tiene que cumplir esto: el bot recibe la misma versión que fija el proyecto (el mismo SHA de `rules.lock`), desde el checkout del proyecto y no desde archivos personales de una máquina, y actualizarla es volver a correr algo idempotente después del PR que mueve el lock, nunca editar una casa a mano.
   - Una regla con un rol que el bot no tiene en `applies_to` (hoy `barrilete-rules` conoce `implementer`, `reviewer` y `*`) solo le llega por `*`. Darles al coordinador y al encargado sus propios valores de `applies_to` es un PR a `barrilete-rules`, no este ADR.
   - Una sesión fuera de todo proyecto con el kit pierde las reglas globales. ADR-006 ya aceptó ese riesgo (Consecuencias); con D2 pasa.

4. **D4. La memoria compartida de un proyecto: hechos en un repo; el estado de cada bot, en su `MEMORY.md`.** Dónde viven es D8 y cómo se escriben es D9.
   - **Compartido**, de todos los bots de un proyecto: (a) decisiones de la persona; (b) convenciones del proyecto que todavía no están en `AGENTS.md`, una skill o un ADR; (c) lecciones que todavía no son reglas.
   - **No compartido**, queda en el `MEMORY.md` de cada bot: su propio estado (ítems, los PRs que reportaron sus workers y las puntas que anotó, enmienda #400 del ADR-009) y lo que solo le importa a ese asiento.
   - **Nunca:** secretos, texto de transcripts, datos de clientes.
   - **Formato:** un hecho por archivo, con un frontmatter de `id` (slug), `type` (`decision` · `convention` · `lesson`), `date` y `source`, y el hecho en una o dos líneas abajo. En una `decision`, `source` es un enlace a las palabras de la persona (un comentario en un issue o un PR, un mensaje de la sala); sin eso el hecho no se escribe: un bot nunca anota una decisión atribuida a la persona que no puede mostrar.
   - **Una fuente por hecho.** Cuando un hecho pasa a ser regla, línea de `AGENTS.md`, skill o ADR, sale de la memoria.
   - **Lectura:** por el mismo camino que las reglas (D7): el bot recibe el índice de los hechos de su proyecto y lee el hecho entero en un checkout del repo de memoria (D8).
   - El kit no escribe el `MEMORY.md` de ningún bot: lo maneja Orca.

5. **D5. La captura de desvíos y las propuestas de reglas pasan al kit, sin `bk learn`.** Quién captura es D10.
   - Lo que no cambia: el store y el evento (ADR-007 D2, D3), las propuestas van primero al proyecto con un PR que la persona mergea (ADR-007 D4), la medición por celda con 20 rondas (ADR-007 D5) y los emisores que ya están en el kit (`verify.py`, `guardrails.py`, `task_events.py`).
   - Lo que hay que reemplazar: los eventos `finding` de las reviews, los tipos de desvío que venían de los transcripts, el patrón que propone una regla, la propuesta misma y el reporte por celda (#432, #434). Más lo que Orca deja sin fuente: `task_end`, `rules_ref`, `task_id` y `model` de un worker de Orca (Contexto, D11).
   - Lo que lo reemplace escribe solo con `scripts/agents/learning.py` (solo metadatos, ADR-007 D3), propone solo con un PR, y su código vive en el kit (`scripts/agents/`), porque barrilete-workspace está deprecado. Una automatización de Orca puede correr un comando del kit, pero no tiene nada de la lógica: su prompt solo dice qué comando correr y dónde, así la lógica se versiona y se revisa con el kit.

6. **D6. Enmiendas al ADR-006 y al ADR-007.** En cada uno, una sección `## Enmienda (propuesta) 2026-12-21 (#438)`; el texto aceptado no se reescribe. Rigen cuando la persona acepte este ADR.
   - **ADR-006:** D1 (el vault y `bk learn`), D4 (quién usa la etiqueta), D9 (cuándo se va el import del `CLAUDE.md` global), las fases 2 y 3 de D11, la tercera pregunta abierta y el issue de `bk` de Consecuencias.
   - **ADR-007:** D1 (se eliminan la vista del vault y su lectura heredada), D3 (dónde vive la lista de tipos de desvío), D4 (quién propone), D5 (quién hace el reporte, y de dónde sale `model` con Orca), D6 (`rules_ref` y `task_id` también desde un worker de Orca, D11) y los issues de Consecuencias.

7. **D7. Las reglas y el índice de la memoria llegan a la casa de un bot por su instalador.** Lo decidió la persona (Q1 (a), evento e1284). Los instaladores (`install-encargado.sh`, `install-coordinador.sh` y el del ADR-011 D6) copian el bloque generado del rol desde el checkout principal del proyecto, en el SHA de `rules.lock`, a la sección de `SOUL.md` del bot, junto con el índice de los hechos de memoria del proyecto (D4), y se vuelven a correr después de cada PR que mueve el lock o mergea hechos. Si la copia termina duplicando lógica de `sync-rules`, los instaladores llaman a una salida de `sync-rules` (agregado del agente, desde la recomendación). Como la memoria vive en su propio repo (D8), el instalador también necesita un checkout de ese repo fijado a un SHA, como `rules.lock` fija `barrilete-rules` (agregado del agente; Consecuencias).

8. **D8. La memoria compartida vive en un repo privado nuevo, una carpeta por proyecto.** Lo decidió la persona (Q2 (b), evento e1286). La unidad es el proyecto, no el repo (ADR-011 D1), y `barrilete-rules` es público. Su nombre no se decide acá.

9. **D9. Un hecho se escribe con un PR que mergea la persona, uno por tanda.** Lo decidió la persona (Q3 (a), evento e1286), como las reglas: un hecho llega al contexto de todos los bots, así que uno equivocado o inyectado se propagaría.

10. **D10. El reviewer emite los hallazgos; una automatización semanal propone reglas.** Lo decidió la persona (Q4 (c), evento e1286). El bot reviewer de cada sala, al publicar una review, emite un `finding` por hallazgo etiquetado con `learning.py emit finding` (tiene la clase a mano, ADR-006 D4). Una automatización semanal de Orca (`--trigger weekly`) corre el comando del reporte de D12 y, cuando una clase se repite, abre el PR de la propuesta en el `.barrilete/rules/` del proyecto (ADR-007 D4). Por D5, la automatización solo corre un comando del kit. Necesita un bot con el conector de GitHub conectado (`orca bot connectors --offer github`), porque abrir el PR pasa por él.

11. **D11. Con Orca, `worker-done.sh` emite `task_end`, `rules_ref` y `task_id`, y `model` sale de `worker-start --model`.** Lo decidió la persona (Q5, sí a la recomendación, evento e1286).
    - `worker-done.sh`, que ya es el último comando del worker (enmienda #392 del kit/ADR-009), emite `task_end` con el resultado del worker, y con él `rules_ref` (del rol del worker) y `task_id` (el id de la tarea de Orca). Hoy `learning.py emit` rechaza los dos campos (sale con 64; solo vienen del `task.json` de `BK_TASK_DIR`), así que `learning.py` cambia, y se enmienda el ADR-007 D6, que dejaba `rules_ref` para los agentes `bk` (D6 arriba).
    - `model`: el encargado arranca siempre los workers con `orca orchestration worker-start --model <id>`, y el mismo id llega a `learning.py` en una variable que lee. Hoy Orca no exporta ninguna, así que es un cambio en `learning.py` y en el arranque del worker. Sin eso, nada de Orca cuenta para una celda del ADR-007 D5.
    - Los desvíos de transcripts (`user-correction`, `interrupt`…) se dejan hasta que una regla los necesite; ningún adaptador lee los chats de Orca.

12. **D12. El reporte por celda (#432, #434) y el A/B (#433) son un comando del kit junto a `learning.py` (D5), que corren la persona cuando quiere y la automatización semanal de D10.** Lo decidió la persona (Q6 (c), evento e1288): la persona puede mirar una celda cuando quiera, y las propuestas necesitan que el reporte corra con horario.

## Alternativas descartadas

- **Dejar el vault como vista personal** (ADR-007 D1). La persona lo dejó (D2).
- **Seguir corriendo `bk learn` hasta que algo lo reemplace.** barrilete-workspace está deprecado, y el vault ya no recibe nada (Contexto).
- **Un archivo de reglas generado en el `~/.claude/` de la persona desde el lock.** Es el modelo de hoy sin el vault: sigue dependiendo de una máquina y de los perfiles de un usuario.
- **Q1 (c): la sección de `SOUL.md` solo apunta al `AGENTS.md` y al `.claude/agents/<rol>.md` del checkout principal, y el bot los lee al arrancar.** Nada controla que lo haga. En el piloto del ADR-011 los bots de rol se salteaban el procedimiento al que su `SOUL.md` solo apuntaba (hallazgos 2 a 4), aunque ningún hallazgo midió la lectura de archivos al arrancar.
- **Q2 (a): la memoria en `barrilete-rules`.** Es público, así que las decisiones de un proyecto de un cliente serían públicas. **Q2 (c): `.barrilete/memory/` en el repo de cada proyecto.** Un proyecto con varios repos (ADR-011 D1) tendría que elegir uno.
- **Q3 (b): una rama de datos escrita sin PR, que poda la persona.** Deja en todos los bots texto que la persona no vio. **Q3 (c): directo a la rama troncal.** Rompe «nada entra a la troncal sin PR».
- **Q4 (a) sola, o (b): una automatización en `github.pr_merged` que lee las reviews del PR mergeado.** Ninguna propone reglas: solo algo que mira muchas reviews puede ver un patrón, y el reviewer ya tiene la clase a mano.
- **Q5 (b): ni `task_end`, ni `rules_ref`, ni `task_id`, ni `model` desde Orca.** Entonces no se mide nada lanzado desde Orca. **Un adaptador que lee los chats de Orca para los desvíos de transcripts.** No hasta que una regla los necesite.
- **Q6 (a) o (b) solas.** Solo a pedido deja las propuestas semanales sin reporte; solo la automatización deja a la persona sin forma de mirar una celda cuando quiere.
- **El `MEMORY.md` de cada bot como memoria compartida**, copiando un hecho por correo a los demás. Cada copia puede divergir, nadie la revisa y no sale de la máquina.
- **La memoria compartida en el store de aprendizaje.** El evento no tiene campos de texto a propósito (ADR-007 D3), y un hecho de memoria es texto.

## Consecuencias

- **Se gana:** una fuente para cada cosa (reglas en `barrilete-rules`, hechos en un repo, aprendizaje en el store del proyecto), ninguna atada a una máquina; un bot recibe las reglas que fija el proyecto; las decisiones de la persona se escriben una vez, con un enlace a sus palabras.
- **Cuesta:** las casas de los bots se actualizan después de cada PR del lock y de cada tanda de hechos mergeada (D7); la memoria compartida suma un repo privado y PRs para revisar (D8, D9); lo que hacía `bk learn` hay que rehacerlo en el kit (D10 a D12), y `learning.py` acepta `rules_ref` y `task_id` desde `worker-done.sh` (D11).
- **El instalador necesita un checkout fijado del repo de memoria.** D7 copia el índice de la memoria a `SOUL.md`, y D8 pone los hechos en un repo propio, no en el checkout del proyecto. Para que el bot reciba una versión que alguien revisó, y la misma cada vez que corre el instalador (D3), el proyecto fija el repo de memoria a un SHA como `.barrilete/rules.lock` fija `barrilete-rules` (un archivo de lock propio, que se mueve con un PR), y el instalador lee ese checkout en ese SHA. Qué archivo y cómo se obtiene el checkout es un issue de lo que sigue.
- **Riesgo:** hasta que D7 esté hecho, los bots siguen recibiendo el `INDEX.md` congelado, que todavía pide `bk handoff`. D2 deja el import hasta entonces a propósito: una lista congelada es mejor que ninguna.
- **Riesgo:** un hecho inyectado en la memoria compartida llega a todos los bots del proyecto. D9 pone un PR que mergea la persona delante de cada tanda.
- **Lo que sigue** (issues nuevos; este PR no escribe código, scripts ni skills):
  - D7: los instaladores (o una salida de `sync-rules` que llamen) copian el bloque del rol y el índice de la memoria a `SOUL.md`; correrlos en la casa de cada bot; después la persona saca `~/.claude/barrilete-lessons.md` y su import.
  - D7 y D8: el lock del repo de memoria en cada proyecto (como `rules.lock`) y el instalador leyendo el checkout de la memoria en ese SHA.
  - D8 y D9: el repo privado de memoria, el chequeo de su formato (D4), y pasar ahí los hechos compartidos del `MEMORY.md` de cada bot, en PRs por tanda.
  - D10 a D12: #431, #432, #433, #434 y #437, reescritos sin `bk`; el reviewer emitiendo `finding`; la automatización semanal en un bot con el conector de GitHub; `worker-done.sh` emitiendo `task_end`, `rules_ref` y `task_id`, el cambio en `learning.py` que los acepta y lee el modelo, y el encargado lanzando los workers con `--model`.
  - En `barrilete-rules`: la regla `handoff-con-bk-handoff` (depende de `bk`), el encabezado de `classes.yml` que nombra `bk learn`, y valores de `applies_to` para el coordinador y el encargado (D3).
  - Las otras dependencias del kit con `bk` (ADR-004, ADR-005, `bk done` y `BK_TASK_DIR` en las skills, `bk roles` en ADR-009 D11): fuera de este ADR, necesitan su propio issue.
- **Frases corregidas en este PR:** `AGENTS.md` y `AGENTS.es.md` (quién lee `check_run`), la skill `review-pr` (quién lee la etiqueta), la página del evento de aprendizaje, en y es (quién mide y quién escribe `finding`), y los índices. Las que quedan como están, y por qué, están listadas en el PR.

## Enmienda (propuesta) 2026-12-21 (#444)

Por lautioliver/barrilete-kit#444, **propuesta**: entra en vigor cuando @lautioliver la acepta mergeando su PR.

- **D10.** "El bot reviewer de cada sala, al publicar una review" pasa a ser: quien publica la review emite sus hallazgos en ese momento, sea el encargado con el «sí» de la persona, el bot reviewer de una sala o una sesión de `review-pr`. Lo decidió la persona el 2026-12-21 (respondiendo la pregunta abierta de #444). Motivo: bajo el ADR-009 el worker reviewer nunca publica, así que el bot reviewer no es el único que lo hace; la misma review tiene que contar igual la publique quien la publique. El comando es `learning.py emit-findings <pr> <archivo de la review>`, corrido una vez justo después de que `gh pr review` sale bien; una review que no se publica no escribe nada.

## Enmienda (propuesta) 2026-12-21 (#440)

Por lautioliver/barrilete-kit#440, **propuesta**: entra en vigor cuando @lautioliver la acepta mergeando su PR.

- **D11.** "En una variable que lee" pasa a ser: en la primera línea del archivo `barrilete-model`, en el git dir del worktree del worker (`git rev-parse --absolute-git-dir`), que el worker escribe como primer paso con el modelo que el encargado pasó a `worker-start --model`; `learning.py` lee `BK_MODEL`, después `BARRILETE_MODEL` y después ese archivo, y `worker-done.sh --model` lo pisa para el `task_end`. Motivo: Orca no exporta ninguna variable, y una variable que fija el worker no llega a sus hooks (`guardrails.py`) ni a sus shells siguientes, mientras que el git dir es el mismo para todos y nunca se commitea.

## Enmienda (propuesta) 2026-12-21 (#432)

Por lautioliver/barrilete-kit#432, **propuesta**: rige cuando @lautioliver la acepta al mergear su PR. Lo decidió la persona el 2026-12-21 (respondiendo los puntos abiertos de #432):

- **D10.** `learning.py emit-findings` escribe además un evento `review` (solo el `pr`) por review publicada, tenga o no hallazgos etiquetados. Motivo: una review sin hallazgos no deja ningún `finding`, y el reporte necesita contarla como ronda.
- **D11.** El `task_end` que `worker-done.sh` escribe para un resultado `pr <n>` lleva también el `pr`. Motivo: así el reporte une los hallazgos y las reviews de un PR con el modelo, el harness y el rol del implementer.
- **D12.** El reporte es `learning.py report [--html <archivo>] [--by role]`. Una celda es regla × modelo × harness del implementer del PR (`--by role` suma el rol); una ronda es una review publicada; la fecha `accepted` de la regla se lee de su frontmatter, en `barrilete-rules` en el SHA de `rules.lock` (se clona, como hace `sync-rules`) o en `.barrilete/rules/`. Con menos de 20 rondas por celda dice "small sample" y no da veredicto; con 20 o más, "no effect" si los hallazgos por ronda bajan menos de 10%. Los detalles están en la sección Reporte de la página del evento de aprendizaje (docs/agents).
