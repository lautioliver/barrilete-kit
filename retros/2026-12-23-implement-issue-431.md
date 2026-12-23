---
skill: implement-issue
issue: 431
pr: 462
area: docs
paths: scripts/agents/learning.py, scripts/agents/learning_propose.py, scripts/agents/test-learning-propose.sh, docs/agents/learning-event.md, docs/agents-map.json
date: 2026-12-23
skill_sha: 5cd3e5780146f363dd0735a3ce627c26a2e5de58
model: haiku
role: implementer-light
agent_sha: 96fd308065f1c623c92b2fbaabed40bd746e4180
---
**Deviations:** none of the skill's steps was skipped. The worktree lock was claimed and the model recorded first; the issue had no sensitive paths (`agents_map.py` reported none) and no `business-logic` label. The red commit was made before the implementation, as the skill asks, but the self-review found a case the red did not cover (a finding naming a class that `classes.yml` does not list), so a second red commit (`bfa7ed9`) and a fix commit were added after the first PR-ready commit. The PR body carries both red blocks.

**Decisions not covered:** the skill does not say how to count "a class repeats" (per event or per PR; I counted events, as the issue's wording "happens 3 times" reads), nor whether a command that proposes a rule opens its PR. I wrote only the file and left the PR to the weekly automation (ADR-012 D10), and I set `applies_to: implementer` and `scope: "*"` on each proposal, which ADR-006 D3 does not default. All three are listed in the PR for the person.

**What the review found:** three items. (1) Events, not distinct incidents, count toward the threshold, so one PR emitting a finding and a mapped deviation for the same incident counts twice: left as a question, since it changes what "repeats" means. (2) A finding naming an unlisted class could create a proposal, because the store validates only the form of a class: fixed with a red case and a filter on `classes.yml`. (3) The usage text of `learning.py propose` was truncated: fixed.

**Proposal:** after `gh pr create`, the `pull_request_target` checks (PR title, Labels) ended in `startup_failure` on this branch and on another open branch (#442), with the message "likely because of a workflow file issue". The skill has no step for that case; it would help to say whether to wait, report it, or stop.
