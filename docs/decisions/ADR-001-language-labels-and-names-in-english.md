# ADR-001 — Idioma del kit: labels, archivos y claves en inglés, prosa en dos idiomas

## Estado

Aceptado (2026-10-15). R-1 y la parte de `--lang` de R-6 quedan reemplazadas por la enmienda del 2026-12-22 (#456), al final.

Ámbito: kit

Aplicación: hasta que se mergee cada issue de la épica #111, rigen los nombres, labels e idioma actuales (`tipo:`, `logica-negocio`, descripciones de commit en español). Nadie usa los nombres nuevos antes de que su issue los introduzca; `AGENTS.md`, `docs/convencion-nombres-github.md` y `labels.yml` se alinean issue por issue.

Origen: épica #111 e issue #112. Decisiones D1–D6 aprobadas por @lautioliver en el chat el 2026-10-15.

## Contexto

- El kit tiene unas 25.000 palabras en 51 `.md`, todas en español. Solo el README tiene versión en inglés (`README.en.md`, #55).
- 43 archivos tienen nombre en español (`scripts/agentes/`, `preparar.sh`, `barandas.py`, `docs/mapa-agentes.json` con claves `cuando`, `revisar`…).
- Los labels (`tipo:`, `estado:`, `prioridad:`, `logica-negocio`) están cableados en unos 15 scripts y workflows (`ruteo.py`, `planificar.py`, `equipo.py`, `disponibles.sh`, `estado.sh`, `labels.yml`, `desbloquear.yml`, `labeler.yml`, plantillas de issue).
- Se quiere ofrecer el kit en inglés y en español. Mantener dos kits enteros duplicaría el trabajo; mezclar idiomas en los identificadores obliga a los scripts a conocer ambos.
- El kit está en 0.x: todavía se pueden romper nombres sin violar compatibilidad.

## Decisión

1. **R-1 (D1). La prosa se publica en dos idiomas como archivos hermanos.** `X.md` en inglés y `X.es.md` en español (por ejemplo `SKILL.md` y `SKILL.es.md`). Aplica a lo que se lee (README, guías, landing) y a lo que se instala (`AGENTS.md`, skills, `docs/`, plantillas de issue y PR). `init-plantilla.sh --lang es` reemplaza cada `X.md` por su `X.es.md` y borra los hermanos; con `en` (default) borra los `.es.md`. Combina con `--chico` sin perfiles nuevos: `perfiles/chico/` también tiene hermanos. Un check de `check-docs.py` falla si una versión quedó atrás (mismo número de encabezados y de bloques de código, como mínimo). Lo define #113: el check solo corre con `"parity": true` en `docs/agents-map.json`; la plantilla lo enciende cuando su contenido está traducido (#115) y el init lo apaga en los proyectos, que tienen un solo idioma. `parity_ignore` en el mapa lista las excepciones (`CHANGELOG.md`, este ADR). **Excepción para los agentes (enmienda de #115, 2026-10-15, aprobada por @lautioliver en el chat):** Claude Code carga como agente cualquier `.md` de `.claude/agents/`, así que un `X.es.md` ahí sería un segundo agente con el mismo `name:`. El hermano en español de un agente vive en `.claude/i18n/agents/<name>.es.md`; `--lang es` lo mueve a `.claude/agents/<name>.md`, y con `en` se borra `.claude/i18n/`. El check de paridad reconoce el par en esa ubicación, y `check-docs.py` falla si queda un `.es.md` dentro de `.claude/agents/`. Vale solo para los agentes: las skills (Claude Code solo lee `SKILL.md`) siguen con su hermano al lado. **`llms.txt` (enmienda de #115, parte 2):** no es Markdown, así que su hermano es `llms.es.txt` (el init y el check de paridad lo tratan igual que un `X.es.md`; aprobada por @lautioliver en el chat, 2026-10-16). **Formularios de issue (enmienda de #115, parte 3; aprobada por @lautioliver en un comentario del PR #140 (2026-10-16): https://github.com/lautioliver/barrilete-kit/pull/140#issuecomment-6224249022):** GitHub ofrece como formulario cada `.yml` de `.github/ISSUE_TEMPLATE/`, así que un `X.es.yml` ahí sería un formulario más. Mismo trato que los agentes: el hermano en español vive en `.github/i18n/ISSUE_TEMPLATE/<nombre>.es.yml`, `--lang es` lo mueve a `.github/ISSUE_TEMPLATE/<nombre>.yml` y `.github/i18n/` se borra en los dos idiomas. El check de paridad compara el par por las claves `type`, `id` y `labels` (la prosa cambia, la estructura no) y falla si queda un `.es.yml` dentro de `ISSUE_TEMPLATE/`. `labels.yml` y la plantilla del PR usan el hermano de siempre (`labels.es.yml`, `pull_request_template.es.md`).
2. **R-2 (D2). Los labels son siempre en inglés, en los dos idiomas.** `type:`, `area:`, `priority:`, `status:`, `business-logic`, `breaking-change`. Son identificadores, como los tipos de commit. Los proyectos en 0.9 migran con `aliases` de label-sync, que conserva los labels ya puestos en los issues.
3. **R-3 (D3). Archivos, rutas y claves JSON van en inglés.** Por ejemplo scripts/agents/guardrails.py (a crear), docs/agents-map.json (a crear), claves `when` y `review`. Solo se traduce la prosa. `actualizar.py` lleva una tabla de renombres para proyectos en 0.9.
4. **R-4 (D4). Los mensajes de los scripts salen solo en inglés.** No se traducen ni se parametrizan por idioma.
5. **R-5 (D5). Los cambios con ruptura (R-2, R-3) entran antes del tag `v1.0.0`.** En 0.x se puede romper compatibilidad. El issue #91 queda bloqueado por la épica #111.
6. **R-6 (D6). La descripción de commits y los títulos de PR van en el idioma de instalación.** Los tipos y scopes de Conventional Commits siguen en inglés. Hoy `AGENTS.md` fija español; pasa a depender de `--lang`. **Cómo se aplica (enmienda de #115, parte 3; aprobada por @lautioliver en el chat, 2026-10-16):** el marcador `<COMMIT_LANG>` va donde el kit fija el idioma de las descripciones (`AGENTS.md` en los dos idiomas, la convención, la skill `git-workflow` y el `AGENTS.md` del perfil chico); el init y `install.py` (que corre el init) lo reemplazan por `English` o `español` según `--lang`. El kit mismo sigue con descripciones en español: lo dice su `AGENTS.md` en un bloque `template:` que el init borra.
7. **R-7. Los ADRs del kit no son los del proyecto.** Un ADR con la línea exacta `Ámbito: kit` (debajo de `## Estado`, ver `decisions/README.md`) explica por qué el kit es como es y vive solo en este repo. `init-plantilla.sh` (modo completo y `--chico`) borra esos ADRs y las líneas que los listan en `docs/README.md` y `docs/llms.txt`, que van entre marcadores `<!-- plantilla:inicio -->` y `<!-- plantilla:fin -->`; el proyecto numera los suyos desde `ADR-001` y conserva el TODO de su primer ADR. `actualizar.py` y `crecer.py` inicializan con el mismo init, así que el filtro les llega: un proyecto en 0.9 con su propio `ADR-001` no recibe el del kit. El borrado está probado en `scripts/test-init.sh` y `test-actualizar.sh` pasa con él; un test específico de un proyecto 0.9 con su propio `ADR-001` queda para #116. Los ADRs de proyectos instalados no llevan el ámbito.
8. **R-8 (enmienda de #128, 2026-10-15). Los datos de las retros y el bloque de salida de los subagentes también van en inglés.** Lo decidió @lautioliver en el chat. Aplica R-3 a lo que se persiste: la rama de retros pasa de `agentes/retros` a `agents/retros`, y se traducen las claves del frontmatter de las retros y las del bloque de salida de `docs/agents/subagent-contract.md`, junto con sus valores cerrados (tablas abajo). La prosa de los cuerpos de las retros sigue en el idioma de quien las escribe. Transición: `retro.sh` solo escribe en `agents/retros`; `retro.sh` y `signals.sh` leen las dos ramas, y los datos viejos no se reescriben ni se borran. `/improve-skills` normaliza al leer las claves y valores viejos con una sola tabla (`legacy-names.sh`), así una retro vieja y una nueva son el mismo grupo. `retro.sh` acepta las retros pendientes con formato viejo y las guarda con las nuevas. Cambiar esto después de `v1.0.0` es una ruptura (como R-2 y R-3).

## Alternativas descartadas

- **Un solo idioma (español).** Deja afuera a quien no lee español y no resuelve la duplicación entre `README.md` y `README.en.md`.
- **Un solo idioma (inglés).** Pierde a los equipos que trabajan en español, que son el público actual.
- **Directorios por idioma (`docs/en/`, `docs/es/`).** Rompe las rutas que los scripts, el mapa y los links dan por fijas, y separa cada archivo de su traducción, lo que facilita la desincronización.
- **Ramas o repos por idioma.** Duplica el mantenimiento de todo el kit.
- **Labels traducidos por idioma.** Los scripts y workflows tendrían que resolver dos vocabularios, y un proyecto no podría cambiar de idioma sin migrar labels.
- **Mensajes de scripts traducidos.** Multiplica el mantenimiento por poco valor: los lee quien opera el kit, y los modelos trabajan igual con inglés.
- **Dejar los nombres de archivos en español.** Los labels en inglés y las rutas en español mezclarían idiomas en los identificadores sin ganar nada.

## Consecuencias

- Se gana: un kit con un solo juego de identificadores y dos juegos de prosa, y una instalación que elige idioma sin tocar scripts.
- Cuesta: cada documento se mantiene dos veces, con el check de paridad como red. Los renombres rompen a los proyectos en 0.9.
- Tabla de renombres de labels (con `aliases` en `labels.yml`):

| 0.9 | Nuevo |
|---|---|
| `tipo:*` | `type:*` (los valores de tipo, `bug`, `docs`… se revisan en #114: los que ya son inglés quedan igual) |
| `area:*` | `area:*` (sin cambio) |
| `prioridad:critica`, `alta`, `media`, `baja` | `priority:critical`, `high`, `medium`, `low` |
| `estado:a-triar`, `necesita-info`, `bloqueado` | `status:triage`, `needs-info`, `blocked` |
| `logica-negocio` | `business-logic` |
| `breaking-change` | `breaking-change` (sin cambio) |

- Tabla de renombres de archivos (la completa se arma en el issue de `actualizar.py`; ejemplos):

| 0.9 | Nuevo |
|---|---|
| `scripts/agentes/` | `scripts/agents/` |
| `scripts/agentes/barandas.py` | scripts/agents/guardrails.py (a crear) |
| `docs/mapa-agentes.json` | docs/agents-map.json (a crear) |
| `preparar.sh` | `prepare.sh` |
| claves `cuando`, `revisar` | `when`, `review` |

- Hay que cambiar código, workflows y docs en los issues de la épica #111 (traducción, renombres, labels, init `--lang`, `actualizar.py`, check de paridad). Este ADR no renombra ni traduce nada.
- `docs/convencion-nombres-github.md` pasa a nombrar los labels en inglés cuando se haga el issue de labels.
- Cambiar R-2 o R-3 después de `v1.0.0` exigiría otra migración: se trata como ruptura y pide un ADR nuevo.
- Tabla de renombres de las retros y del bloque de salida de los subagentes (R-8). Las claves ya en inglés (`skill`, `issue`, `pr`, `area`, `skill_sha`, `ci`, `retro`) quedan igual:

| 0.9 | Nuevo |
|---|---|
| rama `agentes/retros`, `consolidado.md` | `agents/retros`, `consolidated.md` |
| dentro de `consolidated.md`: `consolidado-hasta`, `fecha` | `consolidated-until` (más `legacy-consolidated-until` para la rama 0.9), `date` |
| `.git/retros-pendientes/` | `.git/pending-retros/` |
| frontmatter: `modelo`, `rol`, `agente_sha`, `rutas`, `fecha`, `corrida` | `model`, `role`, `agent_sha`, `paths`, `date`, `run` |
| valores: `desconocido`, `sesion`, `orquestador`, `sin PR`, `sin issue`, `ninguna` | `unknown`, `session`, `orchestrator`, `no PR`, `no issue`, `none` |
| salida: `resultado`, `modelo`, `rol`, `autorevision`, `resumen`, `para el revisor`, `consultas`, `motivo`, `revision`, `retro` | `result`, `model`, `role`, `self-review`, `summary`, `for the reviewer`, `questions`, `reason`, `review`, `retro` |
| valores de `resultado`: `consulta`, `escalar`, `soltado`, `bloqueantes` | `question`, `escalate`, `dropped`, `blockers` |
| `ci:` `verde`, `rojo: <check>`, `sin PR`; `retro:` `pendiente: <archivo>`; `routing.py`: `motivo:` | `green`, `red: <check>`, `no PR`; `pending: <file>`; `reason:` |

## Enmienda 2026-12-22 (#456): el kit está solo en inglés

Aprobada por @lautioliver el 2026-12-21 en el grupo Barrilete de Orca (decisiones 1a y 2a, eventos e1238 y e1603). Reemplaza a R-1 y a la parte de `--lang` de R-6; las demás reglas siguen igual.

- **La prosa se publica solo en inglés.** Se borran los hermanos `X.es.md`, `llms.es.txt` y `labels.es.yml`, y las carpetas de agentes y formularios en español (`i18n`). Los proyectos que genera el kit están en inglés.
- **Única excepción: el README.** `README.md` y `README.es.md` siguen los dos, con los mismos encabezados y bloques de código. El init borra `README.es.md` del proyecto.
- **`check-docs.py`** falla en el kit si aparece otro archivo `.es.md`, `.es.txt` o `.es.yml`, y si el README en español falta o quedó atrás. Se van `parity` y `parity_ignore` del mapa. En un proyecto no mira sus archivos en español.
- **Se van `--lang` y el campo `language`.** El init conserva una rama para `--lang`, sin ofrecerla, porque los `update.py` y `grow.py` ya instalados (de v1.0.0 a v2.3.0) la buscan para pasarle el idioma: `en` no cambia nada, `es` sigue en inglés solo si lo corre un `update.py` (define `AGENT_KIT_DATE`), y cualquier otro caso corta antes de tocar un archivo.
- **R-6:** las descripciones de commits y los títulos de PR de los proyectos van en inglés, y se va el marcador `<COMMIT_LANG>`. Los del kit mismo también van en inglés desde esta enmienda (decidido por @lautioliver el 2026-12-22, en la segunda ronda del PR #457); la historia anterior queda en español.
- **Los proyectos ya generados con `"language": "es"` pasan a inglés al actualizar** (decidido por @lautioliver el 2026-12-22, en la segunda ronda del PR #457). `update.py` y `grow.py` siguen en vez de cortar: lo que el proyecto no tocó llega en inglés, lo que editó se fusiona y, si choca, queda como estaba con la versión nueva en `.agent-kit/pending/`. Con el `update.py` ya instalado también pasan; el `grow.py` ya instalado corta y pide correr antes `update.py`. Con `--version` de una versión que todavía tenía español, el proyecto sigue en español.

Por qué: cada documento se mantenía dos veces y los pares se desincronizaban (#306, #405). Se pierde lo que R-1 buscaba, que un equipo instale el kit en español.
