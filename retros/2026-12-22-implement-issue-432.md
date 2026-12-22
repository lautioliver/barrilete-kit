---
skill: implement-issue
issue: 432
pr: 453
area: docs
paths: scripts/agents/learning.py, scripts/agents/learning_report.py, scripts/agents/worker-done.sh, docs/agents/learning-event.md, docs/decisions/kit/ADR-012
date: 2026-12-22
skill_sha: 5cd3e5780146f363dd0735a3ce627c26a2e5de58
model: sonnet
role: implementer
agent_sha: ec9905b0b2ccc515993377b8b1d066ccc4f130be
---
**Deviations:** I rebuilt the red commit three times (amend + `red.sh`) because my own red tests had bugs (key order, no `cd` into the test project, a `check_run` with the wrong `rule_id`); the PR carries the final sha. A `git reset --soft` and a bare `git stash` slipped in while checking the small profile; I recovered both (restored my own stash entry, reset back to the pushed commit) and lost nothing.
**Decisions not covered:** what a round, the `accepted` date and a cell are (asked the coordinador, the person decided), and my readings of the rest (20 rounds = before + after, exact 10% is improves, `no baseline`, earliest non-reviewer `task_end`), listed in the PR body.
**What the review found:** `/code-review` found a reviewer's `task_end` taken as the implementer's, malformed events crashing the report and an unwritable `--html` traceback; fixed each with its own red. CI `docs` then failed in `scripts/test-init.sh` (small profile): my ADR amendment cited a path the small profile deletes.
**Proposal:** in `implement-issue` step 6, say that a path in backticks inside any doc (ADRs too) must exist in the small profile, and run `init-template.sh --small` + `check-docs.py` when a doc cites a path under `docs/agents/`. Also, a bash test cannot see a crash as a failed case: say in the red section to run the program through a small python wrapper that prints its status.
