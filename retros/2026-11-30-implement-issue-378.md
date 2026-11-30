---
skill: implement-issue
issue: 378
pr: 383
area: infra
paths: .claude/agents/reviewer.md, .claude/skills/review-pr, scripts/agents/test-worktree-lock.sh, .barrilete/rules.lock
date: 2026-11-30
skill_sha: 27d1c0d53ef7701cb3498a247d275fd65385fbbe
model: sonnet
role: session
---
**Deviations:** none. The work crossed two sessions (handoff with `bk handoff`); the lock of the 374 worktree was passed with handoff and claimed again.
**Decisions not covered:** whether the PR carries `business-logic` when it only adds an agent rule that the ADR already foresees: opened it as "None" and left the question to the person. The rule PR in barrilete-rules had to be merged by a person before `rules.lock` could be bumped, so the kit PR waited on it.
**What the review found:** /code-review gave 4 nits (scanner fooled by a variable as second argument, a trailing `-wt/` comment, worktrees outside .claude/scripts/docs, a continuation to the model variable; and review-pr missing how to find the main checkout). All fixed with a second red (19b7af0). verify.py of an earlier run failed orchestrate/i18n/tap until the tests followed the new review path.
**Proposal:** `verify.py` could say it needs the rules.lock bump when a rule PR is pending; it is a silent wait today.
