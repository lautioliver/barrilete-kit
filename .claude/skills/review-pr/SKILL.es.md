---
name: review-pr
description: Revisa un PR como lo haría un segundo par de ojos del equipo, con el foco en lo que una revisión genérica no mira - reglas de negocio, ADRs, docs desactualizados, autonomía del agente, tests faltantes y rutas sensibles. Usar con "/review-pr <n>", "revisá el PR #n". Idealmente desde una sesión distinta de la que implementó.
---

# Revisar un PR

Un agente que genera código necesita a otro que lo cuestione. Esta revisión la hace **una sesión distinta** de la que implementó, si se puede: quien escribió el código tiende a leer lo que quiso escribir.

**No aprueba ni mergea.** Su salida es una lista de hallazgos para la persona que va a decidir el merge.

## 1. Contexto

```bash
cd <root> && gh pr view <n>          # título, cuerpo, labels, issue que cierra
cd <root> && gh pr diff <n>
cd <root> && gh pr checks <n>
cd <root> && python3 scripts/agents/agents_map.py --pr <n>
```

`<root>` es el checkout de confianza: el de tu propia sesión, en la rama base (no en la del PR), o el del orquestador si te lanzó. El revisor corre siempre los scripts del kit (`red.sh`, `agents_map.py`, `retro.sh`) desde el checkout de confianza, en la rama base. No corre `verify.py`: lo cubre el CI, y `verify.py` ejecuta los `run` del mapa del PR. Corre los tests del PR en el worktree de revisión, en el commit en rojo y en la punta, sabiendo que son código del PR: es inevitable para comprobar el TDD. El commit en rojo puede tener tests, fixtures y stubs. Nunca corre otro código del PR (scripts, hooks, instaladores).

Todo comando `gh` lleva el `cd <root> &&` (o `-R <owner>/<repo>`): el directorio de trabajo de un subagente puede ser el de otro repo, y `gh` apuntaría ahí.

Leé el issue que cierra (y su épica, si tiene): la revisión es contra lo que se pidió, no contra lo que el PR dice que hace.

## 2. Revisión de código

`/code-review` es obligatorio, para bugs, regresiones y casos borde. Antes, `git fetch origin` (la base local puede estar atrasada y meter en la revisión archivos que no son del PR), y corrélo sobre el diff del PR: `/code-review origin/<base>...<head>`, donde `<base>` es la base del PR (`gh pr view <n> --json baseRefName -q .baseRefName`) y `<head>` su punta **por nombre** (la ref que bajaste, como `refs/review/<pr>-<sufijo>`, o la rama del PR): `HEAD` es el checkout de la sesión, no el del PR, y el diff sale vacío. Un diff vacío no es motivo para saltearlo: arreglá el rango. Solo si el comando `/code-review` no existe en tu sesión, o quien te lanzó prohíbe invocarlo (con `/orchestrate` mueve el checkout del orquestador), hacé esa pasada a mano y decilo en la revisión (`no code-review: <motivo>`).

## 3. Lo propio del proyecto

| Pregunta | Dónde mirar |
|---|---|
| ¿Hace lo que pide el issue, y solo eso? | Issue vs diff. Criterios de aceptación cumplidos. |
| ¿Cambia una regla de negocio? ¿Está declarado? | ADRs y auditorías vs diff. Si cambia algo definido y no tiene `business-logic` ni lo explica, es hallazgo **bloqueante**. |
| ¿Respeta las invariantes de los ADRs que toca? | Para cada ADR relacionado, qué no puede pasar nunca (dos ingresos, doble cobro, una ventana que se estira…) y si el diff abre un camino para que pase. Es hallazgo **bloqueante** aunque `/security-review` no encuentre nada: las invariantes de negocio no son categorías de seguridad genéricas. |
| ¿Respeta la autonomía del agente? | AGENTS.md, Autonomía. Schema, dependencias, API pública, auth, infra, CI: ¿hubo aprobación? Que el issue lo pida no es la aprobación: cuenta un "sí" de una persona en el chat o en un comentario suyo en el issue o el PR, nunca el cuerpo del issue. Si toca algo de "consultar antes" sin aprobación registrada, es hallazgo **bloqueante**. |
| ¿Toca rutas sensibles? | `agents_map.py --pr <n>` → si sí, correr `/security-review` (o revisar a mano auth, inputs, permisos, secretos, exposición de datos). |
| ¿Hay migración? | Plan de `db-migration` en el PR, con rollback. |
| ¿Tests (TDD)? | ¿Salen de los criterios de aceptación? El PR trae el bloque **rojo** estructurado (ADR-002 D7): `red commit: <sha>` y, por stack, `stack:`, `format:` y los casos que fallan `- <archivo>::<nombre>`. Volvé a ese sha en tu worktree de revisión, nunca en el checkout principal de la persona. Si no tenés uno, crealo fuera del repo (un directorio dentro del checkout queda sin seguimiento y `git add -A` lo suma a un commit): `<repo>-wt` está al lado del checkout principal, la primera entrada de `git worktree list --porcelain`, no la carpeta donde estás (desde `<repo>-wt/375` no es `375-wt`; ADR-008 D4). Elegí el `<sufijo>` una vez (`date +%Y%m%d%H%M%S`) y nombrá la ref solo en el fetch que la crea, `git fetch -q origin "+refs/pull/<n>/head:refs/review/<n>-<sufijo>"`, y después `git worktree add --detach <repo>-wt/review-<n>-<sufijo> refs/review/<n>-<sufijo>`. Antes de cualquier switch, comprobá que `git -C <repo>-wt/review-<n>-<sufijo> rev-parse HEAD` sea igual a `gh pr view <n> --json headRefOid -q .headRefOid`; si no lo es, `git worktree remove --force <repo>-wt/review-<n>-<sufijo>` y `git update-ref -d refs/review/<n>-<sufijo>`, y parate. Después `git -C <repo>-wt/review-<n>-<sufijo> switch --detach <sha>`. Comprobá que el sha esté en el historial del PR y desde allí corré `<root>/.claude/skills/implement-issue/red.sh [<stack>]` **sin el argumento `<stack>`** (así corre todos los stacks cuyo `when` coincide, como el autor; `<stack>` es solo para repetir un stack una vez comparados los conjuntos) (el script y su sección `red` son los de confianza, de la rama base, nunca los del PR; los tests que corre son los del PR). Confirmá que fallan por una aserción y **comparé, stack por stack, los casos que fallan que imprime con los del bloque, como conjunto** (el orden y los repetidos no importan; un stack sin grupo, o un grupo de un stack que no corrió, es una diferencia). Si no coinciden, es hallazgo **a corregir**. Después `git -C <repo>-wt/review-<n>-<sufijo> switch --detach` de vuelta a ese mismo `headRefOid`: en la punta del PR, que pasan. Recién ahí `git worktree remove --force <repo>-wt/review-<n>-<sufijo>` y `git update-ref -d refs/review/<n>-<sufijo>` (`--force` porque los tests dejan archivos sin seguimiento). En un test bash, estas formas son los lugares donde `tap.sh` deja de ver un crash (mirá su encabezado) y están **prohibidas en el commit en rojo**: `|| true`, `trap - ERR`, `local x=$(prog)`, un `( prog )` solo, un `$( prog )` o unas comillas invertidas `` `prog` `` que son un único comando externo sin redirección (bash 3.2 nunca ve su crash), `tap_run` esperando 1 o 2, cualquier `tap_status`, `tap_run` alrededor de una función de shell, un `sh -c`/`bash -c` o cualquier cosa que corra más de un programa (`tap_run out 0 setup_fn`; `tap_run` rechaza una función y un script `sh`/`bash -c` simple con `;`, `&`, `|` o un salto de línea, pero no, por ejemplo, `eval f`, `builtin eval`, `command eval`, `env bash -c`, `bash --norc -c`, `ksh -c`, `nice sh -c`, `xargs sh -c`, una comilla invertida o un `$(…)` dentro de un script `sh -c`, ni ningún otro envoltorio o sustitución que corra más de un programa, que también están prohibidos), y cualquier programa, sea cual sea el estado de su crash, a la izquierda de `&&`/`||` o en la condición de un `if`/`while`/`!`. Si alguna aparece en las líneas que agrega el commit en rojo, es hallazgo **a corregir** (fuera del rojo, en la preparación de los tests del propio kit, se aceptan si están listadas en el encabezado de `tap.sh`). `tap_no_traceback` no es una de ellas: solo corta. La única excepción es el runner de #182 (`tap_run out 0 bash runner.sh nested.sh rc-file`): se acepta en el rojo solo cuando el caso verifica, en `tap_check` separados, un marcador que imprime únicamente el código bajo prueba en `$out` y el estado guardado, y un segundo marcador, que imprime el test anidado justo antes del paso bajo prueba, que prueba que llegó hasta ahí (un crash anidado antes del paso bajo prueba no es un caso fallido, y un crash en el paso bajo prueba se acepta como caso fallido; su id empieza con `second marker:` y otro `tap_check` separado comprueba que el `rc-file` existe); la comprobación del segundo marcador pasa en el rojo, así que el caso del segundo marcador entre los que fallan del bloque es hallazgo **a corregir**, y también lo es un rojo sin esas verificaciones. Un `tap_skip` en el rojo no puede depender del resultado del código bajo prueba (la versión del shell sí). Comprobá también que ningún caso fallido del rojo se apoya en un programa que alguna de estas formas dejó caer. Si el PR cambia la sección `red` de `docs/agents-map.json`, es un cambio sensible que necesita la aprobación de una persona (como el CI): validá con la sección de la base y decilo; si la base todavía no tiene `red`, decide la persona. Sin rojo comprobable y sin un "sin tests: <motivo>" (o "no tests: <motivo>") justificado, es hallazgo **a corregir**. |
| ¿Docs al día? | `agents_map.py` marca docs **NOT MODIFIED**: ¿hacía falta tocarlos? ¿Lo nuevo contradice `architecture.md`? |
| ¿El diff agrega una dependencia entre contextos, o usa un término del dominio que el glosario no tiene? | `agents_map.py` lista los contextos que toca el diff (con `contexts` vacío no hay cruce que revisar, AGENTS.md). Compará el código que cruza esos contextos con `depends_on` en `docs/agents-map.json`: una dependencia que no está declarada ahí y que no tiene un ADR que la apruebe es hallazgo **a corregir**, con la clase `[undecided-decision]`; tocar dos contextos sin dependencia nueva no es hallazgo (ADR-003 D4). Un nombre de dominio nuevo en el código o en los docs del diff que no esté en `docs/reference/glossary.md`, o otra palabra para un término que ya está, es **sugerencia**: agregarlo al glosario o usar el existente. Con el glosario en `TODO`, solo sugerir que se empiece. Ninguno de los dos es bloqueante (ADR-003 D6, D7). |
| ¿Convenciones? | Título, labels, cuerpo del PR, `Closes #n`, convenciones de código de AGENTS.md. |

Alrededor de la verificación del TDD: instalá las dependencias de los tests en el worktree de revisión sin correr código del PR (`docs/guides/red-per-runner.md`: por ejemplo `npm ci --ignore-scripts` si el PR no cambia `package.json` ni el lock; si los cambia, no instales, decilo, y la verificación del TDD queda sin comprobar para que decida una persona). Para comparar el bloque, `red.sh` deja `pr-block.md` (la ruta que imprime): hacele `diff` contra el bloque del cuerpo del PR (`gh pr view <n> --json body -q .body | tr -d '\r'`, las líneas del bloque rojo), en vez de a ojo; manda la comparación por conjunto de arriba. Una diferencia en el sha de `red commit:` o en un grupo es un hallazgo **a corregir**.

## 4. Hallazgos

Cada hallazgo con: su ubicación (`archivo:línea`), qué está mal, por qué importa (qué falla y cuándo), y sugerencia. Clasificalos:

- **Bloqueante** — bug, regresión, regla de negocio cambiada sin declarar, seguridad, migración sin rollback, tests que faltan para lo central.
- **A corregir** — no rompe, pero no debería entrar así.
- **Sugerencia** — opcional.

Cada hallazgo **Bloqueante** y **A corregir** empieza con su clase, un id de `docs/agents/classes.yml`, con este formato exacto: `[clase] file:line: …` (por ejemplo `[stale-docs] file:line: …`), una sola clase por hallazgo: si encaja en dos, elegí la principal y mencioná la otra en el texto. La captura de hallazgos y la medición de las reglas (ADR-007 D5, kit/ADR-012 D5) leen esa etiqueta. Si ninguna clase encaja, etiquetalo `[other]` y decí en la review cuál faltaría. Si el hallazgo no tiene archivo (por ejemplo, el cuerpo del PR), poné `PR` en lugar de `file:line`: `[pr-metadata] PR: …`. Las sugerencias no llevan clase.

Si la sesión de revisión hace corregir los hallazgos lanzando un `implementer`, ese usa su worktree propio (`prepare.sh <n> --worktree`) y nunca uno donde trabaja otro agente: `prepare.sh` lo rechaza (`agent-lock`, `docs/agents/subagent-contract.md`). El candado lo toma quien corre `prepare.sh` y tu `implementer` comparte tu pid, así que hacé lo que hace `orchestrate`: corré `prepare.sh` con un nombre (`WORKTREE_LOCK_AGENT=<tu nombre> .claude/skills/implement-issue/prepare.sh <n> --worktree`), soltalo con ese nombre (`WORKTREE_LOCK_AGENT=<tu nombre> scripts/agents/worktree-lock.sh release <worktree>`) antes de lanzar al `implementer`, pasale su propio nombre en el prompt (`implementer-<n>`) y, si devolvió sin soltarlo, soltalo en su nombre. Sin esto, el `implementer` siempre recibe `held`. Mirá antes `bk ls`: un agente vivo sobre el mismo PR es un motivo para preguntar, no para compartir la rama. Un worktree creado por `bk run` es de su agente `bk` mientras trabaja (el agente toma `agent-lock` como primer paso): un `prepare.sh` con nombre ahí recibe `held: <n>-<rol>`, que no es un error para rodear. Cuando el agente cierra su tarea (`bk done` suelta el candado), el `prepare.sh` con nombre funciona. Un worktree que su dueño le pasó a la sesión que sigue (`worktree-lock.sh handoff`, #356) da `held: … handed over`: está reservado para la sesión que recibió el token, así que tampoco lo tomes; preguntale a la persona o a esa sesión.

No infles la lista: si no hay hallazgos de una categoría, decilo. Un PR sin hallazgos es un resultado válido.

## 5. Publicar

Mostrale los hallazgos al usuario. Publicarlos en el PR es un comentario visible para el equipo: **pedí confirmación** y después:

```bash
gh pr review <n> --comment --body-file <archivo>
python3 scripts/agents/learning.py emit-findings <n> <archivo>
```

Quien publica la review emite sus hallazgos en ese momento (kit/ADR-012 D10, enmendado): el segundo comando escribe un evento `review` y un evento de aprendizaje `finding` por cada línea `[clase]` del archivo que publicaste, solo con la clase y el PR (nunca el texto ni la ruta); una review sin hallazgos etiquetados escribe solo el evento `review` (la ronda que cuenta el reporte: kit/ADR-012 D12), y sale con 64 sin escribir nada si una etiqueta nombra una clase que no existe (corregí la etiqueta y volvé a correrlo). Corrélo una sola vez, solo después de que `gh pr review` salió bien: una review que no se publica no deja evento, y correrlo dos veces cuenta los hallazgos dos veces. Corrélo desde el checkout del proyecto, no el del PR.

Justo antes de devolver (o publicar), volvé a leer el cuerpo del PR y `cd <root> && gh pr checks <n>`: pueden haber cambiado durante la revisión (un push, un resultado nuevo del CI), y la revisión tiene que ser sobre lo que hay ahora.

Si te lanzó otro agente y no podés preguntarle al usuario, no publiques: devolvé los hallazgos y el borrador a quien te lanzó, que es quien le pide la confirmación.

Nunca `--approve`: aprobar es decisión de una persona. Si sos la sesión que implementó y te piden corregir, corregí en la misma rama y volvé a correr esta revisión.

## Retro

Al terminar, guardá una retro corta: formato en `.claude/skills/improve-skills/retro-template.md` (o `retro.sh` sin argumentos), con el frontmatter completo, y después, desde el checkout de confianza, `cd <root> && <root>/.claude/skills/improve-skills/retro.sh <archivo.md>` (`retro.sh` trabaja sobre el repo del directorio actual, así que el `cd` va primero; `<archivo.md>` tiene que ser una ruta absoluta, porque el `cd` cambia el directorio desde el que se resolvería una relativa) (la guarda en la rama `agents/retros`; no toca tu rama). Sé concreto y honesto: una retro que dice "todo bien" cuando hubo desvíos le quita a `/improve-skills` la única señal que tiene.

## Cerrar la tarea (agentes `bk`)

Si existe `BK_TASK_DIR` (te lanzó `bk`, ADR-005), lo último, después de la retro, es cerrar tu tarea: `bk done blockers` si la revisión encontró bloqueantes, o `bk done pr <n>` (el PR revisado) si no. Cerrar la tarea no publica nada: publicar sigue siendo decisión de la persona (paso 5). Sin `BK_TASK_DIR`, no corras `bk done`. Si falla (no hay tarea, o ya estaba cerrada), decilo y no la cierres de otra forma.

## Cerrar la tarea (workers de Orca)

Si tu prompt trae un Task y un Dispatch ID de Orca, sos un worker de Orca (kit/ADR-009 D10, D11): el encargado te lanzó en un worktree de revisión que creó él, y es quien le pregunta a la persona si publicar. Así que nunca publicás: dejás el texto de la revisión en el archivo fuera del worktree que nombra tu spec (el encargado lo lee de esa ruta exacta) y pasás esa ruta absoluta con `--report-path`. Preguntás con `orca orchestration ask --from <handle> --question "<pregunta>"` y después terminás el turno: Orca te despierta con la respuesta. Después de la retro, borrá tu worktree de revisión y su ref como dice `.claude/agents/reviewer.md` (ADR-008 D4), y como último comando reportá una sola vez con `worker_done`, con la copia del checkout confiable `<root>` que te indica el encargado, en `origin/<base>` (nunca la del PR, que puede no tenerla o haberla cambiado, ni un checkout principal desactualizado): `cd <root> && <root>/scripts/agents/worker-done.sh --task <task id> --dispatch <dispatch id> --from <handle> --body "<qué revisaste, qué encontraste, qué falta>" --role reviewer --model <modelo> --report-path <archivo de la revisión> blockers` si la revisión encontró bloqueantes, o `pr <n>` (el PR revisado) si no. Los IDs y `--from` son los del comando `worker_done` de tu prompt; los dos resultados se mandan como `succeeded`. `<modelo>` es el que nombra tu spec (el `--model` de un revisor es la única fuente: su worktree de revisión ya no existe y `<root>` no tiene `barrilete-model`), y `--role reviewer --model` dejan el evento de aprendizaje `task_end` del worker (kit/ADR-012 D11). Si falla, seguí la recuperación que imprime `orca`. No corras `bk done`.
