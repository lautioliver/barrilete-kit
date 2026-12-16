---
skill: implement-issue
issue: 402
pr: 410
area: infra
paths: scripts/agents/guardrails.py, scripts/agents/test-guardrails-learning.sh, docs/agents/learning-event.md
date: 2026-12-16
skill_sha: 839bf3463100b3a9099bfa8d2440a74aa0a77409
model: opus
role: session
---
**Deviations:** none.
**Decisions not covered:** si git falla por un motivo distinto a "no hay repo", el evento se pierde como antes en vez de ir al proyecto del script.
**What the review found:** 4 hallazgos: el test nuevo usaba el instalador, que no viene en --small; el primer arreglo mandaba a otro proyecto los eventos de un repo con cwd en .git; el test del límite de tiempo no protegía su guarda; el doc decía "donde corre el comando" y es el cwd de la sesión.
**Proposal:** que test_guardrails.py y extensions.test.ts corran contra un proyecto temporal: hoy cada corrida deja 13 y 2 bloqueos falsos en el store real y ensucia bk learn effect.
