---
skill: implement-issue
issue: 440
pr: 449
area: infra
paths: scripts/agents/worker-done.sh, scripts/agents/learning.py, scripts/agents/test-worker-done.sh, scripts/agents/test-learning.sh, .claude/skills/encargado/SKILL.md, docs/agents/learning-event.md
date: 2026-12-21
skill_sha: 5cd3e5780146f363dd0735a3ce627c26a2e5de58
model: sonnet
role: implementer
agent_sha: 9e657c205443d8ccb0b6fbc9fe0cdb56545cb402
---
**Deviations:** none. The red.sh block of the second red commit only covers that commit, so the PR carries both blocks (first as main, second in the same body).
**Decisions not covered:** the model cannot travel in a variable (worker-start has no --env, hooks and later shells do not see a worker's variables); asked the coordinator, who approved a file in the worktree's git dir and asked for the ADR amendment as an open question. rules_ref is computed by emit from role=, not accepted by hand.
**What the review found:** /code-review found a short Orca id rejected by my pattern, a silent emit failure, a stale barrilete-model inherited by the next session of the worktree, and an unquoted model in the spec; all fixed with a red test first.
**Proposal:** when a worker script now writes to the store, tests that run it must run a copy inside a temp project (test-worker-done.sh would otherwise have written task_end events into the real store); worth a line in subagent-contract.
