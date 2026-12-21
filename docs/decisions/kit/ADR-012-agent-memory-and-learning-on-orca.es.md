# ADR-012 — Memoria y aprendizaje de agentes sobre Orca

## Estado

Propuesto. Se acepta cuando @lautioliver mergea el PR que lo agrega.

Origen: lautioliver/barrilete-kit#438, a partir de una tarea del coordinador (2026-12-21).

Decidido por @lautioliver (2026-12-21), pasado al agente en la tarea del coordinador y anotado el mismo día en la memoria de Barnaby; cuenta como aprobado cuando se acepte este ADR:
- Orca maneja todo el trabajo de barrilete.
- bk-shell y barrilete-workspace quedan deprecados.
- El vault de Obsidian se deja: reglas, memoria y aprendizaje viven en repositorios.

Propuesto por el agente, para que la persona lo acepte o lo cambie al mergear: D3 (el requisito que tiene que cumplir cualquier opción), D4 (qué cuenta como memoria compartida y su formato), D5 (qué conserva cualquier reemplazo de `bk learn`) y las enmiendas de D6, que se siguen de D1 y D2. Lo que la persona no decidió está en **Preguntas abiertas**, y este ADR no lo decide. Renombrar o archivar repos queda afuera.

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

2. **D2. El vault se deja.** Lo decidió la persona. Nada lo lee ni lo escribe, ni como fuente ni como vista: ADR-007 D1 lo dejaba como vista personal y como fuente heredada, y las dos se van (D6). Lo que ya tiene no se migra: las lecciones aceptadas están en `barrilete-rules` desde la fase 1 del ADR-006, y ADR-007 D1 no migraba eventos. Lo que depende de él en la máquina de la persona, `~/.claude/barrilete-lessons.md` y su import en `~/.claude/CLAUDE.md`, lo saca la persona cuando las reglas lleguen a los bots por el camino que elija Q1, para que ningún bot quede sin reglas en el medio. El kit no escribe en la casa de la persona.

3. **D3. Contexto global: una fuente, fijada por proyecto, y cada consumidor recibe una copia generada.**
   - La única fuente de reglas es `barrilete-rules` en el SHA del `.barrilete/rules.lock` del proyecto, más el `.barrilete/rules/` del proyecto (ADR-006 D2, D7, sin cambios). Ningún archivo fuera de un repo es fuente de reglas.
   - Lo que ya funciona no cambia: una sesión o un worker en un checkout del proyecto lee el bloque de `AGENTS.md` y `.claude/agents/<rol>.md`.
   - Lo que falta es la casa de un bot de Orca (Contexto). El camino que elija Q1 tiene que cumplir esto: el bot recibe la misma versión que fija el proyecto (el mismo SHA de `rules.lock`), desde el checkout del proyecto y no desde archivos personales de una máquina, y actualizarla es volver a correr algo idempotente después del PR que mueve el lock, nunca editar una casa a mano.
   - Una regla con un rol que el bot no tiene en `applies_to` (hoy `barrilete-rules` conoce `implementer`, `reviewer` y `*`) solo le llega por `*`. Darles al coordinador y al encargado sus propios valores de `applies_to` es un PR a `barrilete-rules`, no este ADR.
   - Una sesión fuera de todo proyecto con el kit pierde las reglas globales. ADR-006 ya aceptó ese riesgo (Consecuencias); con D2 pasa.

4. **D4. La memoria compartida de un proyecto: hechos en un repo; el estado de cada bot, en su `MEMORY.md`.** Dónde viven es Q2 y cómo se escriben es Q3.
   - **Compartido**, de todos los bots de un proyecto: (a) decisiones de la persona; (b) convenciones del proyecto que todavía no están en `AGENTS.md`, una skill o un ADR; (c) lecciones que todavía no son reglas.
   - **No compartido**, queda en el `MEMORY.md` de cada bot: su propio estado (ítems, los PRs que reportaron sus workers y las puntas que anotó, enmienda #400 del ADR-009) y lo que solo le importa a ese asiento.
   - **Nunca:** secretos, texto de transcripts, datos de clientes.
   - **Formato:** un hecho por archivo, con un frontmatter de `id` (slug), `type` (`decision` · `convention` · `lesson`), `date` y `source`, y el hecho en una o dos líneas abajo. En una `decision`, `source` es un enlace a las palabras de la persona (un comentario en un issue o un PR, un mensaje de la sala); sin eso el hecho no se escribe: un bot nunca anota una decisión atribuida a la persona que no puede mostrar.
   - **Una fuente por hecho.** Cuando un hecho pasa a ser regla, línea de `AGENTS.md`, skill o ADR, sale de la memoria.
   - **Lectura:** por el mismo camino que las reglas (Q1): el bot recibe el índice de los hechos de su proyecto y lee el hecho entero en el checkout del repo.
   - El kit no escribe el `MEMORY.md` de ningún bot: lo maneja Orca.

5. **D5. La captura de desvíos y las propuestas de reglas pasan al kit, sin `bk learn`.** Quién captura es Q4.
   - Lo que no cambia: el store y el evento (ADR-007 D2, D3), las propuestas van primero al proyecto con un PR que la persona mergea (ADR-007 D4), la medición por celda con 20 rondas (ADR-007 D5) y los emisores que ya están en el kit (`verify.py`, `guardrails.py`, `task_events.py`).
   - Lo que hay que reemplazar: los eventos `finding` de las reviews, los tipos de desvío que venían de los transcripts, el patrón que propone una regla, la propuesta misma y el reporte por celda (#432, #434). Más lo que Orca deja sin fuente: `task_end`, `rules_ref`, `task_id` y `model` de un worker de Orca (Contexto, Q5).
   - Lo que lo reemplace escribe solo con `scripts/agents/learning.py` (solo metadatos, ADR-007 D3), propone solo con un PR, y su código vive en el kit (`scripts/agents/`), porque barrilete-workspace está deprecado. Una automatización de Orca puede correr un comando del kit, pero no tiene nada de la lógica: su prompt solo dice qué comando correr y dónde, así la lógica se versiona y se revisa con el kit.

6. **D6. Enmiendas al ADR-006 y al ADR-007.** En cada uno, una sección `## Enmienda (propuesta) 2026-12-21 (#438)`; el texto aceptado no se reescribe. Rigen cuando la persona acepte este ADR.
   - **ADR-006:** D1 (el vault y `bk learn`), D4 (quién usa la etiqueta), D9 (cuándo se va el import del `CLAUDE.md` global), las fases 2 y 3 de D11, la tercera pregunta abierta y el issue de `bk` de Consecuencias.
   - **ADR-007:** D1 (se eliminan la vista del vault y su lectura heredada), D3 (dónde vive la lista de tipos de desvío), D4 (quién propone), D5 (quién hace el reporte) y los issues de Consecuencias. D6 no cambia: su enmienda solo deja dicho que el trabajo de Orca no deja `rules_ref` y remite a Q5.

## Preguntas abiertas

La persona no las decidió. Este ADR no las decide; cada una tiene la recomendación del agente, que es solo eso.

| # | Pregunta | Opciones | Recomendación |
|---|---|---|---|
| Q1 | ¿Cómo llegan las reglas (y el índice de la memoria, D4) a la casa de un bot de Orca? | (a) los instaladores (`install-encargado.sh`, `install-coordinador.sh` y el del ADR-011 D6) copian el bloque generado del rol desde el checkout principal del proyecto a la sección de `SOUL.md` del bot, y se vuelven a correr después de cada PR que mueve el lock; (b) `sync-rules` suma una salida para las casas de los bots que llaman los instaladores; (c) la sección de `SOUL.md` solo apunta al `AGENTS.md` y al `.claude/agents/<rol>.md` del checkout principal, y el bot los lee al arrancar, sin copia | (a): una copia fijada al lock, como la de un subagente, y los instaladores ya son idempotentes; (b) si (a) duplica lógica de `sync-rules`. (c) depende de que el bot los lea cada vez que arranca. Nada lo controla, y es un riesgo: en el piloto del ADR-011 los bots de rol se salteaban el procedimiento al que su `SOUL.md` solo apuntaba (hallazgos 2 a 4), aunque ningún hallazgo midió la lectura de archivos al arrancar |
| Q2 | ¿Dónde vive la memoria compartida? | (a) `barrilete-rules`, una carpeta por proyecto: un solo repo, pero público, así que las decisiones de un proyecto de un cliente serían públicas; (b) un repo privado nuevo, una carpeta por proyecto (su nombre queda afuera); (c) el repo de cada proyecto, `.barrilete/memory/`: junto al código, pero un proyecto con varios repos (ADR-011 D1) tiene que elegir uno | (b): la unidad es el proyecto, no el repo (ADR-011 D1), y `barrilete-rules` es público |
| Q3 | ¿Cómo se escribe un hecho? | (a) un PR que mergea la persona, uno por tanda (como las reglas); (b) una rama de datos que escribe un script sin PR (como `agents/learning`), y la persona poda; (c) directo a la rama troncal | (a): un hecho llega al contexto de todos los bots, así que uno equivocado o inyectado se propaga; (b) deja en todos texto que la persona no vio; (c) rompe «nada entra a la troncal sin PR» |
| Q4 | ¿Quién captura los hallazgos y propone reglas? | (a) el bot reviewer de cada sala, al publicar una review: un `finding` por hallazgo etiquetado con `learning.py emit finding`; (b) una automatización de Orca en un bot, `--on github.pr_merged` de los repos del proyecto, que corre un comando del kit (D5) que lee las reviews del PR mergeado y emite sus hallazgos; (c) (a) para los hallazgos, más una automatización semanal (`--trigger weekly`) que corre el comando del reporte de Q6 y, cuando una clase se repite, abre el PR de la propuesta en `.barrilete/rules/`. (b) y (c) necesitan un bot con el conector de GitHub conectado (`orca bot connectors --offer github`): los eventos `github.*` y abrir el PR pasan por él | (c): el reviewer tiene la clase a mano (ADR-006 D4), y solo algo que mira muchas reviews puede ver un patrón |
| Q5 | Con Orca, ¿de dónde salen `task_end`, `rules_ref`, `task_id`, `model` y los desvíos de los transcripts? | `task_end`: (a) lo emite `worker-done.sh` con el resultado del worker; (b) ninguno. `rules_ref` y `task_id`: (a) también desde `worker-done.sh`, con el rol del worker y el id de la tarea de Orca. Eso necesita un cambio en `learning.py`, cuyo `emit` hoy rechaza los dos campos (sale con 64; solo vienen de `task.json`), y una enmienda del ADR-007 D6, que deja `rules_ref` para los agentes `bk`; (b) ninguno. `model`: (a) el encargado arranca siempre los workers con `orca orchestration worker-start --model <id>`, y el mismo id llega a `learning.py` en una variable que lee (un cambio en `learning.py` y en el arranque del worker: hoy Orca no exporta ninguna variable de modelo); (b) ninguno, y los eventos de Orca quedan en `unknown`, fuera de toda celda del ADR-007 D5. Desvíos de transcripts (`user-correction`, `interrupt`…): (a) se dejan; (b) un adaptador que lee los chats de Orca | `worker-done.sh` emite `task_end`, `rules_ref` y `task_id` (ya es el último comando del worker, enmienda #392 del kit/ADR-009), con el cambio en `learning.py` y la enmienda del ADR-007 D6 que eso pide; `model` por (a), porque sin él no se mide nada de Orca; los desvíos de transcripts se dejan hasta que una regla los necesite |
| Q6 | ¿Quién corre el reporte por celda (#432, #434) y el A/B (#433), y cuándo? En los dos casos son un comando del kit junto a `learning.py` (D5) | (a) la persona, cuando quiere; (b) la automatización semanal de Q4 (c), que también propone; (c) las dos | (c): la persona puede mirar una celda cuando quiera, y las propuestas necesitan que el reporte corra con horario |

## Alternativas descartadas

- **Dejar el vault como vista personal** (ADR-007 D1). La persona lo dejó (D2).
- **Seguir corriendo `bk learn` hasta que algo lo reemplace.** barrilete-workspace está deprecado, y el vault ya no recibe nada (Contexto).
- **Un archivo de reglas generado en el `~/.claude/` de la persona desde el lock.** Es el modelo de hoy sin el vault: sigue dependiendo de una máquina y de los perfiles de un usuario.
- **El `MEMORY.md` de cada bot como memoria compartida**, copiando un hecho por correo a los demás. Cada copia puede divergir, nadie la revisa y no sale de la máquina.
- **La memoria compartida en el store de aprendizaje.** El evento no tiene campos de texto a propósito (ADR-007 D3), y un hecho de memoria es texto.

## Consecuencias

- **Se gana:** una fuente para cada cosa (reglas en `barrilete-rules`, hechos en un repo, aprendizaje en el store del proyecto), ninguna atada a una máquina; un bot recibe las reglas que fija el proyecto; las decisiones de la persona se escriben una vez, con un enlace a sus palabras.
- **Cuesta:** las casas de los bots se actualizan después de cada PR del lock (Q1); la memoria compartida suma un repo o una carpeta y PRs para revisar (Q2, Q3); lo que hacía `bk learn` hay que rehacerlo en el kit (Q4 a Q6).
- **Riesgo:** hasta que Q1 esté hecho, los bots siguen recibiendo el `INDEX.md` congelado, que todavía pide `bk handoff`. D2 deja el import hasta entonces a propósito: una lista congelada es mejor que ninguna.
- **Riesgo:** un hecho inyectado en la memoria compartida llega a todos los bots del proyecto. Q3 decide cuánta revisión lleva.
- **Lo que sigue, cuando la persona conteste Q1 a Q6** (issues nuevos; este PR no escribe código, scripts ni skills):
  - Q1: los instaladores, o `sync-rules`, y correrlos en la casa de cada bot; después la persona saca `~/.claude/barrilete-lessons.md` y su import.
  - Q2 y Q3: el repo o la carpeta de la memoria, el chequeo de su formato, y pasar ahí los hechos compartidos del `MEMORY.md` de cada bot.
  - Q4 a Q6: #431, #432, #433, #434 y #437, reescritos sin `bk`; `worker-done.sh`, `learning.py` y el arranque de los workers si Q5 es (a).
  - En `barrilete-rules`: la regla `handoff-con-bk-handoff` (depende de `bk`), el encabezado de `classes.yml` que nombra `bk learn`, y valores de `applies_to` para el coordinador y el encargado (D3).
  - Las otras dependencias del kit con `bk` (ADR-004, ADR-005, `bk done` y `BK_TASK_DIR` en las skills, `bk roles` en ADR-009 D11): fuera de este ADR, necesitan su propio issue.
- **Frases corregidas en este PR:** `AGENTS.md` y `AGENTS.es.md` (quién lee `check_run`), la skill `review-pr` (quién lee la etiqueta), la página del evento de aprendizaje, en y es (quién mide y quién escribe `finding`), y los índices. Las que quedan como están, y por qué, están listadas en el PR.
