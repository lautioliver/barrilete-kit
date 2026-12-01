---
skill: implement-issue
issue: 385
pr: 386
area: docs
paths: CHANGELOG.md, VERSION
date: 2026-12-01
skill_sha: 27d1c0d53ef7701cb3498a247d275fd65385fbbe
model: opus
role: session
---
**Deviations:** ninguna. El CHANGELOG se reordenó con un script descartable, porque el kit no tiene una herramienta para armar la versión.
**Decisions not covered:** la skill no dice cómo publicar una versión; el proceso está solo en la cabecera de `CHANGELOG.md`. Decidí sin preguntar qué PRs no llevan entrada (#313, #315 tests; #359 bitácora del kit) y mover a 2.2.0 tres entradas que habían caído en la sección `[2.1.0]` después del tag. Las dos cosas quedaron explicadas en el issue antes de abrirlo y la persona lo aprobó.
**What the review found:** `/code-review` (low) no encontró nada; pidió confirmar que #341, #349 y #355 fueran posteriores al tag, que ya estaba confirmado con `git show v2.1.0:CHANGELOG.md`.
**Proposal:** el CHANGELOG se desordena entre versiones: 14 de los 34 PRs desde v2.1.0 no tenían entrada y otros tres escribieron en la sección de una versión ya publicada. Un check en `verify.py` o en CI que falle si un PR toca una sección `## [x.y.z]` distinta de `[Sin publicar]` (salvo el PR de la versión) atajaría lo segundo; lo primero podría ser un recordatorio en `implement-issue` paso 6.
