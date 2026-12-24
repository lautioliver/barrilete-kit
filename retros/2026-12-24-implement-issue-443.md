---
skill: implement-issue
issue: 443
pr: no PR
area: infra
paths: scripts/agents/install-encargado.sh, scripts/agents/install-coordinador.sh, scripts/agents/install-role-bot.sh
date: 2026-12-24
skill_sha: 5cd3e5780146f363dd0735a3ce627c26a2e5de58
model: sonnet
role: implementer
agent_sha: 3932daaae59b9a9303a16bc4319047d24e25a323
---
**Deviations:** stopped after reading, with no code: the installers are infra paths, no person had approved changing them, and the coordinator stopped without answering.
**Decisions not covered:** a coordinator's "decide it yourself" was not taken as the approval of a "Must ask first" item.
**What the review found:** nothing.
**Proposal:** when an issue's work is in sensitive paths, get the person's yes before launching the worker.
