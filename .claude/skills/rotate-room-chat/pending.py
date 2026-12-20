#!/usr/bin/env python3
"""The questions and handoffs a room chat sent to other bots that still have no reply (#426).

Usage: pending.py [--me <handle>] [--limit <n>] [--json]
  --me     the handle of the chat that sent them, orca_session_id:bot-group-member-<id>. Without it, the chat this
           runs from (the row `orca bot chats` marks self). After a rotation, the new chat passes the old one's handle.
  --limit  how many messages of the mailbox to read (default 1000). If the mailbox fills it, older ones may be missing:
           it says so.
  --timeout  seconds to wait for each orca call (default 30); after that it ends with 69.
  --json   one JSON object: {"me", "pending": [{id, type, to, to_kind, to_bot, to_chat, to_chat_closed, subject, body,
           created_at, notices}], "answered_by_recipient": [{id, type, to, to_kind, to_bot, to_chat, to_chat_closed,
           subject, created_at, last_reply: {id, from, created_at, body}, other_replies, notices}], "warning"}

It reads `orca orchestration inbox --json --full` (every mailbox on this Orca). A message is pending when this chat sent
it as a question or a handoff and nobody else answered in its thread (a message with thread_id equal to its id, or a
payload whose requestId is its id). Two things in that thread are not replies: a message of this chat (a reminder), and
Orca's own notice, which comes from a run: with no payload and says «without answering» (e.g. «<bot> ended its turn
without answering your question», «<bot> stopped without answering»): the question stays pending and the notice is
printed with it (also with one listed apart, below).
A question whose thread has at least one reply from its recipient (its chat, another room chat of the same bot, which
rotated too, or, for one sent to a run:, any bot that replied: its room chat or the bot in botAnswer.from) is listed
apart, with the recipient's last reply and how many others wrote: Orca cannot tell an answer from an acknowledgement
(«sigo esperando…»), so the old chat reads it and decides whether a result is still due. Only replies from others: it
is not listed, except for one sent to a run:, where Orca does not record the recipient and any bot that replied counts
as it (the new chat checks it is the bot it asked).
How it is sent again depends on the recipient (to_handle):
  orca_session_id:<chat>  a bot's chat: it finds the bot in `orca bot list` and `orca bot chats --bot <name> --all`.
  run:<id>                a bot reached through a room or run (Orca stores a `--to bot:<name>` like this and does not
                          record which bot): it is sent again with --to "bot:<name>", and the name is the one the old
                          chat wrote down, or the one in Orca's notice.
  dispatch:<id>           a worker: it is not sent again; the person decides.

Exit: 0 listed (also when there is nothing pending), 64 usage (no --me and no self chat), 65 orca answered something that
is not the expected JSON, 69 orca failed (nothing is said about what is pending).
"""
import argparse
import json
import os
import subprocess
import sys

ORCA = os.environ.get("ORCA_CLI_COMMAND") or "orca"
TIMEOUT = 30.0
PREFIX = "orca_session_id:"
REPLY_LINES = 8   # lines of the last reply shown in text; --json gives it whole


def fail(code, msg):
    print(f"pending.py: {msg}", file=sys.stderr)
    sys.exit(code)


def dq(s):
    """s between double quotes for sh: only \\ " $ and ` are special there."""
    for c in '\\"$`':
        s = s.replace(c, "\\" + c)
    return '"' + s + '"'


def orca(*args, soft=False):
    """The `result` of an `orca ... --json` call; 69 if orca fails or does not answer in time, 65 if it is not the JSON
    it should be. With soft, None instead of failing (for what only helps to say who a recipient is)."""
    try:
        p = subprocess.run([ORCA, *args, "--json"], capture_output=True, text=True, timeout=TIMEOUT)
    except subprocess.TimeoutExpired:
        if soft:
            return None
        fail(69, f"`{ORCA} {' '.join(args)}` did not answer in {TIMEOUT:g} s; nothing is known about what is pending")
    except OSError as e:
        fail(69, f"could not run {ORCA} ({e}); nothing is known about what is pending")
    if p.returncode != 0 and soft:
        return None
    if p.returncode != 0:
        fail(69, f"`{ORCA} {' '.join(args)}` ended with {p.returncode}: {p.stderr.strip()[:300]}; nothing is known about what is pending")
    try:
        data = json.loads(p.stdout)
    except ValueError:
        fail(65, f"`{ORCA} {' '.join(args)}` did not answer JSON")
    if not isinstance(data, dict) or not data.get("ok", True) or not isinstance(data.get("result"), dict):
        if soft:
            return None
        err = data.get("error", {}).get("message", "") if isinstance(data, dict) and isinstance(data.get("error"), dict) else ""
        fail(69, f"`{ORCA} {' '.join(args)}` failed {err}".rstrip())
    return data["result"]


def chats_of(bot=None):
    args = ["bot", "chats"] + (["--bot", bot, "--all"] if bot else [])
    res = orca(*args, soft=bool(bot))
    chats = res.get("chats", []) if isinstance(res, dict) else []
    return [c for c in chats if isinstance(c, dict)] if isinstance(chats, list) else []


def parsed(payload):
    if isinstance(payload, str):
        try:
            payload = json.loads(payload)
        except ValueError:
            return None
    return payload if isinstance(payload, dict) else None


def main():
    ap = argparse.ArgumentParser(add_help=True, description="Questions and handoffs of a room chat with no reply.")
    ap.add_argument("--me")
    ap.add_argument("--limit", type=int, default=1000)
    ap.add_argument("--json", action="store_true")
    ap.add_argument("--timeout", type=float, default=30)
    a = ap.parse_args()
    if a.limit < 1:
        fail(64, "--limit has to be 1 or more")
    if a.timeout <= 0:
        fail(64, "--timeout has to be more than 0")
    global TIMEOUT
    TIMEOUT = a.timeout

    me = a.me
    if not me:
        own = [c for c in chats_of() if c.get("self")]
        if len(own) != 1:
            fail(64, "--me is missing and `orca bot chats` marks no chat of its own: run it from the bot's chat or pass --me")
        me = PREFIX + str(own[0].get("id"))
    if not me.startswith(PREFIX):
        me = PREFIX + me

    res = orca("orchestration", "inbox", "--full", "--limit", str(a.limit))
    msgs = res.get("messages", [])
    if not isinstance(msgs, list):
        fail(65, "the mailbox has no list of messages")
    msgs = [m for m in msgs if isinstance(m, dict)]

    replies, notices = {}, {}
    for m in msgs:
        sender = str(m.get("from_handle") or "")
        if sender == me:
            continue
        payload = parsed(m.get("payload"))
        refs = {m.get("thread_id"), payload.get("requestId") if payload else None} - {None, ""}
        body = str(m.get("body") or "")
        if sender.startswith("run:") and not payload and "without answering" in body:
            # Orca's own notice («ended its turn / stopped without answering», no payload): not an answer, but the
            # asker has to see it.
            for ref in refs:
                notices.setdefault(ref, []).append(body.strip())
            continue
        for ref in refs:
            replies.setdefault(ref, []).append(m)
    mine = [m for m in msgs if m.get("from_handle") == me and m.get("type") in ("question", "handoff")]
    mine.sort(key=lambda m: str(m.get("created_at") or ""))
    pending = [m for m in mine if m.get("id") not in replies]
    replied = [m for m in mine if m.get("id") in replies]

    # Who each recipient is: its bot and whether its chat is still open.
    where = {}
    if pending or replied:
        bots = orca("bot", "list").get("bots", [])
        for b in bots if isinstance(bots, list) else []:
            name = b.get("name") if isinstance(b, dict) else None
            if not name:
                continue
            for c in chats_of(name):
                where[PREFIX + str(c.get("id"))] = (name, str(c.get("id")), bool(c.get("closed")))

    def bot_of(r):
        """The bot a reply comes from: its chat in `bot chats`, or the bot Orca names in its payload (botAnswer.from)."""
        bot = where.get(str(r.get("from_handle") or ""), (None,))[0]
        if bot is None:
            answer = (parsed(r.get("payload")) or {}).get("botAnswer")
            name = answer.get("from") if isinstance(answer, dict) else None
            bot = name if isinstance(name, str) and name else None
        return bot

    def recipient_bots(m):
        """The bots that may be m's recipient. A chat's: its bot. A run:'s: Orca does not record it, so any bot that
        replied in its thread (its answer comes from the bot's room chat, with botAnswer.from)."""
        to = str(m.get("to_handle") or "")
        if to in where:
            return {where[to][0]}
        if to.startswith("run:"):
            return {b for b in map(bot_of, replies.get(m.get("id"), [])) if b}
        return set()

    def from_recipient(r, m):
        """r comes from m's recipient: its same handle, or a chat of the same bot (another room chat, if it rotated
        too; the bot's room chat, for a question sent through a run:)."""
        return r.get("from_handle") == m.get("to_handle") or bot_of(r) in recipient_bots(m)

    # Any reply from its recipient: an answer or an acknowledgement, Orca does not say which. With «any» and not «all»,
    # an acknowledgement does not get lost because someone else also wrote in the thread: the old chat reads it.
    by_recipient = [m for m in replied if any(from_recipient(r, m) for r in replies[m.get("id")])]

    def recipient(m):
        to = str(m.get("to_handle") or "")
        bot, chat, closed = where.get(to, (None, None, None))
        bots = recipient_bots(m)
        if bot is None and len(bots) == 1:
            bot = next(iter(bots))   # a run: answered by one bot: that bot (the old chat no longer has to guess it)
        kind = ("chat" if to.startswith(PREFIX) else "run" if to.startswith("run:") else
                "worker" if to.startswith("dispatch:") else "other")
        return {"id": m.get("id"), "type": m.get("type"), "to": to, "to_kind": kind, "to_bot": bot, "to_chat": chat,
                "to_chat_closed": closed, "subject": m.get("subject") or ""}

    out = [{**recipient(m), "body": m.get("body") or "", "created_at": m.get("created_at"),
            "notices": notices.get(m.get("id"), [])} for m in pending]
    acked = []
    for m in by_recipient:
        own = [r for r in replies[m.get("id")] if from_recipient(r, m)]
        last = max(own, key=lambda r: str(r.get("created_at") or ""))
        acked.append({**recipient(m), "created_at": m.get("created_at"),
                      "last_reply": {"id": last.get("id"), "from": last.get("from_handle"),
                                     "created_at": last.get("created_at"), "body": last.get("body") or ""},
                      "other_replies": len(replies[m.get("id")]) - len(own),
                      "notices": notices.get(m.get("id"), [])})
    full = len(msgs) >= a.limit
    warn = (f"The mailbox filled --limit {a.limit}: older pending messages may be missing; run it again with a higher --limit."
            if full else None)

    if a.json:
        print(json.dumps({"me": me, "pending": out, "answered_by_recipient": acked, "warning": warn}, indent=2,
                         ensure_ascii=False))
    else:
        if not out:
            print(f"No pending questions or handoffs from {me}.")
        else:
            print(f"{len(out)} pending (question or handoff with no reply) from {me}:")
        for p in out:
            print(f"\n- {p['id']} {p['type']}, {p['created_at']}, to {p['to_bot'] or p['to']}")
            print(f"  subject: {p['subject']}")
            if p["to_bot"] and not p["to_chat_closed"]:
                print(f"  resend: {ORCA} orchestration send --to {dq('bot:' + p['to_bot'])} --chat {p['to_chat']}"
                      f" --type {p['type']} --subject <subject> --body-file <file with the body>")
            elif p["to_bot"]:
                print(f"  {p['to_bot']}: its chat {p['to_chat']} is closed (it rotated too): pick its open room chat in "
                      f"`{ORCA} bot chats --bot {dq(p['to_bot'])}` and send it there with --chat <id>.")
            elif p["to_kind"] == "run":
                print(f"  {p['to']} is a bot reached through the room (Orca does not record which one: the old chat wrote"
                      f" it down, or Orca's notice names it).")
                print(f"  resend: {ORCA} orchestration send --to \"bot:<name>\" --type {p['type']} --subject <subject>"
                      f" --body-file <file with the body>")
            elif p["to_kind"] == "worker":
                print(f"  {p['to']} is a worker: it is not sent again; tell the person, who decides.")
            else:
                print(f"  {p['to']} is not a chat of any bot in `{ORCA} bot list`: find who it was before sending it again.")
            for n in p["notices"]:
                print(f"  Orca's notice: {n}")
            print("  body:")
            for line in p["body"].splitlines() or [""]:
                print(f"    {line}")
        if acked:
            print(f"\n{len(acked)} with a reply from its recipient: read its last reply. If it is an acknowledgement"
                  f" («sigo esperando…») and a result is still due, the new chat waits for it or sends it again:")
        for p in acked:
            r = p["last_reply"]
            print(f"\n- {p['id']} {p['type']}, {p['created_at']}, to {p['to_bot'] or p['to']}")
            print(f"  subject: {p['subject']}")
            print(f"  last reply ({r['id']}, {r['created_at']}):")
            lines = r["body"].splitlines() or [""]
            for line in lines[:REPLY_LINES]:
                print(f"    {line}")
            if len(lines) > REPLY_LINES:
                print(f"    … ({len(lines) - REPLY_LINES} more lines; --json has it whole)")
            if p["other_replies"]:
                print(f"  and {p['other_replies']} more from others in its thread: read them too.")
            for n in p["notices"]:
                print(f"  Orca's notice: {n}")
        if warn:
            print(f"\n{warn}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
