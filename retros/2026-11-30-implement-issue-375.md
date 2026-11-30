---
skill: implement-issue
issue: 375
pr: 379
area: docs
paths: docs/decisions/kit/ADR-008-worktrees-per-epic-develop-and-test.md, docs/github-naming-convention.md, docs/README.md, docs/llms.txt
date: 2026-11-30
skill_sha: 7fe49d2d1ce2184e3a28f4aaa34a6fcd9570a9a9
model: opus
role: session
---
**Deviations:** el cuerpo del issue (lo escribió el mismo agente en plan-feature, desde otro repo) contradecía el kit en tres puntos: detectar origin/develop cuando ya existe <BASE_BRANCH>, preguntar por release/hotfix que git-workflow ya define, y enmendar una "decisión del 2026-11-17" que es del workspace, no del kit. Se frenó antes de escribir y la persona aprobó las correcciones en el chat. No se corrió /code-review: el cambio es solo un ADR y docs; se revisó a mano.
**Decisions not covered:** dónde va un ADR que aplica a los proyectos instalados (kit/ADR-008, sin "Ámbito: kit").
**What the review found:** nada (sin /code-review).
**Proposal:** plan-feature debería pedir leer git-workflow y la convención del repo destino (no la del repo desde el que se planifica) antes de escribir decisiones abiertas sobre ramas.
