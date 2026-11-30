---
skill: implement-issue
issue: 377
pr: 382
area: infra
paths: .claude/skills/orchestrate/cleanup.sh, .claude/skills/orchestrate/test-orchestrate.sh, .claude/skills/orchestrate/SKILL.md, docs/decisions/kit/ADR-008-worktrees-per-epic-develop-and-test.md, docs/github-naming-convention.md, .claude/skills/implement-issue/prepare.sh
date: 2026-11-30
skill_sha: 27d1c0d53ef7701cb3498a247d275fd65385fbbe
model: opus
role: session
---
**Deviations:** Hubo dos rojos, y cuatro arreglos del /code-review no tienen rojo: la carpeta borrada a mano, "could not read its PRs", el estado de una revisión nombrado como PR y el 404 tratado como suelto. Con el código viejo cleanup.sh sale con 1 y en un rojo están prohibidos tanto `tap_run` esperando 1 como el runner de #182 (es para tests anidados, no para programas). Los probé con mutaciones en el commit del arreglo y lo dije en el PR. El título del PR salió con 76 caracteres y lo corregí después de abrirlo: no lo medí antes del `gh pr create`.
**Decisions not covered:** Si el `/code-review` muestra que el ADR y el código no coinciden (D2 y D6), la persona eligió enmendar el ADR con una sección `## Amendment` y no reescribir el texto aceptado. Eso puso el label `business-logic` en lugar de "ADR unchanged", como se había previsto en el handoff. Para distinguir un 404 de otro error me fijé qué imprime el `gh api` real (`.status == "404"` en stdout) antes de escribir el falso.
**What the review found:** Tres importantes. (a) Un squash con la rama borrada en origin, o una revisión sobre refs/review, quedaba "with commits not on origin" para siempre. (b) Una carpeta de worktree borrada a mano hacía salir a todo con 1. (c) Había una carrera entre listar y `git worktree remove`. También estos nits: "open PR" cuando no podía leer los PRs, "issue" para un PR, dotfiles y symlinks rotos sin listar, el SKILL §7 desactualizado, y D2/D6 del ADR que no coincidían con el código.
**Proposal:** Que implement-issue diga qué hacer cuando un arreglo cambia un exit 1 por 0 y no tiene forma permitida de rojo: probarlo con mutaciones y declararlo en el PR. Hoy hay que deducirlo del header de tap.sh. Que `gh pr create` en el skill mida el título antes de crearlo.
