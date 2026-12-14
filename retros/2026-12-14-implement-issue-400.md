---
skill: implement-issue
issue: 400
pr: 401
area: infra
paths: .claude/skills/encargado, .claude/skills/review-pr, docs/decisions/kit/ADR-009-encargado-an-orca-bot-per-project.md, CHANGELOG.md
date: 2026-12-14
skill_sha: 839bf3463100b3a9099bfa8d2440a74aa0a77409
model: opus
role: session
---
**Deviations:** paré dos veces `test-init.sh` a mitad de corrida para editar (primero por los hallazgos de `/code-review`, después por las respuestas de la persona) y lo corrí completo una sola vez sobre el commit final (143 ok). No hubo red: `no tests:`, porque cambia texto de skills y de un ADR.

**Decisions not covered:** le hice a la persona una pregunta con una premisa falsa: que en `bk` el perfil le gana a `roles.yml`. La saqué de leer el texto de ayuda de `bk profile off`, no el código. La persona respondió sobre esa premisa, y tuve que leer `role_spec` en `bin/bk`, corregirme y volver a preguntar. Agregué por mi cuenta fijar `headRefOid` cuando el worker reporta; lo marqué en el PR para que lo mire.

**What the review found:** `/code-review` encontró 8 cosas que la primera pasada no vio:
- La línea del PR en `MEMORY.md` se borraba al terminar el dispatch, y la comprobación de «PR propio» quedaba sin datos.
- «PR propio» se podía burlar con un push a la misma rama (no fijaba el SHA).
- Las variables de shell como `$spec` no sobreviven entre comandos del bot.
- `--setup` en `worker-start`. Probado en Orca: se rechaza con `path:`, y el setup de `orca.yaml` no corrió.
- Los códigos de salida de `prepare.sh` estaban mal resumidos.
- El riesgo restante de la ADR estaba justificado con un argumento falso.
- Faltaba una fila para el `dropped` de un revisor.
- Había una referencia ambigua a «paso 2».

**Proposal:** antes de proponerle a la persona una pregunta sobre cómo se comporta una herramienta (precedencia, flags), leer el código o correrla. La lección «correlo contra la herramienta real» ya lo dice para comandos; acá faltó aplicarla a una afirmación sobre el comportamiento.
