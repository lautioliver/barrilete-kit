# ADR-010 — The coordinador: one Orca bot per project above the encargados of its repos

## Status

Proposed. It is accepted when @lautioliver merges the PR that adds it.

Origin: lautioliver/barrilete-kit#417, asked by @lautioliver on 2026-12-17.

Decided by @lautioliver in the chat (2026-12-17), in the answers to the issue's open questions:
- One coordinador per project (D1).
- The coordinador knows which encargado belongs to each repo from a file in its home, not from `orca bot list` (D3).
- The cap of 3 implementing at once is counted per encargado, as today; the coordinador launches no workers (D2, D4).

- The person's «yes» can go through the coordinador **only to launch a batch**: it passes their words and never writes a «yes» of its own, and publishing a review, relaunching after an `escalate`, merging, approving and everything under "Must ask first" still need the person's «yes» in the encargado's own chat (D5). This amends ADR-009 D3 and D4 (the question was put to the person through the orchestrator of #417, and this is the answer; round two of #418 narrowed the scope to launching and tied the quote to the coordinador, also decided by the person).

Proposed by the agent, for the person to accept or change when merging: the format of `encargados.json` and the installer (D3, D6).

## Context

- The encargado (ADR-009) handles one project: one main checkout and its worktrees. An organization with several repos (Poncho: `poncho-company-web`, `poncho-company-api`, and more later) ends up with one bot per repo. The person does not want to talk to each one: they want a single bot to ask about everything.
- Orca lets a bot mail another with `orca orchestration send --to bot:<name> --type handoff`: the receiving bot takes it over and answers with `orca orchestration reply`, one or more times, and each answer wakes the sender (Orca 1.4.x, `orca orchestration send --help`).
- Not verified yet: that a handoff from one bot lands well in an encargado's chat and that the encargado answers it. The pilot checks it (see Consequences).

## Decision

1. **D1. One coordinador per project.** The skill is `coordinador`; the bot is called «Coordinador <project>». It covers the repos of one project or organization (Poncho has its own; if abra and barrilete need one, each gets its own). There is no coordinador shared by several projects: each has its own org and its own decisions. A project with a single repo needs no coordinador: its encargado is enough.

2. **D2. It consults and hands over; it launches nothing.**
   - Consult: it answers about any of its repos (issues, PRs, state, code) by reading their main checkouts (read only; it does not switch or pull them) and `gh --repo`. For a longer investigation it may use read-only subagents.
   - Hand over: the code work goes to the repo's encargado with `orca orchestration send --to bot:<encargado> --type handoff`. The encargado proposes, launches and reviews with its own skill (ADR-009).
   - It never runs `worker-start`, creates or switches worktrees, runs `prepare.sh` or edits a checkout. It never merges, approves or publishes on a PR. The guardrails hook (ADR-009 D9) is installed in its home too, as the encargado's is. That hook stops merges, approvals and pushes to trunk branches, not worker launches: that the coordinador launches nothing rests on the skill's text, as ADR-009 D11 says of "never publish".

3. **D3. Which encargado is which comes from a file in its home.**
   - `encargados.json` in the bot's home: `{"project": "…", "repos": [{"repo": "owner/name", "checkout": "/abs/path", "encargado": "<bot name>"}]}`. The coordinador reads it on every wake and does not deduce an encargado from `orca bot list`. A repo that is not in it is not covered.
   - `install-coordinador.sh` writes it (and the skill, the guardrails hook and a section of `SOUL.md`, as `install-encargado.sh` does for the encargado). Adding a repo is creating its encargado and running the installer again with `--repo <owner/name> --checkout <path> --encargado <bot name>`; a repo already in the list is replaced, not repeated.

4. **D4. The cap of 3 is per encargado.** Each encargado keeps its own 3 implementing at once (ADR-009 D3), counted over its repo's worktrees. The coordinador launches no workers and adds nothing to any cap, and nothing is counted across repos.

5. **D5. Decisions stay with the person; the coordinador carries their words, never a «yes» of its own.**
   - The coordinador brings each encargado's results and questions to its own chat, saying which repo they come from.
   - A handoff only asks the encargado to propose; it is not a «yes».
   - The person may give their «yes» to a batch to the coordinador, and it is valid **only to launch** that batch. The coordinador then passes it to the encargado in an `orca orchestration reply`, in the thread of the proposal, that **quotes the person's own words** and says what they answer. It never writes a «yes» of its own, and never summarizes or rewords the person's.
   - The encargado accepts it as the person's «yes» only if: `coordinador.txt` in its home names the bot (written by `install-encargado.sh --coordinador <bot name>`; without the file it accepts no relayed «yes»), the message is a `reply` in the thread of a handoff it received, the `from` field that Orca sets (not the text) is that bot, and the quote says yes to what it proposed. In any other case it launches nothing and asks the person in its own chat. This amends ADR-009 D3 and D4 (see the amendment there).
   - Merging and approving stay impossible for bots (ADR-009 D9, the guardrails hook). Publishing a review on a PR, relaunching after an `escalate` and what `AGENTS.md` lists under "Must ask first" need the person's «yes» in the encargado's own chat: the relay covers launching a batch and nothing else, and the coordinador never answers any of that for the person.

6. **D6. Guardrails and installation.** The installer writes the same fail-closed `PreToolUse` hook in the home (absolute path to `guardrails.py` of the kit checkout it runs from, which has to be a main checkout), never touches `AGENTS.md`, `CLAUDE.md` or `bot.json`, and is idempotent. A `--small` project has no coordinador.

## Changes to other ADRs

**ADR-009** gets an `## Amendment` (2026-12-17) for D3 and D4: the person's «yes» to launch a batch may reach the encargado through the coordinador, quoted word for word and only from the bot in its `coordinador.txt`, and the encargado's "only acts on its workers and on the person" gains that relay and the coordinador's handoffs. The rest does not change: the encargado launches and reviews as before, the cap of 3 and the «yes» per batch are as D3 says, and merging, approving, publishing and the rest of "Must ask first" still need what ADR-009 and `AGENTS.md` ask, and the coordinador never relays any of them.

## Rejected alternatives

- **A coordinador shared by several projects.** Each project has its own org and its own decisions: the person's decision.
- **Deducing the encargado from `orca bot list`.** A name is not a repo; a file is explicit and the installer keeps it.
- **A coordinador that launches workers in every repo.** It would skip each encargado's cap, `MEMORY.md` and per-repo rules, and the cap of 3 would have to be shared across repos. The person's decision: the encargados launch.
- **One cap of 3 shared across the repos.** The person's decision: it is per encargado.
- **The coordinador deciding or summarizing the «yes».** It would let a bot approve for the person. It only passes their words (D5).
- **Making the person go to each encargado's chat to approve every batch.** It defeats the point of a single chat. The person's decision: the «yes» can go through the coordinador, quoted (D5).

## Consequences

- Gained: one chat to ask about all the repos of a project, with each repo's work still run by its own encargado with the kit's rules.
- Costs: the encargado cannot verify the words of the quote: a bot passes it, so a coordinador that misreads or invents the person's words would pass a «yes» the person did not give. That is why it only counts to launch (what it could cause is bounded to a batch the person was shown) and only from the bot registered in `coordinador.txt`. It is a deliberate loosening of `AGENTS.md`'s "a «yes» from a person in the chat", decided by the person through the orchestrator of #417; it takes effect when the person accepts this ADR by merging the PR, which carries `business-logic`. If they prefer, D5 falls back to the person approving in the encargado's chat.
- Costs: one more Opus chat per project, a file and an installation step in its home.
- Open for the pilot: that the encargado answers a handoff with `reply` (its skill does not mention handoffs from other bots), and that it wakes the coordinador. If the encargado needs a line in its skill for that, it is a new issue.
- First use: «Coordinador Poncho» above «Encargado poncho-company-web» and «Encargado poncho-company-api»; then it is ported to PonchoCapital/poncho-agent-kit.

## Amendment (proposed) 2026-12-19 (#424)

By lautioliver/barrilete-kit#424, in [ADR-011](ADR-011-project-room-with-one-bot-per-role.md), **proposed**: it takes effect when @lautioliver accepts ADR-011 by merging its PR, and only for a project with a group room.

- **D5.** The quoted relay of the person's «yes» stays only for a project without a room. With a room, the person says «yes» in the room, with @, to the bot that acts (ADR-011 D2).
- **D2.** «The code work goes to the repo's encargado» depends on what is left of the encargado when the implementer is a bot in the room (ADR-011, Q1 and Q7, open).

The accepted text above is not rewritten.
