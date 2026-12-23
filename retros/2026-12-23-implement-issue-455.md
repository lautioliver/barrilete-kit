---
skill: implement-issue
issue: 455
pr: 458
area: infra
paths: scripts/agents/learning.py, scripts/agents/worker-done.sh, .claude/skills/encargado, docs/agents, docs/decisions/kit
date: 2026-12-23
skill_sha: 5cd3e5780146f363dd0735a3ce627c26a2e5de58
model: sonnet
role: implementer
agent_sha: ec9905b0b2ccc515993377b8b1d066ccc4f130be
---
**Deviations:** none. No `prepare.sh` as an Orca worker; the security review of the `agents` path was by hand.
**Decisions not covered:** the issue named `orchestrate`, which launches no Orca workers; asked, and the person decided to leave it unchanged.
**What the review found:** `/code-review`: three nits (a stale task id file after a dead worker, the file is read from the event's `cwd`, one test id that did not say what it checks). CI, not the local run: a new case read `SKILL.es.md` unconditionally and broke `test-init.sh`, which `verify.py` did not run for this change.
**Proposal:** `verify.py` should run `test-init.sh` when a test under `scripts/agents/` changes, since generated projects copy and run those tests.
