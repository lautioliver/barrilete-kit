---
name: rotate-room-chat
description: Rotates the room chat of a role bot (coordinador, encargado, implementer, reviewer) of a project room (#424) when its context gets heavy, without losing work - it leaves what is in progress in items, lists the questions and handoffs it sent that still have no reply, asks the person to take it out of the room and seat it again, and on the first turn of the new chat sends those again. Use it in a bot's room chat, with "rotate your chat", or when your context goes over about 250k tokens.
---

# Rotate the room chat

Orca has no reset for a bot's chat in a room (stablyai/orca#60456, #70866, #72129). The only way to start a new one is for the person to take the bot out of the room and seat it again in the app: Orca closes the old room chat, moves its items, workers and waits to the bot's Home Chat, and the bot gets a new room chat with no history. Done by hand, that left a question to another bot with no answer (stablyai/orca#74453). This skill is the procedure so it does not happen again. You cannot rotate on your own: the person does the step in the app.

**When.** When the person asks you, or when your room chat goes over about 250k tokens of context (the threshold is the person's). `python3 skills/rotate-room-chat/context.py` shows, per bot, its room chat and how much context it carries, and marks the ones over the threshold (`--threshold`, 250k by default); the person or the coordinador runs it. It reads an internal Orca database with no docs (`agent-session-domain.db`) read-only: if it ends with 65, Orca changed that database and the meter has to be updated, it does not guess. The bot that coordinates the project fills up first.

**Never** rotate in the middle of an action: finish or stop what you are running (a command, a review being written), and do not leave a «yes» of the person half used. The rules of your role (`AGENTS.md`, your `SOUL.md`, your role's skill) do not change in the new chat.

`pending.py` is in this skill's folder: in a bot's home it is `skills/rotate-room-chat/pending.py`. It reads `orca orchestration inbox` and prints, per message this chat sent as a `question` or `handoff` with no reply, its id, its recipient (bot and room chat, and whether that chat is closed), its subject and body, and the command to send it again. Apart, it lists the ones whose thread only has replies from their recipient, with the last reply: Orca cannot tell an answer from an acknowledgement. `--help` explains the rest.

## 1. Before rotating (old chat)

1. **Your id.** Run `"${ORCA_CLI_COMMAND:-orca}" bot chats`: the row marked as this chat is your room chat. Your handle is `orca_session_id:<that id>`. Write it down; the new chat needs it.
2. **What is in progress goes into items, not the conversation.** `"${ORCA_CLI_COMMAND:-orca}" bot item list` shows your open items. Each piece of work in progress (a worker running, a PR waiting for review, a question waiting for the person, a batch with its «yes») has to be in an item with where it stands and what comes next: `bot item comment <n> --text-file -` on the one that covers it, or `bot item add --title … --status in-progress --link <PR or issue>` if none does (look first with `bot item list --link <it>`). Your `MEMORY.md` is for lasting rules and lessons, not for the state of the work.
3. **What you are waiting on from other bots.** Run `python3 skills/rotate-room-chat/pending.py`. If it ends with something other than 0, stop and tell the person: without that list the rotation can lose a question. If it says the mailbox filled `--limit`, run it again with a higher one. Orca stores a question sent with `--to bot:<name>` as sent to `run:<id>` and does not record which bot: for each of those, write down which bot you asked (you know it, the room shows it, or Orca's notice under it names it). A question with an Orca notice («… ended its turn without answering», «… stopped without answering») is still pending: that bot did not answer it. Then read the ones it lists as answered only by their recipient: if the last reply is an acknowledgement («sigo esperando…», «I'll get back to you») and not the result you asked for, you are still waiting on it: write it down as pending, with that reply, so the new chat waits for the result or asks again.
4. **The rotation item.** `bot item add --title "Rotate room chat" --status in-progress --description-file -` with: your old handle, the list `pending.py` printed (ids, recipients, with the bot of each `run:` one, subjects), the acknowledged ones you are still waiting on from step 3 and the numbers of the items of step 2. It is what the new chat reads first.
5. **Ask the person, in the room**, in a few lines: your room chat is heavy (how much, if you know it), what you left in items (their numbers), how many questions or handoffs are pending, and that they take you out of the room and seat you again. Then end your turn and do nothing else in this chat.

## 2. First turn of the new chat

1. **Check that you rotated.** `"${ORCA_CLI_COMMAND:-orca}" bot chats`: your room chat now has another id. If it is the same as the old handle in the rotation item, the rotation did not happen: tell the person and stop.
2. **Read the rotation item** (`bot item list`, then `bot item show <n>`): the old handle and the items with the work in progress. Orca moved the old chat's items to the Home Chat; they are still yours.
3. **What is still pending.** `python3 skills/rotate-room-chat/pending.py --me <old handle>`. A reply may have arrived between the rotation and now: send again only what it still lists. An acknowledged one the rotation item says you are still waiting on is not sent again while its recipient is working on it: wait for the result, and ask again only if its last reply in the list is still the acknowledgement after a while. If it ends with something other than 0, stop and tell the person.
4. **Send each one again from this chat**, with the command it prints. The body is the original one (`pending.py --me <old handle> --json` gives it whole) plus a last line: «Sent again from my new room chat; it replaces <old message id>, from a chat that closed.» If the recipient's chat is closed (it rotated too), pick its open room chat in `bot chats --bot "<name>"`. One sent to a `run:` goes again with `--to "bot:<name>"`, the bot written down in the rotation item. One sent to a worker (`dispatch:`) is not sent again: write it in the rotation item for the person, who decides.
5. **Close the rotation item**: a comment with what you sent again (old id → new id) and what you did not send and why, and `bot item set <n> --status done`.
6. **Tell the person in the room**, in one line: you rotated, how many you sent again, and what was left for them.

## Retro

There is no retro of its own: if something failed (a question lost, a chat that did not close), tell the person and note it in the rotation item.
