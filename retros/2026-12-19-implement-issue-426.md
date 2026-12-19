---
skill: implement-issue
issue: 426
pr: 429
area: infra
paths: .claude/skills/rotate-room-chat, scripts/agents/install-encargado.sh, scripts/agents/install-coordinador.sh, docs/agents-map.json
date: 2026-12-19
skill_sha: 839bf3463100b3a9099bfa8d2440a74aa0a77409
model: opus
role: implementer
agent_sha: 9e657c205443d8ccb0b6fbc9fe0cdb56545cb402
---
**Deviations:** I did not take a worktree lock: I was an Orca worker with no token or worktree in the task, so I worked in the Orca workspace (sabrefish) with `prepare.sh 426` and no `--worktree`. The first version of pending.py was green against fixtures I made up, but it was wrong against the real mailbox: Orca stores a `--to bot:<name>` as `run:<id>` and sends its own notice («ended its turn without answering») into the thread. I only saw it because /code-review read the real inbox.
**Decisions not covered:** the room chat ↔ session pairing only exists in an internal Orca database (agent-session-domain.db); I asked and the person chose to read it read-only. «Items» in the issue meant `orca bot item`; I had guessed memory/rotacion.md, and the encargado corrected it. The installers fail closed (66) without the skill; left as a question.
**What the review found:** 3 important (Orca's notice counted as a reply, `run:` questions marked «not a bot» and the skill saying not to resend them) and 4 nits (no timeout, one bot failing broke the closed-chat detection, rounding up to 250k, a crash on a non-numeric usage).
**Proposal:** in implement-issue, when the change reads data from an external tool (Orca, gh), build the fixtures from a real sample of that data before the red, not from how you imagine it.
