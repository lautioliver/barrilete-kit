# ADR-012 — Agent memory and learning on Orca

## Status

Proposed. It is accepted when @lautioliver merges the PR that adds it.

Origin: lautioliver/barrilete-kit#438, from a task of the coordinador (2026-12-21).

Decided by @lautioliver in the Barrilete Group room of Orca, in messages to the Coordinador barrilete (2026-12-20, according to the coordinador), passed on to the agent in the coordinador's task of 2026-12-21 and written down in Barnaby's memory. Their words: «toda la estructura de barrilete, o sea, el workspace va a ser manejada por lo que tiene orca ... bk-shell como barrilete-workspace quedan deprecados, ya que no se van a utilizar» and «Arranquemos con el ADR, el vault de obsidian lo dejamos todo va a vivir en repositorios». Those room messages cannot be linked (no Orca item or event holds them, and they are not on GitHub), so D4's link requirement cannot be met here: D1 and D2 count as confirmed when @lautioliver accepts this ADR by merging it. The decisions:
- Orca runs all of barrilete's work.
- bk-shell and barrilete-workspace are deprecated.
- The Obsidian vault is dropped: rules, memory and learning live in repositories.

Proposed by the agent, for the person to accept or change when merging: D3 (the requirement every option must meet), D4 (what counts as shared memory and its format), D5 (what any replacement of `bk learn` keeps) and the amendments of D6, which follow from D1 and D2. What the person has not decided is in **Open questions**, and this ADR does not decide it. Renaming or archiving repos is out of scope.

## Context

How rules, memory and learning reach the agents today (checked on 2026-12-21):

- **Global rules.** `~/.claude/CLAUDE.md` imports `~/.claude/barrilete-lessons.md`, a link to `agents/INDEX.md` of the vault, which `bk learn` generates from the vault's accepted lessons. Each Orca Claude profile has its own home whose `CLAUDE.md` imports `~/.claude/CLAUDE.md`, so the lessons reach every bot and worker, but only on this machine. According to the task that started this ADR, nothing has entered the vault since 2026-12-04; `INDEX.md` was last written on 2026-12-06, is no longer updated and still asks for `bk handoff`. ADR-006 D9 already said the global `CLAUDE.md` would stop importing lessons; it never happened.
- **Rules in a project.** `.barrilete/rules.lock` pins `lautioliver/barrilete-rules` to a SHA, and `scripts/agents/sync-rules` generates from it the `applies_to: *` rules in `AGENTS.md`, each role's rules in `.claude/agents/<role>.md`, `.barrilete/checks.json` and the copy of `classes.yml` (ADR-006 D7, D9). A session or worker in a project checkout reads them; CI checks them with `sync-rules --check`.
- **An Orca bot's home** (`~/.orca/bots/<name>/`). Orca writes its `AGENTS.md`, `CLAUDE.md` and `bot.json` and replaces any edit. The kit only writes the `SOUL.md` sections, the skills and the hook of its installers (ADR-009 D7, D9; ADR-011 D4, D6). No rule of `barrilete-rules` reaches a bot's home except through the global `CLAUDE.md` above.
- **Memory.** Each bot keeps its own `MEMORY.md` (one line per fact; Orca manages it, `orca bot memory forget`), and each Claude Code profile keeps its own auto-memory per project. The same decision of the person ends up written in several of them, or in only one: on 2026-12-21 the decisions of this ADR were in Barnaby's `MEMORY.md` and in no other bot's. Nothing is reviewed, versioned or shared between machines.
- **Learning.** The ADR-007 store is in the kit: `verify.py` writes `check_run`, `guardrails.py` writes the `guardrail-block` deviation, and `task_events.py` writes `task_end` only with `BK_TASK_DIR`. The rest lived in `bk learn` (barrilete-workspace): the other deviation types (read from Claude Code transcripts), review findings, the pattern that proposes a rule (3 in 14 days), the proposals and the per-cell report (`bk learn effect`).
- **Orca workers carry no `BK_TASK_DIR` and no model variable.** `learning.py` takes `task_id`, `role` and `pr` from the `task.json` of `BK_TASK_DIR`, and `model` from `BK_MODEL` or `BARRILETE_MODEL`, which `bk` exports. Under Orca there is none of them (checked in an Orca worker on 2026-12-21), so work launched from Orca leaves no `task_end` and no `rules_ref` (ADR-007 D6), no `task_id`, and every event it does leave (`check_run`, `guardrail-block`) says `"model": "unknown"`. ADR-007 D5 measures per cell, rule × model × harness, so those events do not count towards any cell. `harness` still works for Claude Code (`CLAUDECODE=1`); another harness writes `unknown` without `BK_HARNESS`.
- **What Orca offers** (checked with `orca automations trigger-options` and `orca automations create --help`): automations that run as a bot, on a schedule (`--trigger weekly`) or on a GitHub event (`--on github.pr_merged`, `github.review`, `github.ci_failed`…).
- **The issues that still count** were moved to the kit: #431 (proposals per project, from barrilete-workspace#12), #432 (per-cell report, from #13), #433 (A/B over the git history, from #14), #434 (mapped deviations per cell, from #20), #435 (human approval and hooks per harness, from #37), #436 (CI `startup_failure`, from #142) and #437 (`bk learn` with classes and proposals, from bk-shell#19). In the kit they join #260 and #261 (phases 2 and 4 of ADR-006) and the epic #321 (ADR-007).

## Decision

1. **D1. Orca runs all of barrilete's work; bk-shell and barrilete-workspace are deprecated.** Decided by the person. Here it means: nothing about rules, memory or learning is built on `bk` any more. `bk learn`, `bk lessons`, `bk learn effect` and `bk handoff` have no successor inside `bk`, and the issues that still count are in the kit (Context). The kit's other dependencies on `bk` (ADR-004, ADR-005, `bk roles` in ADR-009 D11, the `handoff-con-bk-handoff` rule) are not touched by this ADR: Consequences lists them.

2. **D2. The vault is dropped.** Decided by the person. Nothing reads it or writes it, neither as a source nor as a view: ADR-007 D1 kept it as a personal view and as a legacy source, and both go away (D6). What is already in it is not migrated: the accepted lessons are in `barrilete-rules` since phase 1 of ADR-006, and ADR-007 D1 did not migrate events. What depends on it on the person's machine, `~/.claude/barrilete-lessons.md` and its import in `~/.claude/CLAUDE.md`, is removed by the person once the rules reach the bots by the way Q1 chooses, so no bot is left without rules in between. The kit does not write in the person's home.

3. **D3. Global context: one source, pinned per project, and each consumer gets a generated copy.**
   - The only source of rules is `barrilete-rules` at the SHA of the project's `.barrilete/rules.lock`, plus the project's `.barrilete/rules/` (ADR-006 D2, D7, unchanged). No file outside a repo is a source of rules.
   - What already works does not change: a session or worker in a project checkout reads the `AGENTS.md` block and `.claude/agents/<role>.md`.
   - What is missing is the home of an Orca bot (Context). Whatever way Q1 chooses has to meet this: the bot receives the same version the project pins (the same `rules.lock` SHA), from the project's checkout and not from a machine's personal files, and updating it is running something idempotent again after the PR that moves the lock, never editing a home by hand.
   - A rule with a role a bot does not have in `applies_to` (today `barrilete-rules` knows `implementer`, `reviewer` and `*`) only reaches it through `*`. Giving the coordinador and the encargado their own `applies_to` values is a PR to `barrilete-rules`, not this ADR.
   - A session outside any project with the kit loses the global rules. ADR-006 already accepted that risk (Consequences); with D2 it happens.

4. **D4. A project's shared memory: facts in a repo; each bot's state, in its `MEMORY.md`.** Where they live is Q2 and how they are written is Q3.
   - **Shared**, of every bot of a project: (a) decisions of the person; (b) conventions of the project that are not yet in `AGENTS.md`, a skill or an ADR; (c) lessons that are not yet rules.
   - **Not shared**, it stays in each bot's `MEMORY.md`: its own state (items, the PRs its workers reported and the tips it wrote down, ADR-009 amendment #400) and what only concerns that seat.
   - **Never:** secrets, text of transcripts, client data.
   - **Format:** one fact per file, with a frontmatter of `id` (slug), `type` (`decision` · `convention` · `lesson`), `date` and `source`, and the fact in one or two lines below. In a `decision`, `source` is a link to the person's own words (a comment on an issue or a PR, a room message); without it the fact is not written: a bot never records a decision attributed to the person that it cannot show.
   - **One source per fact.** When a fact becomes a rule, a line of `AGENTS.md`, a skill or an ADR, it leaves the memory.
   - **Reading:** the same way as the rules (Q1): the bot receives the index of its project's facts and reads the whole fact in the repo's checkout.
   - The kit does not write any bot's `MEMORY.md`: Orca manages it.

5. **D5. The capture of deviations and rule proposals moves to the kit, without `bk learn`.** Who captures is Q4.
   - What does not change: the store and the event (ADR-007 D2, D3), proposals go to the project first through a PR the person merges (ADR-007 D4), the per-cell measurement with 20 rounds (ADR-007 D5), and the emitters already in the kit (`verify.py`, `guardrails.py`, `task_events.py`).
   - What has to be replaced: the `finding` events from reviews, the deviation types that came from transcripts, the pattern that proposes a rule, the proposal itself and the per-cell report (#432, #434). Plus what Orca leaves without a source: `task_end`, `rules_ref`, `task_id` and `model` from an Orca worker (Context, Q5).
   - Whatever replaces it writes only with `scripts/agents/learning.py` (only metadata, ADR-007 D3), proposes only through a PR, and its code lives in the kit (`scripts/agents/`), because barrilete-workspace is deprecated. An Orca automation may run a command of the kit, but holds none of the logic: its prompt only says which command to run and where, so the logic is versioned and reviewed with the kit.

6. **D6. Amendments to ADR-006 and ADR-007.** In each, an `## Amendment (proposed) 2026-12-21 (#438)` section; the accepted text is not rewritten. They take effect when the person accepts this ADR.
   - **ADR-006:** D1 (the vault and `bk learn`), D4 (who uses the tag), D9 (when the import of the global `CLAUDE.md` goes away), D11 phases 2 and 3, the third open question and the `bk` issue of Consequences.
   - **ADR-007:** D1 (the vault view and its legacy read are removed), D3 (where the list of deviation types lives), D4 (who proposes), D5 (who makes the report) and the issues of Consequences. D6 does not change: its amendment only records that Orca work leaves no `rules_ref` and points to Q5.

## Open questions

The person has not decided these. This ADR does not decide them; each has the agent's recommendation, which is only that.

| # | Question | Options | Recommendation |
|---|---|---|---|
| Q1 | How do the rules (and the memory index, D4) reach an Orca bot's home? | (a) the installers (`install-encargado.sh`, `install-coordinador.sh` and the one of ADR-011 D6) copy the role's generated block from the project's main checkout into the bot's `SOUL.md` section, and are run again after each PR that moves the lock; (b) `sync-rules` gains an output for bot homes that the installers call; (c) the `SOUL.md` section only points to the `AGENTS.md` and `.claude/agents/<role>.md` of the main checkout, and the bot reads them when it starts, with no copy | (a): a copy pinned to the lock, like a subagent's, and the installers are already idempotent; (b) if (a) duplicates logic of `sync-rules`. (c) depends on the bot reading them every time it starts. Nothing checks that, and it is a risk: in the pilot of ADR-011 the role bots skipped procedure their `SOUL.md` only pointed to (findings 2 to 4), though no finding measured reading files at start |
| Q2 | Where does the shared memory live? | (a) `barrilete-rules`, a folder per project: one repo, but public, so a client project's decisions would be public; (b) a new private repo, a folder per project (its name is out of scope); (c) each project's repo, `.barrilete/memory/`: with the code, but a project with several repos (ADR-011 D1) has to pick one | (b): the unit is the project, not the repo (ADR-011 D1), and `barrilete-rules` is public |
| Q3 | How is a fact written? | (a) a PR that the person merges, one per batch (like the rules); (b) a data branch written by a script without a PR (like `agents/learning`), which the person prunes; (c) straight to the trunk branch | (a): a fact reaches the context of every bot, so a wrong or injected one spreads; (b) leaves text the person did not see in all of them; (c) breaks "nothing into the trunk without a PR" |
| Q4 | Who captures the findings and proposes rules? | (a) the reviewer bot of each room, when it publishes a review: one `finding` per tagged finding with `learning.py emit finding`; (b) an Orca automation on a bot, `--on github.pr_merged` of the project's repos, that runs a kit command (D5) which reads the merged PR's reviews and emits their findings; (c) (a) for the findings, plus a weekly automation (`--trigger weekly`) that runs the report command of Q6 and, when a class repeats, opens the proposal's PR in `.barrilete/rules/`. (b) and (c) need a bot whose GitHub connector is signed in (`orca bot connectors --offer github`): the `github.*` events and opening the PR go through it | (c): the reviewer has the class in hand (ADR-006 D4), and only something that looks at many reviews can see a pattern |
| Q5 | Under Orca, where do `task_end`, `rules_ref`, `task_id`, `model` and the transcript deviations come from? | `task_end`: (a) `worker-done.sh` emits it with the worker's result; (b) none. `rules_ref` and `task_id`: (a) also from `worker-done.sh`, with the worker's role and Orca task id. This needs a change to `learning.py`, whose `emit` rejects both fields today (exit 64; they only come from `task.json`), and an amendment of ADR-007 D6, which keeps `rules_ref` for `bk` agents; (b) none. `model`: (a) the encargado always starts workers with `orca orchestration worker-start --model <id>`, and the same id reaches `learning.py` in a variable it reads (a change to `learning.py` and to the worker's launch: Orca exports no model variable today); (b) none, and the events from Orca stay `unknown`, outside every ADR-007 D5 cell. Transcript deviations (`user-correction`, `interrupt`…): (a) dropped; (b) an adapter that reads the Orca chats | `worker-done.sh` emits `task_end`, `rules_ref` and `task_id` (it is already the worker's last command, kit/ADR-009 amendment #392), with the `learning.py` change and the ADR-007 D6 amendment that requires; `model` by (a), since without it nothing from Orca is measured; the transcript deviations are dropped until a rule needs them |
| Q6 | Who runs the per-cell report (#432, #434) and the A/B (#433), and when? Either way they are a kit command next to `learning.py` (D5) | (a) the person, on demand; (b) the weekly automation of Q4 (c), which also proposes; (c) both | (c): the person can look at a cell whenever they want, and the proposals need the report to run on a schedule |

## Rejected alternatives

- **Keeping the vault as a personal view** (ADR-007 D1). The person dropped it (D2).
- **Keeping `bk learn` running until something replaces it.** barrilete-workspace is deprecated, and the vault no longer receives anything (Context).
- **A file of rules generated in the person's `~/.claude/` from the lock.** It is today's model without the vault: it still depends on one machine and on one user's profiles.
- **Each bot's `MEMORY.md` as the shared memory**, copying a fact by mail to the others. Each copy can drift, nobody reviews it and it does not leave the machine.
- **The shared memory in the learning store.** The event has no text fields by design (ADR-007 D3), and a memory fact is text.

## Consequences

- **Gained:** one source for each thing (rules in `barrilete-rules`, facts in one repo, learning in the project's store), none bound to a machine; a bot receives the rules the project pins; decisions of the person are written once, with a link to their words.
- **Costs:** the bots' homes have to be updated after each lock PR (Q1); the shared memory adds a repo or a folder and PRs to review (Q2, Q3); what `bk learn` did has to be rebuilt in the kit (Q4 to Q6).
- **Risk:** until Q1 is in place, the bots keep receiving the frozen `INDEX.md`, which still asks for `bk handoff`. D2 keeps the import until then on purpose: a frozen list is better than none.
- **Risk:** a fact injected into the shared memory reaches every bot of the project. Q3 decides how much review it gets.
- **Follow-up, once the person answers Q1 to Q6** (new issues; this PR writes no code, script or skill):
  - Q1: the installers, or `sync-rules`, and running them in every bot home; then the person removes `~/.claude/barrilete-lessons.md` and its import.
  - Q2 and Q3: the memory repo or folder, its format check, and moving the shared facts of each bot's `MEMORY.md` there.
  - Q4 to Q6: #431, #432, #433, #434 and #437, rewritten without `bk`; `worker-done.sh`, `learning.py` and the launch of workers if Q5 is (a).
  - In `barrilete-rules`: the rule `handoff-con-bk-handoff` (it depends on `bk`), the header of `classes.yml` that names `bk learn`, and `applies_to` values for the coordinador and the encargado (D3).
  - The kit's other dependencies on `bk` (ADR-004, ADR-005, `bk done` and `BK_TASK_DIR` in the skills, `bk roles` in ADR-009 D11): out of this ADR, they need their own issue.
- **Phrases fixed in this PR:** `AGENTS.md` and `AGENTS.es.md` (who reads `check_run`), the `review-pr` skill (who reads the tag), the page of the learning event, en and es (who measures and who writes `finding`), and the indexes. The phrases left as they are, and why, are listed in the PR.
