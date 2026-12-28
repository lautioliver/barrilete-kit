---
skill: implement-issue
issue: 469
pr: 470
area: agents
paths: scripts/agents/test-install-encargado.sh
date: 2026-12-28
skill_sha: d21b799641037272b05a6b95c21401f400fc0b84
model: sonnet
role: implementer
agent_sha: 3932daaae59b9a9303a16bc4319047d24e25a323
---
**Deviations:** none. Test only, so no red commit: the case passes on the current code and was proven by the reviewer's mutation on a throwaway copy. A first attempt at the edit failed to parse (two nested heredocs with the same delimiter) and ran nothing.
**Decisions not covered:** none.
**What the review found:** `/code-review low` reported nothing. The third review found that "the manifest signs only what was cloned", claimed in a code comment of the previous round, had no test.
**Proposal:** when a fix's comment states a guarantee, break that guarantee on a copy before calling the fix proven, not only the line that was asked for.
