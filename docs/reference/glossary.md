# Glossary — <PROJECT>

> Domain words that do not change. One per row: term, definition, what it is called in the code and the context it belongs to (see [contexts](contexts.md)).

| Term | Definition | Name in the code | Context |
|---|---|---|---|
| TODO: term | TODO: what it means in this domain, in one sentence | TODO: class, table or function | TODO: context |
| encargado | The Orca bot of a project that proposes which issues to launch and, with the person's "yes", starts Orca workers that follow `implement-issue` and `review-pr` in the kit's worktrees (ADR-009) | skill `encargado`, bot «Encargado <project>» | — |
| coordinador | The Orca bot of a project above the encargados of its repos: it answers about any of them, hands the code work to the repo's encargado with a handoff, and launches nothing itself (ADR-010) | skill `coordinador`, bot «Coordinador <project>», `encargados.json` | — |
| room chat | The chat an Orca bot has for a project room, separate from its Home Chat; Orca has no reset for it, so it is rotated by taking the bot out of the room and seating it again (#424, #426) | `bot-group-member-<id>`, skill `rotate-room-chat` | — |

TODO: fill in. A term that is not here is proposed in the PR that introduces it.
