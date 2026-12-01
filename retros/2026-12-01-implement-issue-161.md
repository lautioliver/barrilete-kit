---
skill: implement-issue
issue: 161
pr: 384
area: docs
paths: .github/workflows/labels.yml, .claude/skills/review-pr, .claude/agents/reviewer.md, docs/agents/subagent-contract.md
date: 2026-12-01
skill_sha: 27d1c0d53ef7701cb3498a247d275fd65385fbbe
model: unknown
role: session
---
**Deviations:** no corrí `/code-review`: el comando no existe en esta sesión. Lo dije en el PR (`no code-review`) y revisé el diff a mano. `bk say` se negó desde la sesión del agente; no busqué otro camino.
**Decisions not covered:** el título del rojo cuenta solo si la línea, recortada, empieza con `<summary>` o con `<details…><summary>`. Un bloque de código con fence ya no contaba. `git worktree remove --force` va siempre, también si la punta no coincide con `headRefOid`; saqué el "decí los archivos antes de sumar --force". Sumé `area:infra` porque el cambio toca el workflow. La regla corta de `red.sh` y el ejemplo de los cuatro implementadores ya no estaban (ADR-002): no los reescribí y no toqué `red.sh`.
**What the review found:** nothing. La pasada a mano no dejó hallazgos.
**Proposal:** la regla inyectada de barrilete-rules sigue diciendo `git worktree remove` sin `--force`. Si tiene que coincidir con el comando, el cambio es de ese repo, no de este.
