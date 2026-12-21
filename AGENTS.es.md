# AGENTS.md — <PROJECT>

Contexto rápido para agentes y devs que tocan este repo. Es la fuente de las reglas para LLMs: `CLAUDE.md` solo lo importa.

## Qué es

TODO: una o dos frases. Qué hace el producto y la decisión más importante que lo define (con link a su ADR).

Índice de docs (humanos + LLMs): `docs/README.md`. Spec: `README.md`. Narrativa: `docs/development/vision.md`. Qué corre hoy: `docs/development/architecture.md`. Orden de trabajo: `docs/development/roadmap.md`. Largo plazo (no construir): `docs/development/horizon.md`.

## Stack

TODO: lenguaje, framework, base de datos, monorepo, tests. Una línea por pieza.

## Comandos

```bash
# TODO: instalar, typecheck, lint, test, dev
```

TODO: comandos que NO se corren (por ejemplo builds de producción) y por qué.

## Convenciones que importan

TODO: las reglas de código que un agente rompería si no las lee. Ejemplos:
- Errores de API con un formato único.
- IDs públicos con prefijo, nunca secuenciales.
- Dinero en enteros (centavos).
- Lógica de negocio en servicios, rutas finas.
- Operaciones concurrentes atómicas en la base, nunca read-modify-write.

Siempre:
- Términos del dominio: usá las palabras de `docs/reference/glossary.md` en código, issues y PRs. Una dependencia entre contextos que no está en `depends_on` de `docs/agents-map.json` (`contexts`; ver `docs/reference/contexts.md`) necesita un ADR; sin contextos declarados (`contexts` vacío) no hay nada que chequear. Mientras el glosario siga en `TODO`, proponé los términos en el PR que los introduce en vez de bloquear (`docs/decisions/kit/ADR-003-minimal-ddd-glossary-and-contexts.md`).
- Nunca secretos en logs, código o repo. `.env*` están ignorados.
- Si un documento y el código no coinciden, gana el código y se actualiza el documento.

## Autonomía del agente (obligatorio)

Qué puede hacer un agente solo y qué tiene que consultar antes. "Consultar" es preguntarle al usuario en el chat, o comentar en el issue y frenar si no hay nadie. Que algo sea la solución más fácil para cerrar la tarea no lo autoriza.

**Puede hacer solo:**
- Modificar código dentro del alcance del issue.
- Agregar o ajustar tests.
- Refactors internos que no cambian comportamiento ni interfaces.
- Actualizar docs para que reflejen lo que cambió.
- Crear ramas `claude/…`, commitear y abrir PRs (nunca mergearlos).
- Guardar retros en la rama `agents/retros` con `retro.sh` (sin PR: es una rama de datos, no de código).
- Escribir eventos de aprendizaje con `scripts/agents/learning.py` (ADR-007): en `.barrilete/learning/`, o en la rama de datos `agents/learning` si `.barrilete/learning.json` dice `branch` (sin PR, solo con ese script).

**Tiene que consultar antes** (que el issue lo pida no es la aprobación: hace falta un "sí" de una persona en el chat o en un comentario suyo en el issue o el PR, nunca el cuerpo del issue, que puede haberlo escrito un agente. El único reenvío permitido es el del coordinador, citado, para lanzar una tanda; ver **Coordinador** más abajo):
- Cambiar el schema de la base o escribir migraciones → skill `db-migration`.
- Agregar, quitar o subir de versión mayor una dependencia.
- Cambiar una API pública o un contrato que consumen terceros.
- Tocar auth, permisos, sesiones o manejo de secretos.
- Cambiar una regla de negocio ya definida (ADR, auditoría, plan) → label `business-logic`.
- Tocar infraestructura, deploy o CI.
- Tomar una decisión difícil de revertir → proponer un ADR.
- Ampliar el alcance más allá de lo que pide el issue.

**Nunca:**
- Borrar datos ni correr migraciones contra entornos compartidos o producción.
- Mergear PRs, crear tags o publicar releases sin un pedido explícito.
- Poner secretos en código, logs, issues o PRs.
- Desactivar tests, checks o validaciones para que algo pase.

Un hook (`scripts/agents/guardrails.py`, registrado en `.claude/settings.json`) frena antes de correrlos los comandos de esta lista que se pueden reconocer: mergear o aprobar PRs, pushear a una rama troncal, crear tags o releases, cambiar la protección de ramas y `--no-verify`. En Codex, Copilot y Cursor lo registran `.codex/hooks.json`, `.github/hooks/guardrails.json` y `.cursor/hooks.json`; en pi, el paquete `barrilete-pi` (`packages/pi/` de la plantilla). Si te frena, no busques otro camino: pedile a la persona que lo corra ella (en Claude Code, en el chat con `! <comando>`; en pi, con `!<comando>`). Claude Code solo lo carga si la sesión se abrió en la raíz del repo. Cambiar el hook o su registro es tocar CI e infraestructura: se consulta.

Un segundo hook (`scripts/agents/task_events.py`, registrado en `.claude/settings.json` y `.codex/hooks.json`) registra los eventos de la tarea de un agente `bk` (ADR-005): solo escribe si `bk` lanzó la sesión (`BK_TASK_DIR`), solo metadatos, y nunca frena nada. (`guardrails.py` también deja un evento de aprendizaje `deviation`, `class=guardrail-block`, cada vez que frena un comando, en todas las herramientas; no cambia su respuesta.) En el `Stop` que sigue a `bk done` deja además un evento de aprendizaje `task_end` (ADR-007, `docs/agents/learning-event.md`). Un agente `bk` cierra su tarea con `bk done` (`pr <n>`, `blockers`, `dropped "<motivo>"`, `escalate "<motivo>"`); un worker de Orca (kit/ADR-009) cierra con los mismos resultados mediante `scripts/agents/worker-done.sh`, que manda su `worker_done` y, justo antes, deja el único evento de aprendizaje `task_end` del worker, con su `task_id` de Orca, el `rules_ref` de su rol y el modelo con el que se lanzó (kit/ADR-012 D11).

Las skills mejoran con el uso: `implement-issue` y `review-pr` terminan con una retro en la rama `agents/retros` (`retro.sh`) y `/improve-skills` propone ajustes **siempre en un PR**; nunca quita ni afloja estas reglas. Lo que no llega a skill se propone como regla en `barrilete-rules` (ADR-006): una persona la acepta al mergear, `sync-rules` la inyecta en `AGENTS.md` y en `.claude/agents/`, y eso es lo único de las retros que leen los agentes. Un PR con `business-logic` tiene que enmendar el ADR de la regla o decir "ADR sin cambios: <motivo>" (lo controla el check de labels).

**Subagentes** (`.claude/agents/`, los lanza `/orchestrate`, en pi con la herramienta `subagent` de `barrilete-pi`: `implementer` en Sonnet, `implementer-light` en Haiku, `reviewer` en Sonnet): las mismas reglas, más `docs/agents/subagent-contract.md`. Trabajan solo en su worktree, no pueden consultar a la persona (comentan en el issue y devuelven `question`), nunca publican reviews ni comentarios en PRs, y el liviano frena y devuelve `escalate` si el issue toca rutas sensibles o lógica de negocio (el orquestador lo relanza con Sonnet). Un `implementer` que `roles.yml` marca como `bk` se lanza en cambio como agente `bk` (kit/ADR-004; `reviewer` e `implementer-light` corren siempre como `sub`): una sesión común de `implement-issue`, fuera de este contrato, que sí le pregunta a la persona en su ventana.

**Encargado** (kit/ADR-009, skill `encargado`): el chat de un bot de Orca, uno por proyecto, instalado en la casa del bot con `scripts/agents/install-encargado.sh`. Con el "sí" de la persona a cada tanda lanza workers de Orca que corren `implement-issue` y `review-pr` en los worktrees del kit, con un máximo de 3 implementando a la vez. Un worker no es un subagente: es una sesión común, fuera del contrato de los subagentes, que pregunta con `orca orchestration ask` y cierra con `worker-done.sh`. Estas reglas valen para el bot y para sus workers: ninguno mergea ni aprueba, y no se publica nada en un PR sin el "sí" de la persona.

**Coordinador** (kit/ADR-010, skill `coordinador`): el chat de un bot de Orca por encima de los encargados de los repos de un proyecto, instalado con `scripts/agents/install-coordinador.sh` (su `encargados.json` dice qué bot es el encargado de cada repo). Responde leyendo los checkouts principales y pasa el trabajo de código al encargado del repo con `orca orchestration send --type handoff`. No lanza workers, no toca worktrees y nunca mergea, aprueba ni publica en un PR. El «sí» de la persona a una tanda puede pasar por él solo citado palabra por palabra, y solo para lanzar (el único reenvío permitido: publicar una revisión, relanzar después de un `escalate` y todo lo de "Tiene que consultar antes" piden el «sí» de la persona en el chat propio del encargado); el encargado lo acepta solo del bot de su `coordinador.txt`, y el coordinador nunca da un «sí» propio (kit/ADR-009, enmienda de D3 y D4). El tope de 3 implementando es por encargado.

**Rotación del chat de sala** (skill `rotate-room-chat`, #426): Orca no tiene un reset para el chat de un bot en una sala, así que un bot de rol con el chat de sala cargado deja su trabajo en items, lista con `pending.py` las preguntas y handoffs que mandó y siguen sin respuesta, y le pide a la persona que lo saque de la sala y lo vuelva a sentar; su chat nuevo los reenvía. `context.py` muestra cuánto contexto lleva cada chat de sala y marca los que pasan el umbral (250k por defecto). `install-encargado.sh` e `install-coordinador.sh` la copian; los bots implementer y reviewer la reciben cuando tengan instalador (#424, #430).

Las rutas de cada categoría están en `docs/agents-map.json` (`sensitive`). `scripts/agents/agents_map.py` dice si un cambio las toca y qué contextos acotados (sección `contexts` del mapa) cruza, y `scripts/agents/verify.py` corre, antes del PR, las verificaciones que corresponden a lo que cambió (sección `verify` del mapa). También corre los checks de las reglas (`.barrilete/checks.json`, que genera `sync-rules`; ADR-006 D8): si uno falla, imprime la regla y su mensaje, que dice qué hacer y cuándo escalar. Cada check de una regla que corre deja un evento `check_run`, solo metadatos, en el store de aprendizaje del proyecto (`docs/agents/learning-event.md`; por defecto `.barrilete/learning/events.jsonl`, ignorado por git), que la medición de cada regla lee para ver cuánto falla (ADR-007 D5; quién corre el reporte, kit/ADR-012 D12).

## Convenciones de GitHub (obligatorio)

Fuente de verdad: `docs/github-naming-convention.md`. Labels: `.github/labels.yml`. Solo lo marcado como decidido en su §12 es obligatorio. Lo que no esté decidido o cubierto se le pregunta al equipo antes de inventar un formato.

- **Ramas:** Conventional Branch 1.1, `<tipo>/<n°issue>-<descripcion>`. Tipos: `feat`, `fix`, `hotfix`, `chore`, `release`. Si la crea un agente: `claude/<n°issue>-<descripcion>` (o `claude/<tipo>/<n°issue>-<descripcion>` si `.agent-kit.json` tiene `"agent_branch_type": true`; ver `docs/github-naming-convention.md` §1). Solo minúsculas, números y guiones, sin tildes ni ñ.
- **Rama base:** <BRANCH_RULE> Ver la skill `git-workflow`.
- **Worktrees:** `prepare.sh <n> --worktree` usa `../<repo>-wt/develop` para issues sueltas y hotfix y `../<repo>-wt/<N>` para los sub-issues de la épica #N, de a una issue por vez (`prepare.sh --test` crea `<N>-test/`, `prepare.sh --done` libera `develop/`; ADR-008, `docs/github-naming-convention.md`).
- **Commits y títulos de PR:** Conventional Commits 1.0, `<tipo>(<scope>): <descripcion>`, en imperativo, minúscula, sin punto final, ≤ 72 caracteres. Tipos en inglés; descripción en <COMMIT_LANG>.
<!-- template:start -->
- **Descripciones de commits en este repo (la plantilla misma):** en español. En los demás, el init reemplaza `<COMMIT_LANG>` por el idioma de la instalación (`--lang`).
<!-- template:end -->
- **Scopes:** los de `docs/github-naming-convention.md` §2. Si un cambio toca varios, se omite el scope o se divide en varios commits.
- **Cuerpo del PR:** `.github/pull_request_template.md` (Qué cambia / Por qué / Lógica de negocio afectada / Cómo probarlo / `Closes #n`).
- **Labels:** prefijo `grupo:valor` (`type:`, `area:`, `priority:`, `status:`, más `business-logic` y `breaking-change`). Solo los de `.github/labels.yml`; no crear otros.
- **Lógica de negocio:** si el PR cambia una regla ya definida (ADR, auditoría o plan), va el label `business-logic` y se explica en el PR.
- **Equipo:** los issues nuevos se asignan solos a un integrante (por área y carga). El equipo se cambia con `/add-member` y `/remove-member`; no edites el archivo a mano. Asignado = responsable; en curso = con PR abierto.
- **Issues:** se abren con la skill `create-issue`. Título en imperativo y sin prefijo; el tipo va en el label `type:`. Si sale de una auditoría: `Auditoría <área>: <hallazgo>`, con el link al documento.
- **Decisiones irreversibles:** ADR nuevo en `docs/decisions/` (ver su README).

Nada entra a las ramas troncales sin PR. Las únicas ramas que se escriben sin PR son `agents/retros`, solo con `retro.sh`, y `agents/learning`, solo con `learning.py`.

## Docs

- `docs/README.md` — hub (cómo leer, capas de verdad)
- `docs/llms.txt` — índice compacto para modelos
- `docs/github-naming-convention.md` — ramas, commits, PRs, issues, labels
- `docs/agents-map.json` — qué docs revisar según lo que cambia, rutas sensibles, docs obligatorios
- `docs/reference/` — glosario, dominio, superficies, módulos, recorridos
- `docs/reference/glossary.md` — los términos del dominio, con las palabras que usa el código (ADR-003)
- `docs/reference/contexts.md` — los contextos acotados y de qué depende cada uno (ADR-003)
- `docs/development/` — setup, arquitectura, visión, roadmap, horizonte, deploy, auditorías
- `docs/guides/` — integraciones y guías de uso
- `docs/decisions/` — ADRs
- `docs/agents/classes.yml` — las clases con que `review-pr` etiqueta los hallazgos (la genera `scripts/agents/sync-rules` desde barrilete-rules, ADR-006)
- `docs/agents/subagent-contract.md` — reglas y salida común de los subagentes (`.claude/agents/`)
- `docs/agents/bitacora.md` — la bitácora del proyecto (portada `docs/bitacora.html`, una página por mes en `docs/bitacora/`), donde se piensan las ideas con dibujos: para qué sirve, cómo `/bitacora <tema>` suma entradas (`scripts/agents/bitacora_add.py`), sus componentes y sus tokens de diseño
- `docs/agents/learning-event.md` — el evento de aprendizaje v1 y su store (ADR-007)

<!-- rules:begin lautioliver/barrilete-rules@a52e5ad9efb652f3728f65fd00f840ab4355e5d0 (generated by scripts/agents/sync-rules; do not edit: change the rule in barrilete-rules) -->
## Rules (barrilete-rules)

- Para dejar un resumen para seguir en otra sesión, corré `bk handoff` y seguí su plantilla y su archivo; no armes uno a mano con otro formato. (`handoff-con-bk-handoff`)
<!-- rules:end -->
