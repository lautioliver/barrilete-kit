---
skill: implement-issue
issue: 434
pr: 454
area: none
paths: scripts/agents/learning_report.py, scripts/agents/learning.py, scripts/agents/test-learning-report.sh, docs/agents/learning-event.md, docs/agents/learning-event.es.md
date: 2026-12-22
skill_sha: 5cd3e5780146f363dd0735a3ce627c26a2e5de58
model: haiku
role: implementer-light
agent_sha: 96fd308065f1c623c92b2fbaabed40bd746e4180
---
**Deviations:** (1) I opened the PR before running `/code-review`, which implement-issue makes mandatory on the branch diff; I ran it after the PR was open and fixed its findings in a second red and fix cycle (05c0ffa, 3527597). (2) My first mutation of the task join crashed the run with a KeyError (a `Bail out!`), so I re-ran a non-crashing variant to see the assertion fail. (3) A local run of `test-i18n.sh` with the CI git config hit my 240 s timeout after its first cases; the same head's `Script tests` passed in CI, and I did not dig further. (4) The issue had no `area:`; I put `area:infra` on the PR and said so in it.

**Decisions not covered:** (a) The deviation joins its task by `task_id`, not by `pr`, because `deviation` events from Orca workers carry no `task_id`. I asked the coordinator; the person decided to keep it, document it in the learning-event page, and follow up in #455. (b) The denominator is implementer tasks (each `task_end` with a `pr` that is not a reviewer's), placed by the task's day. The issue's sample minimum of 20 is applied to tasks for deviations, and the verdict stays on findings (ADR-007 D5 and ADR-012 D12 do not name a denominator, so this is my reading). (c) A PR with two implementer tasks counts both as tasks, which is the fix from the review.

**What the review found:** (1) important: the report counted one task per PR, so deviations of a second implementer task of the same PR were dropped. Fixed with a red case (05c0ffa) and the fix (3527597). (2) nit: the "no class" note said to edit the project's `classes.yml`, which is a generated copy. Fixed the wording. (3) nit: a `classes.yml` missing at the locked SHA makes every type "no class" silently. Not fixed: sync-rules already refuses such a SHA, and the note shows the gap. (4) nit: a wrapped usage comment in learning.py. Fixed.

**Proposal:** The `Labels` and `PR title` workflows ended in `startup_failure` on every push of this branch, with no job started, while `Docs` ran and passed. That is the CI startup-failure problem of #436, and it needs a person to look at the CI settings; I did not touch the workflows. Also, implement-issue reads more clearly if its step 5 (`/code-review`) is marked as before opening the PR, as its text already implies, so an implementer does not reach step 8 first.
