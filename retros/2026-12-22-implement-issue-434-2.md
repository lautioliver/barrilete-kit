---
skill: implement-issue
issue: 434
pr: 454
area: infra
paths: scripts/agents/test-learning-report.sh
date: 2026-12-22
skill_sha: 5cd3e5780146f363dd0735a3ce627c26a2e5de58
model: opus
role: implementer
agent_sha: ec9905b0b2ccc515993377b8b1d066ccc4f130be
---
**Deviations:** ronda corta después de la review, solo de tests y del cuerpo del PR. No hubo rojo nuevo ni otro `/code-review`: los casos comprueban lo que ya andaba y se probaron con 16 mutaciones en una copia en `mktemp`. El candado estaba libre y se tomó sin token.
**Decisions not covered:** el skill no dice cómo probar un caso que se agrega después de la implementación (no puede tener rojo). Se usaron mutaciones, y el cuerpo separa los casos con rojo de los que no lo tienen.
**What the review found:** el filtro `role != "reviewer"` de la unión por tarea no tenía caso; dos avisos se comprobaban por el texto y no por el número; tres casos repetían la misma aserción porque el escenario mezclaba todos los grupos de desvíos.
**Proposal:** en un reporte con conteos, un escenario por grupo de datos y comparar la columna entera: cada mutación rompe el caso que la nombra y no todos a la vez.
