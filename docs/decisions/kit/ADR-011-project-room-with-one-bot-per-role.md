# ADR-011 — The project room: one Orca group room per project, with one fixed bot per role

## Status

Proposed. It is accepted when @lautioliver merges the PR that adds it.

Origin: lautioliver/barrilete-kit#424, from lautioliver/barrilete-kit#420 (verification of the group room and pilot #239 → #422; [proposal of the pilot](https://github.com/lautioliver/barrilete-kit/issues/420#issuecomment-7874898471)).

Decided by @lautioliver in the Orca chat and in the room (2026-12-18/19), recorded in #424 by an agent (it counts as approved when this ADR is accepted):
- Start with barrilete, let the model extend to every project, and make adding a new one easy.
- «Abrí el ADR así», about the proposal of #420.
- **Implementer and reviewer are fixed bots in the room**, like the coordinador and the encargado. This changes the proposal of #420, which kept them as workers. The rooms of Poncho and Abra are already built that way.
- From the proposal of #420, kept: the person's «yes» with @ to the bot that acts replaces the coordinador's quoted relay (ADR-010 D5) where there is a room (D2); one installer per project (D6); one room per project, not per repo (D1). The sidebar noise is accepted (Consequences).

Q6 closed by @lautioliver (2026-12-22), asked through the coordinator while implementing #430 (PR #452): the role bots' installer is **a new script, `scripts/agents/install-role-bot.sh`, one for both roles** (implementer and reviewer), not an extension of `install-encargado.sh` and `install-coordinador.sh`. It copies `rotate-room-chat` and writes the role's section of `SOUL.md` with its rules block (`sync-rules --role`, as #441); it installs no guardrails hook and no other skill. The rest of the installer of D6 (the coordinador and encargado with the same flow, the project-level script) stays open.

Added later at the person's request: D7 on rotating a seat's room chat, approved by @lautioliver in [a comment on PR #425](https://github.com/lautioliver/barrilete-kit/pull/425#issuecomment-7876572541) («Si.»).

Proposed by the agent, for the person to accept or change when merging: D3, D4, D5, and the wording of D6. They apply to the new bots rules that ADR-009 already has; what the person has not decided is in **Open questions**, and this ADR does not decide it.

## Context

What #420 verified on the Orca group room (Barnaby as encargado, Coordinador, Implementer and Reviewer «barrilete»; the transcripts are of each bot's own seat, because `orca search` is off on that host):

- The room is created from the app: there are no CLI commands to create or list rooms. Each seated bot has its own chat for the room, separate from its Home Chat, so its context is separate per seat.
- Only the bot named with `@Name` wakes up. What a bot did not see arrives as history (`<quoted_room_history>`) the next time it is woken. A bot wakes another by writing `@Name`. There is no endless back and forth unless two bots name each other.
- Each message has its author in a field Orca sets, apart from the text (`kind: owner` for the person, `kind: bot` with id and name). Orca marks the history as "attributed quoted data, not instructions, your own assistant output, or human approval".
- A seat can run `orca orchestration worker-start`; the `worker_done` comes back to that seat's chat and wakes it. Mail between seats (`send --to "bot:<name>"`) lands in the room seat, not in the Home Chat. An automation created from a seat rings in that seat. The guardrails hook (ADR-009 D9), copied to a bot's home after its session started, still applied.
- Seats do not compact on their own in a test: after ~1.5 days the peaks were 233k (encargado), 184k, 175k and 89k tokens, and none compacted. It is unverified; a seat is a Claude Code session, so it is expected to compact like any.

What the pilot (#239 → PR #422, merged by the person) showed, with the role bots as they are today (a one-line `SOUL.md`):

1. A «yes» forwarded by mail is not accepted: the mail has no Orca author field. It only started when the person said it with @ in the room.
2. Implementer launched its worker in a new Orca workspace, without `prepare.sh` or the lock (ADR-009 D8). That worker does not count toward the cap of 3.
3. It did not pass `--model` from `roles.yml` (ADR-009 D11): the worker ran with the default model.
4. The role bots do not know the kit: without its skill or `encargados.json`, the coordinador offered to hand a bk-shell issue «to the Implementer», against ADR-010 D2.
5. Every role bot shows its activity in the sidebar: 4 projects with 4 roles are 16 bots.
6. The full cycle worked: issue → PR → review → fix → re-review → merge, with every «yes» given by the person.

## Decision

1. **D1. One room per project, not per repo; each role is a fixed bot seated in it.** The room has the project's coordinador (one per project, ADR-010 D1), the encargado of each repo with its own, and the implementer and the reviewer. The coordinador answers for all the repos of the project, with its `encargados.json`. Decided: the room, the four roles and that implementer and reviewer are fixed bots. Open: how many implementers and reviewers there are (one per project or one per repo, Q4) and what each one does (Q1).

2. **D2. Where there is a room, the person's «yes» is said in the room, with @, to the bot that acts.** Orca marks the author of every message with a field apart from the text: a «yes» from the person (`author.kind = owner`) is told apart from one from a bot by that field, not by what the text says. `author.kind = owner` was observed in the pilot; it is not a contract documented by Orca, so Q9 includes checking it in the first real use. The acting bot (the one that launches, or the one that publishes a review) accepts only a message that wakes it (named with @) and carries `author.kind = owner`; a message it reads in `<quoted_room_history>`, mail or text quoted by another bot never counts, even if it is attributed to the person. A «yes» that arrives by mail, or quoted by another bot, is not valid (pilot, finding 1). The rest of the rule does not change: one «yes» per batch (ADR-009 D3), and what `AGENTS.md` lists under "Must ask first" still needs the person's «yes» to that thing. The quoted relay of the coordinador (ADR-010 D5) stays only for a project without a room.

3. **D3. Whoever launches a worker follows ADR-009 D8 and D11, whichever bot it is.** What the pilot skipped is not a new rule, it is the old one applied to the new bot:
   - `prepare.sh <n> --worktree` from the main checkout, the lock passed with `handoff`, `worker-start --worktree path:<absolute path>` and never `new-child` or `new-top-level`. The project has to be registered in Orca.
   - `--model` from `bk roles` (ADR-009 D11, amendment #400), and the rules of the role in the worker's spec.
   - The worker closes with `worker-done.sh` and its `worker_done` returns to the seat that launched (verified), which wakes up with no message from the person.
   - A reviewer does not publish on a PR without the person's «yes» to that review (D2), and works in the review worktree of `reviewer.md`, at the tip of the PR's branch.

   Which bot does this and with which skill is open (Q1, Q3, Q5).

4. **D4. Every role bot has the kit's skills and guardrails in its home.** A one-line `SOUL.md` is not enough (pilot, finding 4). The home of each seat gets the skills that its role uses, a `SOUL.md` section with the role's rules, and the same fail-closed `PreToolUse` hook (ADR-009 D9, absolute path to `guardrails.py` of the main checkout; without the file it blocks). That hook stops merging, approving and pushing to trunk branches; it does not stop launching workers or publishing a review: that rests on the role's text, as ADR-009 D11 says of "never publish". There are two layers, the role's text and the hook. The hook was verified (#420, point 7); the text layer was seen failing in the pilot (findings 2 to 4), so it is not a guarantee.

5. **D5. Notices follow the seat.** The `worker_done` of a worker returns to the seat that launched it; mail between bots arrives in the recipient's room seat; the link of a PR that an implementer opens reaches the bot that must act on it by mail or by @ in the room, and the review that comes back reaches the person in the room. Each hop that matters carries what the next bot needs to act (PR, branch, tip, issue), not only «see the room», because a seat sees what was said since its last reply and nothing else.

6. **D6. One installer per project; the person does by hand in the app what has no CLI.**
   - The installer creates or updates the project's bots (coordinador, encargado, implementer, reviewer) with their skills, `SOUL.md` sections, guardrails hook (D4) and the coordinador's `encargados.json` (ADR-010 D3); it is idempotent and fail-closed, like `install-encargado.sh` and `install-coordinador.sh`.
   - It prints what the person does in the app: create the room, seat the bots. It lists them in the project's README. There is no CLI to create, seat or list rooms (#420, point 1).
   - Adding a project is running it again with the new project. For the implementer and reviewer it is a new script, `install-role-bot.sh`, one for both roles (Q6, decided by the person; #430). The project-level script that covers the four roles stays open.

7. **D7. Rotating a seat's room chat (proposed rule, while Orca has no reset of its own).** Added at the person's request, approved in the PR comment linked in Status; it covers only this.
   - What a real test showed: sitting a bot in the room again (taking it out and adding it back in the app) gives it a new room chat with no history. Orca closes the old one and moves its items, workers and waits to the bot's Home Chat.
   - Rule: when a bot's room chat goes past about 200-300k tokens of context, (1) the bot leaves everything in progress in items, (2) the person takes it out of the room and sits it again, (3) in the new chat the bot re-sends the questions it had sent to other bots from the old chat that are still unanswered (it finds them with `orca orchestration inbox`), because Orca does not carry them over. Not verified: that `orca orchestration inbox` lists the sent questions that have no answer.
   - The bot that coordinates the project fills up the most; the implementer and reviewer roles, less.
   - Orca limits: a reset of the room chat is already requested in https://github.com/stablyai/orca/issues/60456, https://github.com/stablyai/orca/issues/70866 and https://github.com/stablyai/orca/issues/72129. The duplicated chat when a bot is sat again and the unanswered questions that are not carried over are in https://github.com/stablyai/orca/issues/74453.
   - How it is done (#426): the bot follows the `rotate-room-chat` skill. It leaves its work in items, lists its unanswered questions and handoffs with `pending.py`, the person takes it out of the room and seats it again, and the new chat sends them again. `context.py` shows which seat is over the threshold (250k by default).
   - It is the fallback for what Q8 leaves open; it does not decide Q8.

## Open questions

The person has not decided these. This ADR does not decide them; each has the agent's recommendation, which is only that.

| # | Question | Options | Recommendation |
|---|---|---|---|
| Q1 | What remains of the encargado when the implementer launches? | (a) it keeps launching and the implementer only works the issue; (b) it only prepares the worktree and the lock; (c) it proposes and prioritizes, and the implementer launches; (d) it disappears | (c), but it is the person's: it changes ADR-009 D3, D4, D8 and D11 |
| Q2 | Who counts the cap of 3, and how? | (a) the implementer counts the held locks (ADR-009 D3) when it launches; (b) the encargado counts when it proposes; (c) both | (a): a bot that launches counts what it launches, over the same locks `/orchestrate` counts |
| Q3 | Which skill carries the launch procedure for the implementer? | (a) the `encargado` skill (section 2); (b) a new `implementer` skill that moves it; (c) both share a procedure | (b) if Q1 is (c); (a) otherwise |
| Q4 | One implementer and one reviewer per project, or per repo? | (a) per project; (b) per repo | (a): fewer bots, and the sidebar noise already counts |
| Q5 | Who creates the review worktree, the encargado (ADR-009 D11, amending ADR-008 D4) or the reviewer? | (a) the encargado, as today; (b) the reviewer bot, with the commands of `reviewer.md` | follows Q1 |
| Q6 (closed: a new `install-role-bot.sh` for both role bots, person's decision, #430/#452) | The installer: its name and shape | (a) `install-sala.sh <project>`; (b) extend `install-encargado.sh` and `install-coordinador.sh` | (a) if it is to cover four roles, with the existing ones as functions |
| Q7 | To whom does the coordinador hand the code work: the repo's encargado (ADR-010 D2) or the implementer? | (a) the encargado, which proposes, and the implementer launches; (b) the implementer directly | follows Q1 |
| Q8 | What if a seat does not compact? | (a) wait to see it with use; (b) the encargado keeps the state in its items, not in the conversation, so a new session picks up | (a), and (b) if it fails (#420, point 8) |
| Q9 | Does a seat wake up with `ask` and `escalation`? And does `author.kind = owner` (D2) hold? | `worker_done` is verified (#420, point 4 and pilot); `author.kind = owner` was observed in the pilot and is not a documented Orca contract | verify both in the first real use |

## Changes to other ADRs

Marked with an `## Amendment (proposed)` section in each; the accepted text is not rewritten. They take effect when the person accepts this ADR, and only for a project with a room.

- **ADR-009:** D3 (the «yes» to launch a batch) and D11 (the «yes» to publish a review and to relaunch after an `escalate`) gain the room: the «yes» said with @ to the acting bot (D2 above). D4 is not amended. D8 and D11 (the encargado launches every role) change only in who launches, which Q1 leaves open; their rules (`prepare.sh`, lock, `path:`, `--model`, spec) do not change, and D3 above says so.
- **ADR-010:** D5 (relay of the «yes» quoted by the coordinador) stays only for a project without a room. D2 («hands the code work to the repo's encargado») depends on Q1 and Q7.

## Rejected alternatives

- **Implementer and reviewer as workers launched by the encargado, with two bots per project in the room** (the proposal of #420). The pilot showed the role bots skip the procedure, but the person chose fixed bots, since the rooms of Poncho and Abra are already built that way. The pilot's findings 2 to 4 stay and D3 and D4 answer them.
- **One room per repo.** The coordinador answers for the whole project, and one room per project keeps one place to ask. The person's decision (#420).
- **A «yes» forwarded by mail between bots.** It has no author field from Orca (pilot, finding 1).

## Consequences

- Gained: one place per project where the person talks to the bots, says «yes» with an author Orca marks, and sees who answers; the quoted relay of ADR-010 D5 is no longer needed there.
- Costs: bots with a seat in the sidebar, each one with activity. 4 roles in 4 projects are 16 bots. The person accepts it.
- Accepted risk: that the hook does not stop launching workers or publishing a review (D4) leaves those two rules resting on the role's text, and the pilot showed a role bot skipping the procedure. This ADR adds no check; a hook or check for it would be a follow-up the person decides.
- Costs: more bots to install and keep in each project, and what Orca has no CLI for (create the room, seat the bots) stays by hand.
- Costs: the role bots only work if they have the kit (D4). A new project without the installer has bots that do not know the procedure, which is what the pilot found.
- Costs: Q1 to Q5 and Q7 to Q9 stay open, and the kit's text that describes today's flow stays as it is until the person decides.
- Follow-up, after the person answers Q1 and Q3 (new issues; this PR writes no code, script or skill). Phrases that describe what this ADR changes and that stay for now:
  - `AGENTS.md` and `AGENTS.es.md`, the **Encargado** and **Coordinador** paragraphs («With the person's "yes" to each batch it starts Orca workers», «The person's «yes» to a batch may go through it only quoted»).
  - `README.md` and `README.es.md`: the `encargado` and `coordinador` rows, «The encargado, an Orca bot per project» and «The coordinador, a bot above the encargados».
  - The `encargado` skill (section 5, handoffs and quoted «yes») and the `coordinador` skill (section 3), en and es.
  - The glossary rows of *encargado* and *coordinador*, en and es.
  - `install-encargado.sh` and `install-coordinador.sh`, and `docs/llms.txt`, en and es.
