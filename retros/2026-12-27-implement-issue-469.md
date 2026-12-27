---
skill: implement-issue
issue: 469
pr: 470
area: agents
paths: scripts/agents/memory-index, scripts/agents/memory-fixture.sh, scripts/agents/test-install-encargado.sh, scripts/agents/test-install-coordinador.sh, scripts/agents/test-install-role-bot.sh
date: 2026-12-27
skill_sha: d21b799641037272b05a6b95c21401f400fc0b84
model: sonnet
role: implementer
agent_sha: 3932daaae59b9a9303a16bc4319047d24e25a323
---
**Deviations:** the red of the `--dest` change does not include the trailing-slash case (the old code ended in a traceback, which is not a failed case); it went in with the fix and a follow-up test commit, proven only by mutation. Two mutations (`--dest` check removed, checked as written) end in a bail out after their failed cases, not in a full run.
**Decisions not covered:** the refusal of an existing `--dest` was already on `main`; the change was scoped to naming the path and checking the normalized path (`missing/..` wrote into the current folder).
**What the review found:** `/code-review low` reported nothing. Mutation testing found that my first guard for negative cases was not enough: the manifest alone counted as a copy, so four cases passed with nothing copied.
**Proposal:** in the red guidance, say that a negative assertion (`! -e`, `! -L`, a count of 0) needs a positive one in the same case that proves the step ran; and that throwaway copies for mutations have to be git repos for these tests.
