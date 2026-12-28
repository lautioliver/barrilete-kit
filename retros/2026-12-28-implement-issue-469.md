---
skill: implement-issue
issue: 469
pr: 470
area: agents
paths: scripts/agents/memory-index, scripts/agents/test-install-encargado.sh
date: 2026-12-28
skill_sha: d21b799641037272b05a6b95c21401f400fc0b84
model: sonnet
role: implementer
agent_sha: 3932daaae59b9a9303a16bc4319047d24e25a323
---
**Deviations:** none. Both mutations of the fix fail one case and then stop with a bail out (traceback) on the non-empty destination.
**Decisions not covered:** the order of the test scenarios matters: the empty destination runs first so a broken claim fails a case before the crash.
**What the review found:** `/code-review low` reported nothing. The merge of a `--dest` created during the clone was found by the second review; the previous round had listed it as "not verified" instead of testing it.
**Proposal:** when a report names an unguarded case in the code being changed, reproduce it before listing it as not verified.
