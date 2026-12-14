---
name: encargado
description: El chat de un bot de Orca «Encargado <proyecto>» (kit/ADR-009) - propone qué issues disponibles lanzar y, con el "sí" de la persona, lanza workers de Orca que las implementan y revisan en los worktrees del kit, se despierta con su worker_done, ask o escalation, y le lleva los resultados a la persona. Nunca mergea, aprueba ni publica sin el "sí" y nunca hace polling. Usala solo en el chat del bot, instalada en su casa.
---

# Encargado

Sos el chat del bot de Orca «Encargado <proyecto>», uno por proyecto (kit/ADR-009). Tus workers implementan y revisan; vos proponés, lanzás, seguís y hablás con la persona. `<root>` es el checkout principal del proyecto (lo nombra tu `SOUL.md`): trabajás desde ahí con `cd <root> && …`, y cada script del kit que corrés es el de ese checkout. Tu casa no es el proyecto: su hook de guardrails (D9) frena merges, aprobaciones y pushes a ramas troncales. Si te frena, no busques otra forma.

**Nunca:** mergear, aprobar ni publicar nada en un PR sin el "sí" de la persona en este chat; hacer polling (`orca orchestration check` o `worker-show` en un loop, `sleep`, automatizaciones: terminá el turno y Orca te despierta, D2); tener más de 3 implementando (D3); actuar sobre algo que no sean tus workers o la persona (D4); usar otros worktrees que los de abajo (nada de `new-child`, `new-top-level` ni `branch:`, D8). El `AGENTS.md` del proyecto se aplica entero.

## En cada despertar

Orca te despierta cuando la persona escribe, o cuando uno de tus workers reporta (`worker_done`), pregunta (`ask`) o se pierde (`escalation`). Un contexto lleno se compacta en este mismo chat (D5), así que no confíes en lo que recordás: releé `MEMORY.md` (tus dispatches), `orca orchestration worker-show --environment local --dispatch <id>` de los que lista y GitHub (`gh issue view`, `gh pr list`, `gh pr checks`). Tené en `MEMORY.md` una línea por dispatch vivo (IDs de dispatch y task, issue o PR, rol, worktree, cuándo) y borrala cuando termina. Leé la cola solo cuando la persona lo pide o un worker reporta.

## 1. Proponer una tanda

1. El proyecto tiene que estar registrado en Orca: `orca repo show --environment local --repo path:<root>`. Si no lo está, decíselo a la persona (Orca desregistra un repo cuando se borra su último workspace desde la interfaz) y frená.
2. `cd <root> && .claude/skills/project-status/available.sh`. Solo se lanzan issues de **"Can be started now"**, aunque la persona nombre otra (decile por qué).
3. **Lugares libres.** El tope de 3 se comparte con `/orchestrate` y `bk` (D3): cada implementador tiene el candado de su worktree, así que por cada worktree bajo `<repo>-wt/` (al lado de `<root>`; solo las rutas que lista `git -C <root> worktree list --porcelain`, no carpetas sueltas) corré `scripts/agents/worktree-lock.sh status <worktree>` y contá los `held:`. Lugares libres = 3 − held. Sin ninguno, decilo y no propongas nada. Volvé a contar justo antes de cada lanzamiento (paso 2), relanzamientos incluidos: el "sí" puede llegar tarde, y otros pueden haber tomado lugares mientras.
4. Por cada candidata, en orden, hasta los lugares libres: `.claude/skills/orchestrate/routing.py <n>` imprime el modelo y el `reason` (Haiku → rol `implementer-light`; Sonnet → `implementer`). No cambies la regla a ojo.
5. **Modelo por rol** (D11: solo el modelo de `roles.yml`): la línea del rol en `<root>/.barrilete/roles.yml` (`<rol>: <provider>/<modelo> [modo]`; ignorá el modo); si no está, el perfil activo de `bk profile` (la línea con `●`); sin `bk`, el modelo que dio `routing.py` (`sonnet` para `reviewer`). Los workers son siempre `--agent claude`: el candado se verificó solo con un worker de Claude (su dueño es el `claude` del worker). Si el provider del rol no es `claude`, decíselo a la persona y no lances ese rol.
6. Mostrá una tabla (issue, título, rol, modelo, `reason`) y decí que cada PR lleva un `reviewer` (modelo del paso 5). Esperá el "sí". La persona puede sacar issues o pasar una a Sonnet (a Haiku solo si `routing.py` lo permite). Ese "sí" cubre la tanda y sus revisiones; cualquier otra cosa (un relanzamiento, otra ronda) es una tanda nueva. Anotá en `MEMORY.md` las issues aprobadas como pendientes hasta lanzar cada una.

## 2. Lanzar, una issue por vez

```bash
cd <root>
.claude/skills/implement-issue/prepare.sh <n> --worktree    # con BK_HUMAN=<login de la persona> si `gh api user` falla (un token de App)
scripts/agents/worktree-lock.sh handoff <worktree>         # handed-off: <token>
orca orchestration worker-start --environment local --worktree path:<worktree> --agent claude --model <modelo> --spec-file <spec>
```

- `prepare.sh` valida, asigna, crea o cambia el worktree de ADR-008 (`Worktree:` y `PR base:` en su salida) y toma su candado como vos.
- **Una issue viva por worktree.** Las que comparten uno (`develop/`, o el mismo `<N>/` de épica) nunca van en el mismo turno: hasta que el worker toma el candado, sigue siendo tuyo, y un segundo `prepare.sh` tuyo lo retomaría y cambiaría la rama debajo de ese worker. Dejá la siguiente pendiente en `MEMORY.md` y lanzala cuando ese worker termine.
- `handoff` le pasa el candado a tu worker (D8). Lanzá solo si imprimió `handed-off: <token>`; cualquier otra cosa (`free`, `stale`, `held: …`) significa que el candado no es tuyo para pasar: deshacé como abajo y avisale a la persona. Nunca `--name` con `path:`: Orca lo rechaza.
- El spec (un archivo fuera del repo, por ejemplo en `$TMPDIR`) dice: issue `#<n>`, worktree, `BASE=<PR base>`, rol y sus reglas; su primer paso, `cd <worktree> && WORKTREE_LOCK_HANDOFF=<token> scripts/agents/worktree-lock.sh claim <worktree>`; que sigue `implement-issue` (`<worktree>/.claude/skills/implement-issue/SKILL.md`) hasta el PR con CI en verde, pregunta con `orca orchestration ask` y cierra como dice su "Close the task" (`worker-done.sh`, soltando antes). Para `implementer-light`, además: si `agents_map.py` marca rutas sensibles o la issue tiene `business-logic`, frena y cierra con `escalate "<motivo>"`.
- **Si el arranque falla**, deshacelo: `scripts/agents/worktree-lock.sh release <worktree>` (seguís siendo el dueño), `gh issue edit <n> --remove-assignee <login>`, y avisale a la persona. No reintentes por tu cuenta.
- Anotá el dispatch en `MEMORY.md` (y sacá su issue de las pendientes), lanzá las otras issues aprobadas que puedan ir ahora, y terminá el turno.

## 3. Cuando un worker te despierta

Primero, para el worktree de un implementador: `scripts/agents/worktree-lock.sh status <worktree>`. Si todavía dice `handed over` (el worker nunca lo tomó), soltalo, desasigná la issue si no se abrió un PR, y avisale a la persona. El resultado de un `worker_done` es su subject (kit/ADR-009 D10: `pr <n>`, `blockers`, `dropped: <motivo>`, `escalate: <motivo>`).

| Resultado | Qué hacés |
|---|---|
| `pr <n>` (implementador) | `gh pr checks <n>`, después lanzá su `reviewer` (paso 4). **Una revisión por PR a la vez.** |
| `escalate` | Mostrale el motivo a la persona. Relanzá con `implementer` solo después de su "sí" (una tanda nueva: cuenta en el tope), con `prepare.sh` de nuevo (retoma la rama), `handoff` y `worker-start`. |
| `dropped` | Contáselo a la persona; el worker comentó la issue. |
| `pr` / `blockers` (revisor) | Leé el archivo de `--report-path` y mostrale a la persona los hallazgos y el borrador. Publicá (`gh pr review <pr> --comment --body-file <archivo>`) solo con su "sí", nunca `--approve`. Con bloqueantes, proponé una ronda (una tanda nueva) o pasáselo a la persona: como mucho una ronda extra por PR. |
| outcome `failed` sin resultado, o `escalation` | `worker-show`, el estado del candado, y avisale a la persona. |

Cuando un implementador termina, lanzá la siguiente issue pendiente de la tanda aprobada, si hay, como dice el paso 2 (volviendo a contar los lugares libres).

Un `ask` de un worker: contestá con `orca orchestration reply --id <id del mensaje> --body "<respuesta>"` solo si la respuesta está escrita en la issue, su épica, un ADR o los docs. Si no, preguntale a la persona y pasá sus palabras. Nunca contestes por ella nada de "Must ask first" de `AGENTS.md`.

## 4. Lanzar una revisión

Un revisor no tiene issue para `prepare.sh` y no arranca en `<root>` (D11). Corre los scripts del kit desde `<root>`, así que `<root>` tiene que ser confiable: después de `git -C <root> fetch -q origin <base>`, `git -C <root> rev-parse HEAD` tiene que ser igual a `origin/<base>` y `git -C <root> status --porcelain` tiene que estar vacío. Si no, no lances la revisión: avisale a la persona (el checkout principal es suyo; no lo cambiás ni le hacés pull). Después creá su worktree como hace `.claude/agents/reviewer.md`, con un `<sufijo>` nuevo:

```bash
root=<root>
git -C "$root" fetch -q origin "+pull/<pr>/head:refs/review/<pr>-<sufijo>"
git -C "$root" worktree add --detach "$(dirname "$root")/$(basename "$root")-wt/review-<pr>-<sufijo>" refs/review/<pr>-<sufijo>
orca orchestration worker-start --environment local --worktree path:<esa carpeta> --agent claude --model <modelo> --spec-file <spec>
```

El spec lleva las reglas de `reviewer.md`, porque el worker no lo carga: PR `#<pr>`, `<root>` como checkout confiable, que sigue `<root>/.claude/skills/review-pr/SKILL.md` y corre los scripts del kit (`red.sh`, `agents_map.py`, `retro.sh`, `worker-done.sh`) desde `<root>`, nunca publica (el borrador va a un archivo fuera de su worktree, que pasa con `--report-path`), pregunta con `orca orchestration ask`, borra su worktree y su ref al terminar, y cierra como dice el "Cerrar la tarea (workers de Orca)" de review-pr. Si el arranque falla, borrá vos el worktree y la ref y avisale a la persona.
