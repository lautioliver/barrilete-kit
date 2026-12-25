# ADR-012 — Agent memory and learning on Orca

## Status

Proposed. It is accepted when @lautioliver merges the PR that adds it.

Origin: lautioliver/barrilete-kit#438, from a task of the coordinador (2026-12-21).

Decided by @lautioliver in the Barrilete Group room of Orca, in messages to the Coordinador barrilete (2026-12-20, according to the coordinador), passed on to the agent in the coordinador's task of 2026-12-21 and written down in Barnaby's memory. Their words: «toda la estructura de barrilete, o sea, el workspace va a ser manejada por lo que tiene orca ... bk-shell como barrilete-workspace quedan deprecados, ya que no se van a utilizar» and «Arranquemos con el ADR, el vault de obsidian lo dejamos todo va a vivir en repositorios». Those room messages cannot be linked (no Orca item or event holds them, and they are not on GitHub), so D4's link requirement cannot be met here: D1 and D2 count as confirmed when @lautioliver accepts this ADR by merging it. The decisions:
- Orca runs all of barrilete's work.
- bk-shell and barrilete-workspace are deprecated.
- The Obsidian vault is dropped: rules, memory and learning live in repositories.

Decided by @lautioliver on 2026-12-21, in Barnaby's item 53, answering the six questions the first version of this ADR left open: Q1 (a) in event e1284; Q1 to Q5 recorded in event e1286 as 1a, 2b, 3a, 4c and yes to 5; Q6 (c), both, in event e1288. Each answer is the option this ADR recommended. They are D7 to D12 below; the options not chosen are in **Rejected alternatives**.

Proposed by the agent, for the person to accept or change when merging: D3 (the requirement every way of reaching a bot must meet), D4 (what counts as shared memory and its format), D5 (what any replacement of `bk learn` keeps), the details D7 to D12 add to the person's answers (marked there) and the amendments of D6, which follow from D1, D2 and D7 to D12. Renaming or archiving repos is out of scope, and so is the name of the memory repo (D8).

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

2. **D2. The vault is dropped.** Decided by the person. Nothing reads it or writes it, neither as a source nor as a view: ADR-007 D1 kept it as a personal view and as a legacy source, and both go away (D6). What is already in it is not migrated: the accepted lessons are in `barrilete-rules` since phase 1 of ADR-006, and ADR-007 D1 did not migrate events. What depends on it on the person's machine, `~/.claude/barrilete-lessons.md` and its import in `~/.claude/CLAUDE.md`, is removed by the person once the rules reach the bots by the way D7 chooses, so no bot is left without rules in between. The kit does not write in the person's home.

3. **D3. Global context: one source, pinned per project, and each consumer gets a generated copy.**
   - The only source of rules is `barrilete-rules` at the SHA of the project's `.barrilete/rules.lock`, plus the project's `.barrilete/rules/` (ADR-006 D2, D7, unchanged). No file outside a repo is a source of rules.
   - What already works does not change: a session or worker in a project checkout reads the `AGENTS.md` block and `.claude/agents/<role>.md`.
   - What is missing is the home of an Orca bot (Context). The way D7 chooses has to meet this: the bot receives the same version the project pins (the same `rules.lock` SHA), from the project's checkout and not from a machine's personal files, and updating it is running something idempotent again after the PR that moves the lock, never editing a home by hand.
   - A rule with a role a bot does not have in `applies_to` (today `barrilete-rules` knows `implementer`, `reviewer` and `*`) only reaches it through `*`. Giving the coordinador and the encargado their own `applies_to` values is a PR to `barrilete-rules`, not this ADR.
   - A session outside any project with the kit loses the global rules. ADR-006 already accepted that risk (Consequences); with D2 it happens.

4. **D4. A project's shared memory: facts in a repo; each bot's state, in its `MEMORY.md`.** Where they live is D8 and how they are written is D9.
   - **Shared**, of every bot of a project: (a) decisions of the person; (b) conventions of the project that are not yet in `AGENTS.md`, a skill or an ADR; (c) lessons that are not yet rules.
   - **Not shared**, it stays in each bot's `MEMORY.md`: its own state (items, the PRs its workers reported and the tips it wrote down, ADR-009 amendment #400) and what only concerns that seat.
   - **Never:** secrets, text of transcripts, client data.
   - **Format:** one fact per file, with a frontmatter of `id` (slug), `type` (`decision` · `convention` · `lesson`), `date` and `source`, and the fact in one or two lines below. In a `decision`, `source` is a link to the person's own words (a comment on an issue or a PR, a room message); without it the fact is not written: a bot never records a decision attributed to the person that it cannot show.
   - **One source per fact.** When a fact becomes a rule, a line of `AGENTS.md`, a skill or an ADR, it leaves the memory.
   - **Reading:** the same way as the rules (D7): the bot receives the index of its project's facts and reads the whole fact in a checkout of the memory repo (D8).
   - The kit does not write any bot's `MEMORY.md`: Orca manages it.

5. **D5. The capture of deviations and rule proposals moves to the kit, without `bk learn`.** Who captures is D10.
   - What does not change: the store and the event (ADR-007 D2, D3), proposals go to the project first through a PR the person merges (ADR-007 D4), the per-cell measurement with 20 rounds (ADR-007 D5), and the emitters already in the kit (`verify.py`, `guardrails.py`, `task_events.py`).
   - What has to be replaced: the `finding` events from reviews, the deviation types that came from transcripts, the pattern that proposes a rule, the proposal itself and the per-cell report (#432, #434). Plus what Orca leaves without a source: `task_end`, `rules_ref`, `task_id` and `model` from an Orca worker (Context, D11).
   - Whatever replaces it writes only with `scripts/agents/learning.py` (only metadata, ADR-007 D3), proposes only through a PR, and its code lives in the kit (`scripts/agents/`), because barrilete-workspace is deprecated. An Orca automation may run a command of the kit, but holds none of the logic: its prompt only says which command to run and where, so the logic is versioned and reviewed with the kit.

6. **D6. Amendments to ADR-006 and ADR-007.** In each, an `## Amendment (proposed) 2026-12-21 (#438)` section; the accepted text is not rewritten. They take effect when the person accepts this ADR.
   - **ADR-006:** D1 (the vault and `bk learn`), D4 (who uses the tag), D9 (when the import of the global `CLAUDE.md` goes away), D11 phases 2 and 3, the third open question and the `bk` issue of Consequences.
   - **ADR-007:** D1 (the vault view and its legacy read are removed), D3 (where the list of deviation types lives), D4 (who proposes), D5 (who makes the report, and where `model` comes from under Orca), D6 (`rules_ref` and `task_id` also from an Orca worker, D11) and the issues of Consequences.

7. **D7. The rules and the memory index reach a bot's home through its installer.** Decided by the person (Q1 (a), event e1284). The installers (`install-encargado.sh`, `install-coordinador.sh` and the one of ADR-011 D6) copy the role's generated block from the project's main checkout, at the `rules.lock` SHA, into the bot's `SOUL.md` section, together with the index of the project's memory facts (D4), and are run again after each PR that moves the lock or merges facts. If the copy ends up duplicating logic of `sync-rules`, the installers call an output of `sync-rules` instead (the agent's addition, from the recommendation). Since the memory lives in its own repo (D8), the installer also needs a checkout of that repo pinned to a SHA, as `rules.lock` pins `barrilete-rules` (the agent's addition; Consequences).

8. **D8. The shared memory lives in a new private repo, one folder per project.** Decided by the person (Q2 (b), event e1286). The unit is the project, not the repo (ADR-011 D1), and `barrilete-rules` is public. Its name is not decided here.

9. **D9. A fact is written by a PR the person merges, one per batch.** Decided by the person (Q3 (a), event e1286), like the rules: a fact reaches the context of every bot, so a wrong or injected one would spread.

10. **D10. The reviewer emits the findings; a weekly automation proposes rules.** Decided by the person (Q4 (c), event e1286). The reviewer bot of each room, when it publishes a review, emits one `finding` per tagged finding with `learning.py emit finding` (it has the class in hand, ADR-006 D4). A weekly Orca automation (`--trigger weekly`) runs the report command of D12 and, when a class repeats, opens the proposal's PR in the project's `.barrilete/rules/` (ADR-007 D4). Per D5, the automation only runs a kit command. It needs a bot whose GitHub connector is signed in (`orca bot connectors --offer github`), since opening the PR goes through it.

11. **D11. Under Orca, `worker-done.sh` emits `task_end`, `rules_ref` and `task_id`, and `model` comes from `worker-start --model`.** Decided by the person (Q5, yes to the recommendation, event e1286).
    - `worker-done.sh`, already the worker's last command (kit/ADR-009 amendment #392), emits `task_end` with the worker's result, and with it `rules_ref` (of the worker's role) and `task_id` (the Orca task id). Today `learning.py emit` rejects both fields (exit 64; they only come from the `task.json` of `BK_TASK_DIR`), so `learning.py` changes, and ADR-007 D6, which kept `rules_ref` for `bk` agents, is amended (D6 above).
    - `model`: the encargado always starts workers with `orca orchestration worker-start --model <id>`, and the same id reaches `learning.py` in a variable it reads. Orca exports none today, so this is a change to `learning.py` and to the worker's launch. Without it, nothing from Orca counts towards an ADR-007 D5 cell.
    - The transcript deviations (`user-correction`, `interrupt`…) are dropped until a rule needs them; no adapter reads the Orca chats.

12. **D12. The per-cell report (#432, #434) and the A/B (#433) are a kit command next to `learning.py` (D5), run both by the person on demand and by the weekly automation of D10.** Decided by the person (Q6 (c), event e1288): the person can look at a cell whenever they want, and the proposals need the report to run on a schedule.

## Rejected alternatives

- **Keeping the vault as a personal view** (ADR-007 D1). The person dropped it (D2).
- **Keeping `bk learn` running until something replaces it.** barrilete-workspace is deprecated, and the vault no longer receives anything (Context).
- **A file of rules generated in the person's `~/.claude/` from the lock.** It is today's model without the vault: it still depends on one machine and on one user's profiles.
- **Q1 (c): the `SOUL.md` section only points to the main checkout's `AGENTS.md` and `.claude/agents/<role>.md`, and the bot reads them at start.** Nothing checks that it does. In the pilot of ADR-011 the role bots skipped procedure their `SOUL.md` only pointed to (findings 2 to 4), though no finding measured reading files at start.
- **Q2 (a): the memory in `barrilete-rules`.** It is public, so a client project's decisions would be public. **Q2 (c): `.barrilete/memory/` in each project's repo.** A project with several repos (ADR-011 D1) would have to pick one.
- **Q3 (b): a data branch written without a PR, pruned by the person.** It leaves in every bot text the person did not see. **Q3 (c): straight to the trunk branch.** It breaks "nothing into the trunk without a PR".
- **Q4 (a) alone, or (b): an automation on `github.pr_merged` that reads the merged PR's reviews.** Neither proposes rules: only something that looks at many reviews can see a pattern, and the reviewer already has the class in hand.
- **Q5 (b): no `task_end`, `rules_ref`, `task_id` or `model` from Orca.** Then nothing launched from Orca is measured. **An adapter that reads the Orca chats for transcript deviations.** Not until a rule needs them.
- **Q6 (a) or (b) alone.** Only on demand leaves the weekly proposals without a report; only the automation leaves the person without a way to look at a cell when they want.
- **Each bot's `MEMORY.md` as the shared memory**, copying a fact by mail to the others. Each copy can drift, nobody reviews it and it does not leave the machine.
- **The shared memory in the learning store.** The event has no text fields by design (ADR-007 D3), and a memory fact is text.

## Consequences

- **Gained:** one source for each thing (rules in `barrilete-rules`, facts in one repo, learning in the project's store), none bound to a machine; a bot receives the rules the project pins; decisions of the person are written once, with a link to their words.
- **Costs:** the bots' homes have to be updated after each lock PR and each merged batch of facts (D7); the shared memory adds a private repo and PRs to review (D8, D9); what `bk learn` did has to be rebuilt in the kit (D10 to D12), and `learning.py` accepts `rules_ref` and `task_id` from `worker-done.sh` (D11).
- **The installer needs a pinned checkout of the memory repo.** D7 copies the memory index into `SOUL.md`, and D8 puts the facts in a repo of their own, not in the project's checkout. So that the bot receives a version someone reviewed, and the same one each time the installer runs (D3), the project pins the memory repo to a SHA the way `.barrilete/rules.lock` pins `barrilete-rules` (a lock file of its own, moved by a PR), and the installer reads that checkout at that SHA. Which file and how the checkout is obtained is a follow-up issue.
- **Risk:** until D7 is in place, the bots keep receiving the frozen `INDEX.md`, which still asks for `bk handoff`. D2 keeps the import until then on purpose: a frozen list is better than none.
- **Risk:** a fact injected into the shared memory reaches every bot of the project. D9 puts a PR the person merges in front of each batch.
- **Follow-up** (new issues; this PR writes no code, script or skill):
  - D7: the installers (or an output of `sync-rules` they call) copy the role's block and the memory index into `SOUL.md`; running them in every bot home; then the person removes `~/.claude/barrilete-lessons.md` and its import.
  - D7 and D8: the memory repo's lock in each project (like `rules.lock`) and the installer reading the memory checkout at that SHA.
  - D8 and D9: the private memory repo, its format check (D4), and moving the shared facts of each bot's `MEMORY.md` there, in PRs per batch.
  - D10 to D12: #431, #432, #433, #434 and #437, rewritten without `bk`; the reviewer emitting `finding`; the weekly automation on a bot with the GitHub connector; `worker-done.sh` emitting `task_end`, `rules_ref` and `task_id`, the `learning.py` change that accepts them and reads the model, and the encargado launching workers with `--model`.
  - In `barrilete-rules`: the rule `handoff-con-bk-handoff` (it depends on `bk`), the header of `classes.yml` that names `bk learn`, and `applies_to` values for the coordinador and the encargado (D3).
  - The kit's other dependencies on `bk` (ADR-004, ADR-005, `bk done` and `BK_TASK_DIR` in the skills, `bk roles` in ADR-009 D11): out of this ADR, they need their own issue.
- **Phrases fixed in this PR:** `AGENTS.md` and `AGENTS.es.md` (who reads `check_run`), the `review-pr` skill (who reads the tag), the page of the learning event, en and es (who measures and who writes `finding`), and the indexes. The phrases left as they are, and why, are listed in the PR.

## Amendment (proposed) 2026-12-21 (#444)

By lautioliver/barrilete-kit#444, **proposed**: it takes effect when @lautioliver accepts it by merging its PR.

- **D10.** "The reviewer bot of each room, when it publishes a review" becomes: whoever publishes the review emits its findings at that moment, be it the encargado after the person's «yes», the reviewer bot of a room or a `review-pr` session. Decided by the person on 2026-12-21 (answering the open question of #444). Reason: under ADR-009 the reviewer worker never publishes, so the reviewer bot is not the only one who does; the same review has to count the same whoever publishes it. The command is `learning.py emit-findings <pr> <review file>`, run once right after `gh pr review` succeeds; a review that is not published writes nothing.

## Amendment (proposed) 2026-12-21 (#440)

By lautioliver/barrilete-kit#440, **proposed**: it takes effect when @lautioliver accepts it by merging its PR.

- **D11.** "In a variable it reads" becomes: in the first line of the file `barrilete-model`, in the git dir of the worker's worktree (`git rev-parse --absolute-git-dir`), which the worker writes as its first step with the model the encargado passed to `worker-start --model`; `learning.py` reads `BK_MODEL`, then `BARRILETE_MODEL`, then that file, and `worker-done.sh --model` overrides it for the `task_end`. Reason: Orca exports no variable, and a variable set by the worker does not reach its hooks (`guardrails.py`) or its later shells, while the git dir is the same for all of them and is never committed.

## Amendment (proposed) 2026-12-21 (#432)

By lautioliver/barrilete-kit#432, **proposed**: it takes effect when @lautioliver accepts it by merging its PR. Decided by the person on 2026-12-21 (answering the open points of #432):

- **D10.** `learning.py emit-findings` also writes one `review` event (only the `pr`) per published review, with or without tagged findings. Reason: a review with no findings leaves no `finding`, and the report needs to count it as a round.
- **D11.** The `task_end` that `worker-done.sh` writes for a `pr <n>` result also carries the `pr`. Reason: it is how the report joins a PR's findings and reviews to the implementer's model, harness and role.
- **D12.** The report is `learning.py report [--html <file>] [--by role]`. A cell is rule × model × harness of the implementer of the PR (`--by role` adds the role); a round is one published review; the rule's `accepted` date is read from its frontmatter, in `barrilete-rules` at the SHA of `rules.lock` (cloned, as `sync-rules` does) or in `.barrilete/rules/`. Under 20 rounds per cell it says "small sample" with no verdict; with 20 or more, "no effect" if the findings per round drop less than 10%. Details in the Report section of the learning event page (docs/agents).

## Amendment (proposed) 2026-12-22 (#455)

By lautioliver/barrilete-kit#455, **proposed**: it takes effect when @lautioliver accepts it by merging its PR. Decided by the person on 2026-12-22 (on #434).

- **D11.** The worker's `task_id` also reaches its other events: the worker writes its Orca task id in the file `barrilete-task-id`, in the git dir of its worktree, as it does with the model. Without `BK_TASK_DIR`, `learning.py` (and so the hooks) takes the `task_id` from there, and `worker-done.sh` removes the file when the task closes. The encargado's launch spec adds the step. Reason: a deviation joins the implementer's task by `task_id`, and an Orca worker had no way to give it to its hooks, so the per-cell report (#432, #434) could only count those deviations.

## Amendment (proposed) 2026-12-23 (#442)

By lautioliver/barrilete-kit#442, **proposed**: it takes effect when @lautioliver accepts it by merging its PR. Decided by the person on 2026-12-23 (answering the open questions of #442):

- **D8.** The memory repo is `lautioliver/barrilete-memory`, private, with one folder per project (`barrilete`, `poncho`, `abra`).
- **D4.** The format check's code, its tests and its CI live in that repo, as `validate.py` lives in `barrilete-rules`, not in the kit.

This settles the name that Status and D8 above leave undecided, and closes the part of the Consequences follow-up "D8 and D9" about the private memory repo and its format check (lautioliver/barrilete-memory#1). Moving the bots' shared facts there, in PRs per batch, stays open. The text above is kept as history.

## Amendment (proposed) 2026-12-23 (#443)

By lautioliver/barrilete-kit#443, **proposed**: it takes effect when @lautioliver accepts it by merging its PR. Decided by the person on 2026-12-23 ([on #443](https://github.com/lautioliver/barrilete-kit/issues/443#issuecomment-8015035021)).

- **D7, D8. The lock and the checkout.** `.barrilete/memory.lock` holds `repo=<owner>/<name>`, `sha=<40 hex>` and `project=<folder of the memory repo>`; `init` does not carry it to a new project. The installers run `scripts/agents/memory-index`, which clones the repo at that SHA into the bot's home, `memory-repo/`, with the machine's git credentials and no token. Without the lock the section has no index and the installer warns; with a lock or a fact that cannot be read, nothing is written. A `memory-repo/` with local changes or commits is not replaced.
- **D4. The index.** One line per fact of the project's folder: its id, its type and the first line of the fact. The bot reads the whole fact in `memory-repo/`.

This settles the "Which file and how the checkout is obtained" that Consequences leaves to a follow-up issue. The text above is kept as history.

## Amendment (proposed) 2026-12-24 (#469)

By lautioliver/barrilete-kit#469, **proposed**: it takes effect when @lautioliver accepts it by merging its PR. The three points were decided by the person on 2026-12-24 in Orca (item 62); how the copy is made (the last point) is the agent's proposal.

- **D4. Size limit.** A fact's line of the index has at most 300 characters and the whole block at most 16 KiB (16384 bytes in UTF-8). Over either, `scripts/agents/memory-index` fails (3, so the installers stop with 67), writes nothing and says which fact or total is over; it never truncates. Every line goes into the context of every bot on every turn. The limit of a line applies to the fact lines; the block's total is measured as it goes into `SOUL.md`, so it includes the path of the bot's `memory-repo/`.
- **D7.** `scripts/agents/memory-index` is a sensitive path (`infra` in `docs/agents-map.json`), like the installers: it decides what text enters each bot's `SOUL.md`. `.barrilete/memory.lock` is not listed: moving it is the normal update (D9).
- **D7, D8. Only the project's folder.** `memory-repo/` holds the regular files of the lock's `project=` folder and nothing else: no `.git`, so no facts, names or history of other projects. This replaces the "clones the repo at that SHA into the bot's home" of the #443 amendment: the whole repo is cloned only into a temporary folder that is removed before the installer writes. The copy records its content, so one with local changes is still not replaced, and a copy made before (a clone of the whole repo) is replaced if it has no local work. Rejected: a partial clone (`--filter=blob:none`) with a sparse checkout, which still brings the trees of every folder (the fact ids of other projects) and the commit history, needs the server to support filters and leaves a repo that expects to fetch what is missing.

The text above is kept as history.
