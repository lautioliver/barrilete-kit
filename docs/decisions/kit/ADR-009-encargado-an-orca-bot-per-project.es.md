# ADR-009 — El encargado: un bot de Orca por proyecto que orquesta con las reglas del kit

## Estado

Aceptado (2026-12-14). @lautioliver lo aceptó en el chat el 2026-12-14, D1 a D11 tal como están en el PR #396, incluidas las propuestas del agente listadas abajo, sin cambios.

Origen: lautioliver/barrilete-kit#391, épica lautioliver/barrilete-kit#389, verificación lautioliver/barrilete-kit#390 ([resultados](https://github.com/lautioliver/barrilete-kit/issues/390#issuecomment-7686660405)).

Decidido por @lautioliver en el chat (2026-12-14), anotado en el cuerpo de la épica (lo escribió un agente, así que cuenta como aprobado cuando se acepte este ADR):
- Nombre, despertar, autonomía, disparos, dónde corre y la skill (D1, D2, D3, D4, D6, D7).
- Los worktrees del kit, que crea `prepare.sh` (D8), y el hook de guardrails en la casa del bot (D9).

Decidido por @lautioliver en el chat (2026-12-14), durante #391, después de #390:
- El contexto lleno lo compacta Orca en el mismo chat, sin rotación (D5). Reemplaza la "rotación sola" de la épica: Orca no abre otro chat.
- El encargado es un lanzador aparte de `/orchestrate`: todo va como worker de Orca, y de `roles.yml` lee solo el modelo (D11). `/orchestrate` y la columna de modo no cambian.
- El término *encargado* va en el glosario como una fila que se instala, igual que este ADR y la skill.

Decidido por @lautioliver en el chat (2026-12-14), en la revisión del PR #396:
- El tope de 3 lo comparten el encargado y `/orchestrate` (D3); enmienda ADR-004 D5.
- El candado pasa del encargado a su worker con un token (`handoff`/`claim`). Si el worker nunca lo toma, el encargado lo suelta, desasigna el issue y se lo dice a la persona (D8).
- Si el proyecto no está registrado en Orca, el encargado se lo dice a la persona y no lanza (D8).
- El worktree del revisor lo crea el encargado; enmienda ADR-008 D4 (D11).
- Cuando `implementer-light` devuelve `escalate`, el encargado le pregunta a la persona antes de relanzarlo con `implementer` (D11).

Propuesto por el agente y confirmado por @lautioliver al aceptarlo: que también se despierte cuando la persona le escribe y lea la cola cuando un worker reporta (D2, D4), el selector `path:` y la vuelta atrás si un lanzamiento falla (D8), cómo se cuenta el tope compartido (D3), la ruta absoluta y el hook que falla cerrado en la casa (D9), cómo cierra un worker (D10) y las reglas del rol en el spec (D11).

## Contexto

- `/orchestrate` (ADR-004) reparte hasta 3 issues entre subagentes o agentes `bk`, con el "sí" de la persona, pero es una corrida que termina: cuando se cierra la sesión, nadie sigue a los workers.
- Orca 1.4.309 tiene bots con un chat que no se cierra. La casa de un bot es `~/.orca/bots/<nombre>/` (`SOUL.md`, `MEMORY.md`, `memory/`, `skills/`). Orca reescribe `AGENTS.md`, `CLAUDE.md` y `bot.json`. Un bot lanza workers con `orca orchestration worker-start`, y estos reportan con `worker_done`.
- La casa del bot no es el proyecto: no carga el `.claude/settings.json` del proyecto, así que no tiene guardrails.
- Lo que verificó #390 en Orca 1.4.309:
  1. `worker-start --worktree path:<ruta absoluta>` acepta un worktree hecho por `prepare.sh --worktree` (`<repo>-wt/develop`, `<repo>-wt/<N>`). Funciona aunque Orca lo oculte de `worktree list` (`externalWorktreeVisibility: hide`). `branch:` puede salir ambiguo (`selector_ambiguous`). El repo tiene que estar registrado en Orca: borrar desde la interfaz el workspace de un worker sacó del registro el repo de prueba, y el siguiente arranque falló con `selector_not_found`.
  2. Un worker de Claude en ese worktree carga el `.claude/settings.json` del repo, y el hook de guardrails frena `gh pr merge`. En la shell del worker `CLAUDE_PROJECT_DIR` sale vacío, pero el hook igual encuentra `guardrails.py`.
  3. Orca no pisa un `.claude/settings.json` escrito en la casa del bot, ni al reiniciar ni al editar el bot, y el chat del bot lo carga.
  4. Cuando se llena el contexto, Orca no abre otro chat. El agente compacta durante un turno ("Context compacted"). Orca además compacta un chat inactivo con ≥200k tokens unos 54 minutos después de su último turno ("Context compacted while idle", setting `nativeChatIdleCompaction`, activo por defecto).
  5. A un bot que terminó su turno lo despierta el `worker_done` de un worker que lanzó, en el mismo chat.

## Decisión

1. **D1. Nombre: encargado.** La skill del kit se llama `encargado`. El bot se llama «Encargado <proyecto>», y hay uno por proyecto.

2. **D2. Se despierta con los eventos de Orca.** El encargado se despierta cuando uno de sus workers reporta (`worker_done`), pregunta (`ask`) o se pierde (`escalation`), o cuando la persona le escribe. No hace polling ni usa automatizaciones para mirar a sus workers. #390 (punto 5) verificó el despertar con `worker_done`; el de `ask` y `escalation` es lo que dice la guía `orchestration` de Orca ("When Orca wakes you"), y lo comprueba el piloto (#395).

3. **D3. Cada tanda necesita el "sí" de la persona en el chat del bot.** El encargado propone qué issues lanzar, con rol y modelo, y espera. Nunca aprueba solo y nunca mergea. Como mucho 3 agentes implementan a la vez en el proyecto, contando los workers del encargado y lo que lanzó `/orchestrate` (subagentes y agentes `bk`): el tope es compartido. Cada implementador tiene el candado de su worktree, así que antes de cada tanda el encargado cuenta los worktrees de `<repo>-wt/` cuyo candado tiene un agente vivo (`worktree-lock.sh status`), y `/orchestrate` hace lo mismo.

4. **D4. Solo actúa por sus workers y por la persona.** No revisa la cola periódicamente: lee la cola (GitHub) cuando la persona se lo pide o cuando un worker reporta.

5. **D5. El contexto lleno se compacta en el mismo chat; no hay rotación.** El encargado sobrevive a una compactación (#390, punto 4). Nunca confía en lo que recuerda del contexto. En cada despertar vuelve a leer su estado de GitHub (issues, PRs, CI), de `orca orchestration worker-show` y de su `MEMORY.md`. Anota en `MEMORY.md` lo que necesita entre despertares, como los dispatches que lanzó y para qué issue.

6. **D6. Todo corre en Orca, en esta máquina.** El encargado y sus workers corren en el Orca local. Otras máquinas (`--on`) quedan fuera de la v1.

7. **D7. El encargo es una skill nueva del kit.** `.claude/skills/encargado/` (en y es) se instala en la casa del bot (`skills/`) junto con su `SOUL.md`.

8. **D8. Los worktrees son los del kit (ADR-008), y los crea `prepare.sh`.**
   - Primero comprueba que el proyecto esté registrado en Orca (`orca repo show --repo path:<raíz>`). Si no lo está, se lo dice a la persona y no sigue.
   - Corre `prepare.sh <n> --worktree` desde el checkout principal del proyecto. Eso valida y asigna el issue, crea la rama y toma el candado del worktree.
   - Le pasa el candado a su worker con `scripts/agents/worktree-lock.sh handoff <worktree>`. El primer paso del worker es `WORKTREE_LOCK_HANDOFF=<token> worktree-lock.sh claim <worktree>`.
   - Lanza el worker con `worker-start --worktree path:<ruta absoluta>`, nunca con `branch:`, `new-child` ni `new-top-level`.
   - Si el arranque falla, deshace lo que hizo: cancela el traspaso y libera el worktree (`worktree-lock.sh release <worktree>`, que puede hacer porque es el dueño), desasigna el issue y se lo dice a la persona. No reintenta solo.
   - El chat del encargado no se cierra, así que un candado que pasó nunca queda vencido. Cuando un worker reporta (`worker_done`) o se pierde (`escalation`), el encargado corre `worktree-lock.sh status <worktree>`. Si el candado sigue siendo suyo (el worker nunca lo tomó), lo suelta, desasigna el issue si no se abrió un PR y se lo dice a la persona.
   - En el bot, `prepare.sh` necesita `BK_HUMAN` cuando su token de `gh` no tiene usuario (un token de GitHub App), como en el contrato de los subagentes.
   - Sin verificar todavía: #390 no corrió `prepare.sh` ni el candado bajo Orca. `worktree-lock.sh` toma como dueño el `claude` más cercano entre los ancestros; nadie comprobó qué proceso corre el chat del bot y sus workers, ni si necesitan `WORKTREE_LOCK_PID`. El piloto (#395) comprueba `prepare.sh` → `handoff` → el `claim` del worker con el token. Si falla, este ADR se enmienda antes de que #393 dependa de eso.

9. **D9. Los guardrails del kit van en la casa del bot, con ruta absoluta y fallando cerrado.**
   - El instalador escribe `.claude/settings.json` en la casa con el hook `PreToolUse` de `scripts/agents/guardrails.py`, apuntando a la ruta absoluta en el checkout principal del proyecto.
   - La casa no es un repo de git, así que el comando del proyecto (ruta relativa, después `git rev-parse`, si no `exit 0`) dejaría al bot sin guardrails. En la casa, si `guardrails.py` no existe, el hook bloquea (exit 2) en vez de dejar pasar el comando.
   - Orca no pisa ese archivo (#390, punto 3). El instalador falla si no puede escribirlo, y la skill no se instala sin él.
   - Los workers llevan el hook propio del repo (#390, punto 2).

10. **D10. Un worker de Orca cierra con `worker_done`, no con `bk done`.**
    - Una sesión es un worker de Orca cuando su prompt trae un Task ID y un Dispatch ID (skill `orchestration` de Orca). Sin `BK_TASK_DIR`, ADR-005 no le aplica.
    - Reporta con `worker_done`, con el vocabulario del contrato de los subagentes (`pr <n>`, `blockers`, `dropped "<motivo>"`, `escalate "<motivo>"`). Pregunta con `orca orchestration ask`, no con `question`.
    - Tomó el candado con el token (D8), así que es su dueño, y lo suelta como último paso sea cual sea el resultado (`pr`, `blockers`, `dropped`, `escalate`), con `worktree-lock.sh release <worktree>`; en `develop/`, después de `prepare.sh --done`. No lo pasa con `handoff`. #392 lo escribe en `implement-issue` y `review-pr`.

11. **D11. El encargado lanza todos los roles como workers de Orca.**
    - De `roles.yml` (el `.barrilete/roles.yml` del proyecto, después el de `bk`) lee solo el modelo de cada rol, para `--model`. La columna de modo no le aplica.
    - El worker no carga ningún `.claude/agents/<rol>.md`, así que el spec lleva las reglas de su rol. `implementer-light` para y devuelve `escalate` ante rutas sensibles o lógica de negocio; el encargado le muestra el motivo a la persona y lo relanza con `implementer` solo después de su "sí" (una tanda nueva, D3). `reviewer` devuelve su borrador y no lo publica: el encargado le pregunta a la persona.
    - Un revisor no tiene un issue para `prepare.sh`, y no arranca en el checkout principal del proyecto (ahí trabaja la persona, y puede no estar en la rama base). El encargado crea su `<repo>-wt/review-<pr>-<sufijo>/` antes de lanzarlo, con los comandos de `reviewer.md` (su propio ref `refs/review/<pr>-<sufijo>`, con HEAD suelto en la punta del PR), y lo lanza ahí con `path:`. El revisor lo borra junto con su ref al terminar, como dice ADR-008 D4. Los scripts del kit que corre (`red.sh`, `agents_map.py`, `retro.sh`) salen de la rama base, como en `reviewer.md`. Sin verificar en Orca: lo comprueba el piloto.
    - "Nunca publicar" depende solo del spec: `guardrails.py` frena el merge y la aprobación, pero no `gh pr review --comment`.

## Cambios a otros ADR

- **ADR-004:** recibe una `## Enmienda` (2026-12-14). La columna de modo de `roles.yml` no cambia, y el encargado es otro lanzador que solo lee el modelo por rol (D11). D5 cambia: el tope de 3 se comparte con el encargado, y `/orchestrate` cuenta los candados tomados de `<repo>-wt/` como dice D3. El candado de `prepare.sh` evita dos agentes en el mismo worktree, los haya lanzado quien sea.
- **ADR sin cambios: ADR-005.** Solo aplica a una sesión con `BK_TASK_DIR`. Un worker de Orca no lo tiene, así que los hooks de ADR-005 no escriben nada (su D1), y cierra como dice D10.
- **ADR-008:** recibe una `## Enmienda` (2026-12-14), solo en D4: con el encargado, el worktree de revisión lo crea el encargado (mismo nombre, lugar y ref) y el revisor lo sigue borrando (D11). Lo demás no cambia: `prepare.sh` sigue creando los worktrees con los mismos nombres y el mismo candado, y Orca solo los usa con `path:` (D8). No se usa un worktree hecho por Orca (`new-child`, `~/orca/workspaces/…`).

## Alternativas descartadas

- **Los worktrees de Orca (`--worktree new-child`).** Se saltean `prepare.sh`: sin asignación, sin chequeo de bloqueos, sin candado, y con carpetas fuera de `<repo>-wt/` que `cleanup.sh` no ve.
- **Un bot sin los guardrails del kit.** Orca le da `full-access`: podría mergear o pushear a `main`.
- **Rotar a un chat nuevo cuando se llena el contexto.** Orca ya compacta en el mismo chat. La rotación la tendría que construir y probar el kit sin ganar nada, si el estado vive en GitHub y en `MEMORY.md` (D5). Decisión de la persona.
- **Polling o automatizaciones para seguir a los workers.** Orca ya despierta al bot (#390, punto 5), y el polling gasta tokens de Opus mientras no pasa nada.
- **Un cuarto modo `orca` en `roles.yml`.** Tocaría `mode.py`, su test y `/orchestrate`, que no lo necesitan. Decisión de la persona.
- **Correr `/orchestrate` tal como está dentro del bot.** Es una corrida que termina, y sus subagentes no le pueden preguntar a la persona.

## Consecuencias

- Se gana: un orquestador que no termina con la sesión, que se despierta solo con los eventos de sus workers y que mantiene las reglas del kit (asignación, candado, guardrails, sin merge).
- Cuesta: un chat de Opus por proyecto y el paso de instalación en la casa del bot. Un contexto compactado pierde detalle, que el encargado recupera de GitHub y de `MEMORY.md`.
- Lo implementan, en la épica #389:
  - #392: `implement-issue` y `review-pr` cierran como worker de Orca (D10).
  - #393: la skill `encargado` (D2–D5, D8, D11).
  - #394: el instalador en la casa del bot, con guardrails (D7, D9).
  - #395: piloto y docs.
  - `/orchestrate` cuenta los candados tomados para el tope compartido (D3): un issue a abrir después del merge.

## Enmienda 2026-12-14

Por lautioliver/barrilete-kit#392, decidido por @lautioliver en el chat. **D10 cambia en dos puntos:**

- **Orden.** El worker suelta el candado justo antes de su `worker_done`, y `worker_done` es su último comando (en `develop/`, `prepare.sh --done` va antes de soltarlo). `worker_done` despierta al encargado, así que el worktree ya está libre cuando cuenta el tope (D3). La única excepción a "sea cual sea el resultado": si su primer `claim` con el token dice `held`, el candado no es suyo, así que no suelta nada y cierra enseguida con `dropped`.
- **Cómo reporta.** Con `scripts/agents/worker-done.sh`, que corre una sola vez `orca orchestration send --type worker_done`. El resultado va en el subject (`pr <n>`, `blockers`, `dropped: <motivo>`, `escalate: <motivo>`). El outcome de Orca es `succeeded` cuando el trabajo terminó (`pr`, `blockers`: una revisión con bloqueantes sí terminó) y `failed` cuando no se pudo terminar (`dropped`, `escalate`), como lo define el preámbulo de worker de Orca.

El texto aceptado de arriba no se reescribe.

## Enmienda 2026-12-14 (#393)

Por lautioliver/barrilete-kit#393, antes de escribir la skill `encargado`, con el "sí" de @lautioliver para verificarlo primero. **El último punto del D8 queda verificado para el candado**:
- En Orca 1.4.309, un chat nativo tomó el candado de un worktree y lo pasó con `handoff`. Un worker que lanzó con `worker-start --worktree path:` lo tomó con `WORKTREE_LOCK_HANDOFF=<token> … claim`, lo soltó y cerró con `worker-done.sh` (lautioliver/barrilete-kit#393, comentario del 2026-12-14).
- El dueño es el `claude` del worker, cuyo padre es `orca-provider-exec`, así que no necesita `WORKTREE_LOCK_PID`.
- `worker-start` con `path:` rechaza `--name`.
- Queda para el piloto (#395): `prepare.sh` corrido desde el chat de un bot, con `BK_HUMAN`.

El texto aceptado de arriba no se reescribe.

## Enmienda 2026-12-14 (#400)

Por lautioliver/barrilete-kit#400, decidido por @lautioliver en el chat ([comentario](https://github.com/lautioliver/barrilete-kit/issues/400#issuecomment-7713798617) y los siguientes de ese día). **El D11 suma un límite a qué PRs revisa el encargado, y dice de dónde sale el modelo:**

- El riesgo que el D11 no trató: el revisor arranca dentro del worktree del PR, y un worker de Claude de Orca carga el `.claude/settings.json` que encuentra ahí (#390, punto 2). Entonces el PR decide qué hooks corren, con acceso total, y eso choca con "el revisor nunca corre código del PR" de `reviewer.md`.
- El encargado revisa solo los PRs que reportaron con `pr <n>` sus propios implementadores (anotados en su `MEMORY.md`), y nunca un PR de un fork: antes de crear el worktree de revisión, `gh pr view <pr> --json isCrossRepository,headRefName,headRefOid` tiene que dar `false`, la rama de ese worker y la punta que el encargado anotó cuando el worker reportó (si alguien más pusheó después, el encargado no lanza y le avisa a la persona). Cualquier otro PR lo revisa la persona con `/review-pr` en una sesión suya.
- Tampoco revisa un PR cuyo diff toca lo que el revisor cargaría o correría al arrancar: `.claude/settings.json`, `.claude/settings.local.json`, `orca.yaml` o los scripts que corren los hooks de `.claude/settings.json`. Un worker propio podría commitear uno malo (por ejemplo después de una inyección de prompt), y el revisor sería la primera sesión que lo carga, porque el implementador arrancó con los settings de la base. Ese PR lo revisa la persona en una sesión suya.
- Verificado en Orca 1.4.309 (lautioliver/barrilete-kit#400): un worker lanzado con `path:` no corrió el `scripts.setup` del `orca.yaml` del worktree, y `--setup` se rechaza con `path:` (`invalid_argument`: solo aplica a `new-child` y `new-top-level`). Es una razón más para el `path:` del D8.
- El modelo por rol (D11) sale de `bk roles`, corrido en el checkout principal del proyecto: aplica el orden de `bk` (el `.barrilete/roles.yml` del proyecto, el perfil activo, el `roles.yml` del workspace de `bk`). Sin `bk`, el `roles.yml` del proyecto y después `routing.py`.

El texto aceptado de arriba no se reescribe.

## Verificado en el piloto 2026-12-15 (#395)

Por lautioliver/barrilete-kit#395, con @lautioliver presente ([resultado](https://github.com/lautioliver/barrilete-kit/issues/395#issuecomment-7743927352)). No cambia ninguna decisión; cierra lo que D2, D8 y D11 dejaban para el piloto, en Orca 1.4.309:
- **D8:** desde el chat del bot anduvieron `prepare.sh --worktree`, `handoff` y el `claim` del worker, y el worker dejó `develop/` libre al terminar.
- **D11:** el revisor corrió en su `<repo>-wt/review-<pr>-<sufijo>/`, en la punta que tenía la línea del PR, y borró ese worktree y su ref.
- **D2:** los dos `worker_done` (implementador y revisor) despertaron al encargado sin un mensaje de la persona.
- **Sin verificar todavía:** el despertar con `ask` y con `escalation`, y si `prepare.sh` necesita `BK_HUMAN` en el chat de un bot (el piloto no lo anotó).
- **Hallado:** un candado `stale` hace pasar por libre un worktree con trabajo sin terminar (lautioliver/barrilete-kit#407).

El texto aceptado de arriba no se reescribe.

## Enmienda 2026-12-17 (#417)

Por lautioliver/barrilete-kit#417, decidida por @lautioliver (la pregunta le llegó a través del orquestador de #417; la segunda ronda de #418 acotó el alcance y ató la cita al coordinador, también decidido por la persona). **D3 y D4 cambian en un punto cada uno**, y solo cuando el proyecto tiene un coordinador (ADR-010):

- **D3.** El «sí» de la persona a una tanda puede llegar al encargado a través del coordinador, en un `orca orchestration reply` que cita las palabras de la propia persona y dice a qué responden, **solo para lanzar** esa tanda. Es el único reenvío: publicar una revisión en un PR, relanzar después de un `escalate`, una segunda ronda y todo lo de "Tiene que consultar antes" de `AGENTS.md` piden el «sí» de la persona en el chat propio del encargado, nunca reenviado.
- **D4.** "Solo actúa sobre sus workers y sobre la persona" suma los handoffs de su coordinador y ese «sí» citado (sección 5 de la skill). El encargado acepta la cita solo si se cumple todo esto: `coordinador.txt` en su casa nombra al bot (`install-encargado.sh --coordinador`; sin el archivo no acepta ningún «sí» reenviado), es un `reply` en el hilo de un handoff que recibió, el campo `from` que pone Orca es ese bot, y cita a la persona diciendo que sí a la propuesta que hizo. Cualquier otro caso no se acepta y el encargado le pregunta a la persona en su propio chat.
- No cambia: mergear y aprobar siguen siendo imposibles para los bots (D9) y el tope de 3 (D3) es el propio de cada encargado.
- Un handoff del coordinador es un pedido de que proponga, nunca una aprobación. La skill `encargado` lo dice en una sección 5 nueva.

El texto aceptado de arriba no se reescribe.

## Enmienda (propuesta) 2026-12-19 (#424)

Por lautioliver/barrilete-kit#424, en [ADR-011](ADR-011-project-room-with-one-bot-per-role.md), **propuesta**: rige cuando @lautioliver acepte el ADR-011 al mergear su PR, y solo para un proyecto con sala de grupo.

- **D3 y D11.** El «sí» «en el chat del bot» puede decirse en la sala, con @, al bot que actúa: D3, para lanzar una tanda; D11, para publicar una revisión y para relanzar después de un `escalate`. Orca marca el autor de cada mensaje, así que un «sí» de la persona se distingue de uno de un bot (ADR-011 D2). D4 («solo actúa sobre sus workers y sobre la persona») no se enmienda.
- **D8 y D11.** «El encargado lanza todos los roles» cambia solo en *quién* lanza, que el ADR-011 deja abierto (P1). Las reglas no cambian: `prepare.sh`, el candado pasado con `handoff`, `path:`, `--model` y las reglas del rol en el spec valen para cualquier bot que lance un worker (ADR-011 D3).

El texto aceptado de arriba no se reescribe.
