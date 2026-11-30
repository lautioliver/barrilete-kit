---
skill: implement-issue
issue: 376
pr: 381
area: infra
paths: .claude/skills/implement-issue/prepare.sh
date: 2026-11-30
skill_sha: 27d1c0d53ef7701cb3498a247d275fd65385fbbe
model: opus
role: session
---
**Deviations:** corrige la retro 2026-11-30-implement-issue-376: `/security-review` sí se corrió, después de guardar esa retro y con el PR ya abierto. El cuerpo del PR se actualizó.
**Decisions not covered:** ninguna.
**What the review found:** `/security-review`: nada. El título del issue pasa por `slug()` y queda en `[a-z0-9-]`; el número de la épica de `/parent` se valida con `^[0-9]+$`; no hay `eval` ni `rm`/`mv` sobre rutas armadas.
**Proposal:** correr `/security-review` antes de `gh pr create` y no después, así la retro y el cuerpo del PR salen bien la primera vez.
