---
skill: implement-issue
issue: 417
pr: 418
area: agents
paths: .claude/skills/encargado, .claude/skills/coordinador, scripts/agents/install-encargado.sh, docs/decisions/kit/ADR-009, ADR-010
date: 2026-12-18
skill_sha: 839bf3463100b3a9099bfa8d2440a74aa0a77409
model: sonnet
role: implementer
agent_sha: 9e657c205443d8ccb0b6fbc9fe0cdb56545cb402
---
**Deviations:** I started editing the installer before the red commit; I saved the code aside, checked out the old installer, committed the red and restored it. A `sed -i` with a glob that matched two files aborted a `&&` chain and left a half-applied edit script; I reran the missing part.
**Decisions not covered:** where the encargado gets the coordinador's name. I asked; the coordinator stopped without answering, then the person's decision came as mail: `coordinador.txt` written by `install-encargado.sh --coordinador`. Re-run without the flag keeps the file (my choice, not decided).
**What the review found:** the relayed «yes» had been widened to publishing; tests only grepped phrases. Fixed with a line-level test (coordinador + publish review + quote must say never) plus positive scope phrases, and mutation-checked.
**Proposal:** none.
