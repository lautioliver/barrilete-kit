# Evento de aprendizaje (v1)

Lo que un proyecto registra para medir si sus reglas sirven (ADR-007 D5). Las decisiones están en el [ADR-007](../decisions/kit/ADR-007-per-project-learning.md); esta página es cómo las lleva a cabo el kit. El código es `scripts/agents/learning.py`.

## Dónde va

`.barrilete/learning.json` del checkout principal elige el store (ADR-007 D2), también desde un worktree: una copia vieja en un worktree no abre un segundo store. `init`, `install` y `update` lo traen con `local`:

```json
{"store": "local"}
```

| store | dónde | sale de la máquina |
|---|---|---|
| `local` (también sin el archivo) | `.barrilete/learning/events.jsonl` del checkout principal, también desde un worktree. La carpeta trae su propio `.gitignore` y el `.gitignore` de la raíz también la ignora. | no |
| `branch` | la rama de datos `agents/learning`: cada escritura es un commit de plumbing en la rama local, sin tocar la rama de trabajo, el índice ni el árbol. `learning.py push` la sube y junta las líneas si el remoto avanzó. | solo con `push` |

`agents/learning` se escribe sin PR y solo con `learning.py`, como `agents/retros` con `retro.sh`. En un repo público sus datos son públicos.

## El evento

Una línea JSON por evento, solo con los campos de la tabla del ADR-007 D3. Obligatorios: `v`, `ts`, `project`, `kind`, `model` y `harness`.

| campo | forma |
|---|---|
| `v` | `1` |
| `ts` | `AAAA-MM-DDTHH:MM:SS[.ffffff]Z` (UTC) |
| `project` | el nombre del repo (el de `origin`, o si no la carpeta del checkout principal; lo que no es letra, número, `.`, `_` o `-` queda como `-`) |
| `task_id` | el id del ADR-005 (`244-implementer`) o un id de tarea de Orca (`task_36acabee2e54`) |
| `pr` | un número positivo |
| `provider`, `harness`, `area`, `role`, `class`, `rule_id`, `outcome` | slug: minúsculas, números y guiones |
| `model` | un id de modelo sin espacios (`claude-sonnet-5-5`, `openai/gpt-4o`) |
| `kind` | `check_run`, `task_end`, `deviation`, `finding` o `review` |
| `evidence_ref` | una ruta local (`[A-Za-z0-9._~/-]`, hasta 300), o solo una de estas URLs de `https://github.com/<owner>/<repo>/`: `pull/<n>` o `issues/<n>` (con `#issuecomment-<n>` o `#discussion_r<n>` opcional), `blob/<sha>/<ruta>` (con `#L<n>` o `#L<n>-L<m>` opcional; la ruta en esa clase, sin `..`, hasta 300) y `commit/<sha>`. `<sha>` son de 7 a 40 dígitos hexadecimales en minúscula; `<owner>` tiene hasta 39 letras, números o `-`, sin empezar con `-`; `<repo>` tiene hasta 100 de `[A-Za-z0-9._-]`, nunca solo puntos. Cualquier otra URL se rechaza: `push` publica el store, y en las otras viaja un webhook o un token (ADR-007 D3). Nunca la evidencia misma |
| `rules_ref` | `<12 hex>.<12 hex>` (abajo) |

- `class`: en `finding`, un id de `classes.yml`; en `deviation`, el tipo del desvío como slug (`guardrail-block`, `user-correction`…), que D5 conecta con una clase por la lista `deviations` de `classes.yml` (ADR-007 D3 y D5). El validador solo revisa que sea un slug.
- `outcome`: `pass`, `fail` o `skipped` en `check_run`; `completed`, `failed`, `incomplete` o `cancelled` en `task_end`; no va en `deviation`, `finding` ni `review`.
- Un campo que no está en la tabla, o uno con texto libre, hace inválido el evento y no se escribe nada. El error nombra el campo, nunca su valor.
- `model` sale de `BK_MODEL` (o, si no está, de `BARRILETE_MODEL`, que exporta `bk`, o, sin ninguna, del archivo `barrilete-model` en el git dir del worktree donde corre, que un worker de Orca escribe como primer paso: ninguna variable llega a sus hooks ni a sus shells siguientes, kit/ADR-012 D11); `harness`, de `BK_HARNESS` (o, si no está o está vacío, `claude-code` con `CLAUDECODE=1`; uno no vacío e inválido es `unknown`); `provider`, de `BK_PROVIDER` (o `BARRILETE_PROVIDER`). Sin un modelo o un harness conocidos el evento dice `unknown`: el emisor nunca adivina.
- Las líneas v0 de #323 (el `check_run` de `verify.py` antes del v1, con `check` y `branch`) no se migran: `validate` las cuenta aparte como heredadas y no las marca rotas, siempre que tengan exactamente esa forma. Su `branch` tiene los caracteres de un nombre de rama (letras, también `ñ`, números, `.`, `_`, `/`, `@`, `+`, `#` y `-`, sin `..`), como lo escribía v0; su `task_id`, el del ADR-005.
- Con `BK_TASK_DIR` (un agente `bk`, ADR-005) lleva además `task_id`, `role` y `pr` cuando `task.json` los tiene, y `rules_ref`. Un worker de Orca no tiene `task.json`: su `task_end` lleva el `task_id` de Orca, su `role` y el `rules_ref` de ese rol (lo calcula `learning.py emit task_end task_id=… role=…`; nunca se da a mano), y `emit` acepta `task_id` solo en ese evento.

### rules_ref

`<primeros 12 del SHA de rules.lock>.<primeros 12 del sha256 de las secciones generadas>`: el bloque de reglas de `AGENTS.md` y el de `.claude/agents/<rol>.md`. Si no se volvió a correr `sync-rules`, cambia la segunda mitad y la medición sabe qué versión tenía el agente. Sin `rules.lock` no va.

## Quién escribe

| kind | quién | cuándo |
|---|---|---|
| `check_run` | `verify.py` | cada check de regla de `.barrilete/checks.json` que corre |
| `task_end` | `task_events.py` | el `Stop` que sigue a `bk done`, cuando `task.json` ya es terminal; uno por tarea |
| `task_end` (worker de Orca) | `worker-done.sh` (`--role`, `--model`) | justo antes de su `worker_done`, con `completed` (`pr`, `blockers`; `pr <n>` lleva además el `pr`, que es como el reporte une los hallazgos y las reviews del PR con el modelo, el harness y el rol del implementer) o `failed` (`dropped`, `escalate`); uno por tarea (kit/ADR-012 D11) |
| `deviation` (`class=guardrail-block`) | `guardrails.py` | cada comando que frena, en Claude Code, Codex, Copilot, Cursor y pi; el registro del hook de cada herramienta pone `BK_HARNESS` (`codex`, `copilot`, `cursor`; pi desde `guardrails.ts`) si no está definida. Va al store del repo de la carpeta de trabajo de la sesión (el `cwd` que recibe el hook, no un `cd` dentro del comando); fuera de un repo (la casa de un bot de Orca, kit/ADR-009 D9), al del checkout del que es ese `guardrails.py`. Nunca cambia lo que responde el hook: si el evento no se puede escribir, frena igual |
| `finding` | quien publica una review: el encargado con el «sí» de la persona, el bot reviewer de la sala o una sesión de `review-pr` (kit/ADR-012 D10, enmendado), con `learning.py emit-findings <pr> <archivo de la review>` | justo después de que `gh pr review` sale bien; un evento por línea `[clase]` de la review, solo con `class` y `pr`; ninguno si la review no tiene hallazgos etiquetados o no se publica |
| `review` | el mismo comando, en la misma llamada | uno por review publicada, solo con `pr`, tenga o no hallazgos etiquetados: es la ronda que cuenta el reporte por celda (kit/ADR-012 D12). Se escribe primero; con una etiqueta inválida no se escribe nada |
| `deviation` (el resto) | nadie por ahora: los desvíos de transcripts se dejan hasta que una regla los necesite (kit/ADR-012 D11) | — |

Escribir nunca frena el trabajo: si el evento no se puede escribir, `verify.py` y el hook siguen.

## Comandos

```bash
python3 scripts/agents/learning.py validate .barrilete/learning/events.jsonl   # 3 y la línea de cada evento roto; cuenta aparte las v0 heredadas
python3 scripts/agents/learning.py emit check_run rule_id=pr-metadata outcome=pass   # solo ts, pr, area, role, class, rule_id, outcome y evidence_ref (en una tarea bk no role ni pr, que vienen de task.json); 64 con cualquier otro
python3 scripts/agents/learning.py report [--html <archivo>] [--by role]     # el efecto de cada regla por celda (abajo)
python3 scripts/agents/learning.py emit-findings 12 review.md                  # un finding por línea [clase] de una review publicada; 64 y no escribe nada con una clase que no está en classes.yml
python3 scripts/agents/learning.py push                                        # solo store branch; 1 si git lo rechaza (con el motivo de git), 3 con un learning.json inválido
python3 scripts/agents/learning.py rules-ref implementer
```

## Reporte

`learning.py report` (kit/ADR-012 D12, ADR-007 D5; `learning_report.py`) muestra, por regla que el proyecto aplica y por celda, si la regla movió algo. Lee solo el store, `.barrilete/rules.lock` (clona `barrilete-rules` en ese SHA, como `sync-rules`, para las `classes`, el `check` y la fecha `accepted` de cada regla) y `.barrilete/rules/`, y no escribe nada en el store. `--url` cambia la URL del clon; `--html <archivo>` escribe además una página; `--by role` suma el rol del implementer a la celda.

- **Celda:** regla × modelo × harness (× rol) del **implementer del PR**: el `task_end` más temprano con ese `pr`. Los eventos `finding` y `review` se unen a él por `pr`, así que el modelo del reviewer no importa. Un PR sin ese `task_end`, o cuyo modelo es `unknown`, no cuenta para ninguna celda.
- **Ronda:** un evento `review` (una review publicada). Un PR revisado dos veces son dos rondas.
- **Antes / después:** el día del evento contra la fecha `accepted` de la regla (el mismo día es después). Solo las reglas `accepted` que aplican al proyecto; la que no tiene fecha `accepted` se lista aparte.
- **Por celda:** hallazgos de las `classes` de la regla por ronda, antes y después, y la tasa de fallos de su check (`skipped` no cuenta). Las corridas del check se cortan por modelo y harness, los del propio evento.
- **Desvíos** (ADR-007 D5, #434): los eventos `deviation` cuyo tipo la lista `deviations` de `classes.yml` mapea a una de las `classes` de la regla, por tarea del implementer, aparte de los hallazgos por ronda. El desvío se une a su tarea por `task_id` (el de un `task_end` del implementer con `pr`; cada uno es una tarea, y un PR puede tener varias) y cuenta el día de la tarea, antes o después de `accepted`; la columna es desvíos por tarea, con las tareas entre paréntesis. Una celda con menos de 20 tareas (antes y después juntas) dice `small sample`. El veredicto no lo usa. Un tipo que ninguna clase mapea no se mide y el reporte lo lista; un desvío sin `task_id`, como los de un worker de Orca hoy, no se une a ninguna tarea y el reporte cuenta cuántos son.
- **Veredicto:** con menos de 20 rondas (antes y después juntas), `small sample` y sin veredicto. Con 20 o más: `no baseline` si no hay rondas antes o después, `improves` si los hallazgos por ronda bajaron 10% o más, `no effect` si no.
