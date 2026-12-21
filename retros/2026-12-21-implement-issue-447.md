---
skill: implement-issue
issue: 447
pr: 448
area: infra
paths: .barrilete/rules.lock, AGENTS.md, AGENTS.es.md, docs/agents/classes.yml, .claude/agents
date: 2026-12-21
skill_sha: 839bf3463100b3a9099bfa8d2440a74aa0a77409
model: sonnet
role: implementer
agent_sha: ec9905b0b2ccc515993377b8b1d066ccc4f130be
---
**Deviations:** no `/code-review` run and no red commit: the diff is only generated files (`no tests:` in the PR). Pass by hand over the diff instead.
**Decisions not covered:** `verify.py` takes over 5 minutes (test-i18n etc.) and exceeds the 120s foreground timeout; I ran it in the background with a log.
**What the review found:** nothing.
**Proposal:** the skill could say that a lock-only move needs no red and that `verify.py` is slow.
