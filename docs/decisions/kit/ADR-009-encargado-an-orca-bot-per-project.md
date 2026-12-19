# ADR-009 — The encargado: one Orca bot per project that orchestrates with the kit's rules

## Status

Accepted (2026-12-14). @lautioliver accepted it in the chat on 2026-12-14, D1 to D11 as they are in PR #396, including the agent's proposals listed below, with no changes.

Origin: lautioliver/barrilete-kit#391, epic lautioliver/barrilete-kit#389, verification lautioliver/barrilete-kit#390 ([results](https://github.com/lautioliver/barrilete-kit/issues/390#issuecomment-7686660405)).

Decided by @lautioliver in the chat (2026-12-14), recorded in the epic body (which an agent wrote, so it counts as approved when this ADR is accepted):
- Name, wake-up, autonomy, triggers, where it runs and the skill (D1, D2, D3, D4, D6, D7).
- The kit's worktrees, created by `prepare.sh` (D8), and the guardrails hook in the bot's home (D9).

Decided by @lautioliver in the chat (2026-12-14), during #391, after #390:
- A full context is compacted by Orca in the same chat, with no rotation (D5). It replaces the epic's "rotation on its own": Orca does not open another chat.
- The encargado is a launcher apart from `/orchestrate`: everything goes as an Orca worker, and it reads only the model from `roles.yml` (D11). `/orchestrate` and the mode column do not change.
- The term *encargado* goes in the glossary as a row that is installed, like this ADR and the skill.

Decided by @lautioliver in the chat (2026-12-14), in the review of PR #396:
- The cap of 3 is shared by the encargado and `/orchestrate` (D3); it amends ADR-004 D5.
- The lock passes from the encargado to its worker with a token (`handoff`/`claim`). If the worker never claims it, the encargado releases it, unassigns the issue and tells the person (D8).
- If the project is not registered in Orca, the encargado tells the person and does not launch (D8).
- The encargado creates the reviewer's worktree; it amends ADR-008 D4 (D11).
- When `implementer-light` returns `escalate`, the encargado asks the person before relaunching with `implementer` (D11).

Proposed by the agent and confirmed by @lautioliver when accepting: that it also wakes when the person writes and reads the queue when a worker reports (D2, D4), the `path:` selector and the undo when a launch fails (D8), how the shared cap is counted (D3), the absolute path and fail-closed hook in the home (D9), how a worker closes (D10) and the role rules in the spec (D11).

## Context

- `/orchestrate` (ADR-004) spreads up to 3 issues among subagents or `bk` agents, with the person's "yes", but it is a run that ends: when the session closes, nobody follows the workers.
- Orca 1.4.309 has bots with a chat that does not close. A bot's home is `~/.orca/bots/<name>/` (`SOUL.md`, `MEMORY.md`, `memory/`, `skills/`). Orca rewrites `AGENTS.md`, `CLAUDE.md` and `bot.json`. A bot starts workers with `orca orchestration worker-start`, and they report with `worker_done`.
- The bot's home is not the project: it does not load the project's `.claude/settings.json`, so it has no guardrails.
- What #390 verified on Orca 1.4.309:
  1. `worker-start --worktree path:<absolute path>` accepts a worktree made by `prepare.sh --worktree` (`<repo>-wt/develop`, `<repo>-wt/<N>`). This works even though Orca hides it from `worktree list` (`externalWorktreeVisibility: hide`). `branch:` can be ambiguous (`selector_ambiguous`). The repo has to be registered in Orca: deleting a worker's workspace from the UI unregistered the test repo, and the next start failed with `selector_not_found`.
  2. A Claude worker in that worktree loads the repo's `.claude/settings.json`, and the guardrails hook blocks `gh pr merge`. In the worker's shell `CLAUDE_PROJECT_DIR` is empty, but the hook still finds `guardrails.py`.
  3. Orca does not overwrite a `.claude/settings.json` written in the bot's home, after a restart or after editing the bot, and the bot's chat loads it.
  4. When the context fills, Orca does not open another chat. The agent compacts during a turn ("Context compacted"). Orca also compacts an idle chat with ≥200k tokens about 54 minutes after its last turn ("Context compacted while idle", setting `nativeChatIdleCompaction`, on by default).
  5. A bot that ended its turn is woken by the `worker_done` of a worker it started, in the same chat.

## Decision

1. **D1. Name: encargado.** The kit's skill is `encargado`. The bot is called «Encargado <project>», and there is one per project.

2. **D2. It wakes up with Orca's events.** The encargado wakes when one of its workers reports (`worker_done`), asks (`ask`) or gets lost (`escalation`), or when the person writes to it. It does not poll and does not use automations to check on its workers. #390 (point 5) verified the wake-up with `worker_done`; the one with `ask` and `escalation` is what Orca's `orchestration` guide says ("When Orca wakes you"), and the pilot (#395) checks it.

3. **D3. Each batch needs the person's "yes" in the bot's chat.** The encargado proposes which issues to launch, with role and model, and waits. It never approves on its own and never merges. At most 3 agents implement at once in the project, counting the encargado's workers and what `/orchestrate` launched (subagents and `bk` agents): the cap is shared. Every implementer holds the lock of its worktree, so before each batch the encargado counts the worktrees of `<repo>-wt/` whose lock is held by a live agent (`worktree-lock.sh status`), and `/orchestrate` does the same.

4. **D4. It only acts on its workers and on the person.** It does not check the queue periodically: it reads the queue (GitHub) when the person asks or when a worker reports.

5. **D5. A full context is compacted in the same chat; there is no rotation.** The encargado survives a compaction (#390, point 4). It never trusts what it remembers from the context. On every wake it reads its state again from GitHub (issues, PRs, CI), from `orca orchestration worker-show` and from its `MEMORY.md`. It writes down in `MEMORY.md` what it needs between wakes, such as the dispatches it has launched and for which issue.

6. **D6. Everything runs in Orca, on this machine.** The encargado and its workers run in the local Orca. Other machines (`--on`) are left out of v1.

7. **D7. The assignment is a new kit skill.** `.claude/skills/encargado/` (en and es) is installed in the bot's home (`skills/`) together with its `SOUL.md`.

8. **D8. The worktrees are the kit's (ADR-008), and `prepare.sh` creates them.**
   - First it checks that the project is registered in Orca (`orca repo show --repo path:<root>`). If it is not, it tells the person and does not go on.
   - It runs `prepare.sh <n> --worktree` from the project's main checkout. That validates and assigns the issue, creates the branch and takes the worktree's lock.
   - It passes the lock to its worker with `scripts/agents/worktree-lock.sh handoff <worktree>`. The worker's first step is `WORKTREE_LOCK_HANDOFF=<token> worktree-lock.sh claim <worktree>`.
   - It starts the worker with `worker-start --worktree path:<absolute path>`, never with `branch:`, `new-child` or `new-top-level`.
   - If the start fails, it undoes what it did: it cancels the handoff and frees the worktree (`worktree-lock.sh release <worktree>`, which as the owner it can do), unassigns the issue and tells the person. It does not retry on its own.
   - The encargado's chat does not close, so a lock it handed over never goes stale. When a worker reports (`worker_done`) or gets lost (`escalation`), the encargado runs `worktree-lock.sh status <worktree>`. If the lock is still its own (the worker never claimed it), it releases it, unassigns the issue if no PR was opened, and tells the person.
   - In the bot, `prepare.sh` needs `BK_HUMAN` when its `gh` token has no user (a GitHub App token), as in the subagent contract.
   - Not verified yet: #390 did not run `prepare.sh` or the lock under Orca. `worktree-lock.sh` takes as owner the nearest `claude` ancestor; nobody checked which process runs the bot's chat and its workers, or whether they need `WORKTREE_LOCK_PID`. The pilot (#395) checks `prepare.sh` → `handoff` → the worker's `claim` with the token. If it fails, this ADR is amended before #393 relies on it.

9. **D9. The kit's guardrails go in the bot's home, with an absolute path and failing closed.**
   - The installer writes `.claude/settings.json` in the home with the `PreToolUse` hook of `scripts/agents/guardrails.py`, pointing to the absolute path in the project's main checkout.
   - The home is not a git repo, so the project's command (relative path, then `git rev-parse`, otherwise `exit 0`) would leave the bot without guardrails. In the home, if `guardrails.py` does not exist, the hook blocks (exit 2) instead of letting the command through.
   - Orca does not overwrite that file (#390, point 3). The installer fails if it cannot write it, and the skill is not installed without it.
   - The workers carry the repo's own hook (#390, point 2).

10. **D10. An Orca worker closes with `worker_done`, not with `bk done`.**
    - A session is an Orca worker when its prompt carries a Task and a Dispatch ID (Orca's `orchestration` skill). Without `BK_TASK_DIR`, ADR-005 does not apply to it.
    - It reports with `worker_done`, using the subagent contract's vocabulary (`pr <n>`, `blockers`, `dropped "<reason>"`, `escalate "<reason>"`). It asks with `orca orchestration ask`, not with `question`.
    - It took the lock with the token (D8), so it is its owner, and it releases it as its last step whatever the result (`pr`, `blockers`, `dropped`, `escalate`), with `worktree-lock.sh release <worktree>`; in `develop/`, after `prepare.sh --done`. It does not pass it on with `handoff`. #392 writes this in `implement-issue` and `review-pr`.

11. **D11. The encargado launches every role as an Orca worker.**
    - From `roles.yml` (`.barrilete/roles.yml` of the project, then `bk`'s) it reads only the model of each role, for `--model`. The mode column does not apply to it.
    - The worker loads no `.claude/agents/<role>.md`, so the spec carries the rules of its role. `implementer-light` stops and returns `escalate` on sensitive paths or business logic; the encargado shows the person the reason and relaunches it with `implementer` only after the person's "yes" (a new batch, D3). `reviewer` returns its draft and does not publish it: the encargado asks the person.
    - A reviewer has no issue for `prepare.sh`, and it does not start in the project's main checkout (the person works there, and it may not be on the base branch). The encargado creates its `<repo>-wt/review-<pr>-<suffix>/` before launching, with the commands of `reviewer.md` (its own ref `refs/review/<pr>-<suffix>`, detached at the PR's tip), and starts it there with `path:`. The reviewer removes it and its ref when done, as ADR-008 D4 says. The kit scripts it runs (`red.sh`, `agents_map.py`, `retro.sh`) come from the base branch, as in `reviewer.md`. Not verified in Orca: the pilot checks it.
    - "Never publish" rests on the spec only: `guardrails.py` stops merging and approving, but not `gh pr review --comment`.

## Changes to other ADRs

- **ADR-004:** gets an `## Amendment` (2026-12-14). The mode column of `roles.yml` does not change, and the encargado is another launcher that only reads the model per role (D11). D5 changes: the cap of 3 is shared with the encargado, and `/orchestrate` counts the held locks of `<repo>-wt/` as D3 says. `prepare.sh`'s lock keeps two agents out of the same worktree, whoever launched them.
- **ADR unchanged: ADR-005.** It only applies to a session with `BK_TASK_DIR`. An Orca worker does not have it, so the hooks of ADR-005 write nothing (its D1), and it closes as D10 says.
- **ADR-008:** gets an `## Amendment` (2026-12-14), only for D4: under the encargado, the encargado creates the review worktree (same name, place and ref) and the reviewer still removes it (D11). The rest does not change: `prepare.sh` still creates the worktrees with the same names and the same lock, and Orca only uses them through `path:` (D8). A worktree made by Orca (`new-child`, `~/orca/workspaces/…`) is not used.

## Rejected alternatives

- **Orca's worktrees (`--worktree new-child`).** They skip `prepare.sh`: no assignment, no blocker check, no lock, and folders outside `<repo>-wt/` that `cleanup.sh` does not see.
- **A bot without the kit's guardrails.** Orca gives it `full-access`: it could merge or push to `main`.
- **Rotating to a new chat when the context fills.** Orca already compacts in the same chat. Rotation would be built and tested by the kit for no gain, if the state lives in GitHub and `MEMORY.md` (D5). The person's decision.
- **Polling or automations to follow the workers.** Orca already wakes the bot (#390, point 5), and polling spends Opus tokens while nothing happens.
- **A fourth mode `orca` in `roles.yml`.** It would touch `mode.py`, its test and `/orchestrate`, which do not need it. The person's decision.
- **Running `/orchestrate` inside the bot as it is.** It is a run that ends, and its subagents cannot ask the person.

## Consequences

- Gained: an orchestrator that does not end with the session, that wakes only with its workers' events, and that keeps the kit's rules (assignment, lock, guardrails, no merge).
- Costs: one Opus chat per project, and the installation step in the bot's home. A compacted context loses detail, which the encargado recovers from GitHub and `MEMORY.md`.
- Implemented by, in the epic #389:
  - #392: `implement-issue` and `review-pr` close as an Orca worker (D10).
  - #393: the `encargado` skill (D2–D5, D8, D11).
  - #394: the installer in the bot's home, with guardrails (D7, D9).
  - #395: pilot and docs.
  - `/orchestrate` counts the held locks for the shared cap (D3): an issue to open after the merge.

## Amendment 2026-12-14

By lautioliver/barrilete-kit#392, decided by @lautioliver in the chat. **D10 changes in two points:**

- **Order.** The worker releases the lock right before its `worker_done`, and `worker_done` is its last command (in `develop/`, `prepare.sh --done` goes before the release). `worker_done` wakes the encargado, so the worktree is already free when it counts the cap (D3). The only exception to "whatever the result": if its first `claim` with the token says `held`, the lock is not its own, so it releases nothing and closes at once with `dropped`.
- **How it reports.** With `scripts/agents/worker-done.sh`, which runs `orca orchestration send --type worker_done` once. The result goes in the subject (`pr <n>`, `blockers`, `dropped: <reason>`, `escalate: <reason>`). Orca's outcome is `succeeded` when the work finished (`pr`, `blockers`: a review with blockers did finish) and `failed` when it could not finish (`dropped`, `escalate`), as Orca's worker preamble defines it.

The accepted text above is not rewritten.

## Amendment 2026-12-14 (#393)

By lautioliver/barrilete-kit#393, before writing the `encargado` skill, with @lautioliver's "yes" to verify it first. **The last point of D8 is verified for the lock**:
- On Orca 1.4.309, a native chat took a worktree's lock and passed it with `handoff`. A worker it started with `worker-start --worktree path:` took it with `WORKTREE_LOCK_HANDOFF=<token> … claim`, released it and closed with `worker-done.sh` (lautioliver/barrilete-kit#393, comment of 2026-12-14).
- The owner is the worker's `claude`, whose parent is `orca-provider-exec`, so it needs no `WORKTREE_LOCK_PID`.
- `worker-start` with `path:` refuses `--name`.
- Still for the pilot (#395): `prepare.sh` run from a bot's chat, with `BK_HUMAN`.

The accepted text above is not rewritten.

## Amendment 2026-12-14 (#400)

By lautioliver/barrilete-kit#400, decided by @lautioliver in the chat ([comment](https://github.com/lautioliver/barrilete-kit/issues/400#issuecomment-7713798617) and the later ones of that day). **D11 adds a limit on which PRs the encargado reviews, and says where the model comes from:**

- The risk D11 did not cover: the reviewer starts inside the PR's worktree, and an Orca worker of Claude loads the `.claude/settings.json` it finds there (#390, point 2). So the PR decides which hooks run, with full access, which clashes with "the reviewer never runs PR code" of `reviewer.md`.
- The encargado reviews only the PRs that its own implementers reported with `pr <n>` (written in its `MEMORY.md`), and never a PR from a fork: before creating the review worktree, `gh pr view <pr> --json isCrossRepository,headRefName,headRefOid` has to give `false`, that worker's branch and the tip the encargado wrote down when the worker reported (if someone else pushed after it, the encargado does not launch and tells the person). Any other PR is reviewed by the person with `/review-pr` in a session of their own.
- Nor does it review a PR whose diff touches what the reviewer would load or run on starting: `.claude/settings.json`, `.claude/settings.local.json`, `orca.yaml` or the scripts the hooks of `.claude/settings.json` run. A worker of its own could commit a bad one (for example after a prompt injection), and the reviewer would be the first session that loads it, since the implementer started on the base's settings. The person reviews that PR in a session of their own.
- Verified on Orca 1.4.309 (lautioliver/barrilete-kit#400): a worker started with `path:` did not run the `scripts.setup` of the worktree's `orca.yaml`, and `--setup` is refused with `path:` (`invalid_argument`: it only applies to `new-child` and `new-top-level`). That is one more reason for the `path:` of D8.
- The model per role (D11) comes from `bk roles`, run in the project's main checkout: it applies `bk`'s order (the project's `.barrilete/roles.yml`, the active profile, `bk`'s workspace `roles.yml`). Without `bk`, the project's `roles.yml` and then `routing.py`.

The accepted text above is not rewritten.

## Verified in the pilot 2026-12-15 (#395)

By lautioliver/barrilete-kit#395, with @lautioliver present ([result](https://github.com/lautioliver/barrilete-kit/issues/395#issuecomment-7743927352)). It changes no decision; it closes what D2, D8 and D11 left for the pilot, on Orca 1.4.309:
- **D8:** from the bot's chat, `prepare.sh --worktree`, `handoff` and the worker's `claim` worked, and the worker freed `develop/` when it finished.
- **D11:** the reviewer ran in its `<repo>-wt/review-<pr>-<suffix>/`, at the tip its PR line had, and removed that worktree and its ref.
- **D2:** both `worker_done` (implementer and reviewer) woke the encargado with no message from the person.
- **Not verified yet:** waking up with `ask` and `escalation`, and whether `prepare.sh` needs `BK_HUMAN` in a bot's chat (the pilot did not record it).
- **Found:** a `stale` lock makes a worktree with unfinished work look free (lautioliver/barrilete-kit#407).

The accepted text above is not rewritten.

## Amendment 2026-12-17 (#417)

By lautioliver/barrilete-kit#417, decided by @lautioliver (the question reached them through the orchestrator of #417; round two of #418 narrowed the scope and tied the quote to the coordinador, also decided by them). **D3 and D4 change in one point each**, and only when the project has a coordinador (ADR-010):

- **D3.** The person's «yes» to a batch may reach the encargado through the coordinador, in an `orca orchestration reply` that quotes the person's own words and says what they answer, **only to launch** that batch. It is the only relay: publishing a review on a PR, relaunching after an `escalate`, a second round and everything under "Must ask first" in `AGENTS.md` need the person's «yes» in the encargado's own chat, never relayed.
- **D4.** "It only acts on its workers and on the person" gains the handoffs of its coordinador and that quoted «yes» (section 5 of the skill). The encargado accepts the quote only if all of this holds: `coordinador.txt` in its home names the bot (`install-encargado.sh --coordinador`; without the file it accepts no relayed «yes»), it is a `reply` in the thread of a handoff it received, the `from` field that Orca sets is that bot, and it quotes the person saying yes to the proposal it made. Any other case is not accepted and the encargado asks the person in its own chat.
- It does not change: merging and approving stay impossible for bots (D9) and the cap of 3 (D3) is the encargado's own.
- A handoff from the coordinador is a request to propose, never an approval. The `encargado` skill says it in a new section 5.

The accepted text above is not rewritten.

## Amendment (proposed) 2026-12-19 (#424)

By lautioliver/barrilete-kit#424, in [ADR-011](ADR-011-project-room-with-one-bot-per-role.md), **proposed**: it takes effect when @lautioliver accepts ADR-011 by merging its PR, and only for a project with a group room.

- **D3 and D11.** The «yes» «in the bot's chat» may be said in the room, with @, to the bot that acts: D3, to launch a batch; D11, to publish a review and to relaunch after an `escalate`. Orca marks the author of each message, so a «yes» from the person is told apart from one from a bot (ADR-011 D2). D4 («only acts on its workers and on the person») is not amended.
- **D8 and D11.** «The encargado launches every role» changes only in *who* launches, which ADR-011 leaves open (Q1). The rules do not change: `prepare.sh`, the lock passed with `handoff`, `path:`, `--model` and the role's rules in the spec apply to any bot that launches a worker (ADR-011 D3).

The accepted text above is not rewritten.
