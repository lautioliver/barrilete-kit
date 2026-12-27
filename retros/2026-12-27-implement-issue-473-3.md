---
skill: implement-issue
issue: 473
pr: 474
area: agents
paths: .claude/skills/orchestrate/test-orchestrate.sh
date: 2026-12-27
skill_sha: d21b799641037272b05a6b95c21401f400fc0b84
model: sonnet
role: implementer
agent_sha: 3932daaae59b9a9303a16bc4319047d24e25a323
---
**Deviations:** no red for the new cases: the rule texts already existed, so each was checked by deleting and inverting its sentence on a throwaway clone. The mutation runs used a harness with only the #471/#473 lines, not the whole test file. No security-review: tests only.
**Decisions not covered:** the #471 cases with the same `|| r=1` shape were changed too; the `ambos` helper (#143) has a similar `|| { r=1; }` shape and was left as is.
**What the review found:** nothing new from /code-review (low) on the round's diff; the two "to fix" findings of the published review were the input of this round.
**Proposal:** `implement-issue` could say how to check a case that cannot have a red (delete and invert the sentence on a copy); today each task spec has to say it.
