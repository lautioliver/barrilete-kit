#!/usr/bin/env python3
"""The questions and handoffs a room chat sent to other bots that still have no reply (#426).

Usage: pending.py [--me <handle>] [--limit <n>] [--json]
  --me     the handle of the chat that sent them, orca_session_id:bot-group-member-<id>. Without it, the chat this
           runs from (the row `orca bot chats` marks self). After a rotation, the new chat passes the old one's handle.
  --limit  how many messages of the mailbox to read (default 1000). If the mailbox fills it, older ones may be missing:
           it says so.
  --json   one JSON object: {"me", "pending": [{id, type, to, to_bot, to_chat, to_chat_closed, subject, body, created_at}]}

It reads `orca orchestration inbox --json --full` (every mailbox on this Orca). A message is pending when this chat sent
it as a question or a handoff and no other chat sent a message in its thread (thread_id equal to its id, or a payload
whose requestId is its id). A message of this chat in that thread (a reminder) is not a reply.
For each one it finds the recipient's bot and its chat in `orca bot list` and `orca bot chats --bot <name> --all`, and
prints how to send it again from the new chat.

Exit: 0 listed (also when there is nothing pending), 64 usage (no --me and no self chat), 65 orca answered something that
is not the expected JSON, 69 orca failed (nothing is said about what is pending).
"""
import argparse
import json
import os
import subprocess
import sys

ORCA = os.environ.get("ORCA_CLI_COMMAND") or "orca"
PREFIX = "orca_session_id:"


def fail(code, msg):
    print(f"pending.py: {msg}", file=sys.stderr)
    sys.exit(code)


def dq(s):
    """s between double quotes for sh: only \\ " $ and ` are special there."""
    for c in '\\"$`':
        s = s.replace(c, "\\" + c)
    return '"' + s + '"'


def orca(*args):
    """The `result` of an `orca ... --json` call; 69 if orca fails, 65 if it is not the JSON it should be."""
    try:
        p = subprocess.run([ORCA, *args, "--json"], capture_output=True, text=True)
    except OSError as e:
        fail(69, f"could not run {ORCA} ({e}); nothing is known about what is pending")
    if p.returncode != 0:
        fail(69, f"`{ORCA} {' '.join(args)}` ended with {p.returncode}: {p.stderr.strip()[:300]}; nothing is known about what is pending")
    try:
        data = json.loads(p.stdout)
    except ValueError:
        fail(65, f"`{ORCA} {' '.join(args)}` did not answer JSON")
    if not isinstance(data, dict) or not data.get("ok", True) or not isinstance(data.get("result"), dict):
        err = data.get("error", {}).get("message", "") if isinstance(data, dict) and isinstance(data.get("error"), dict) else ""
        fail(69, f"`{ORCA} {' '.join(args)}` failed {err}".rstrip())
    return data["result"]


def chats_of(bot=None):
    args = ["bot", "chats"] + (["--bot", bot, "--all"] if bot else [])
    chats = orca(*args).get("chats", [])
    return [c for c in chats if isinstance(c, dict)] if isinstance(chats, list) else []


def request_id(payload):
    if isinstance(payload, str):
        try:
            payload = json.loads(payload)
        except ValueError:
            return None
    return payload.get("requestId") if isinstance(payload, dict) else None


def main():
    ap = argparse.ArgumentParser(add_help=True, description="Questions and handoffs of a room chat with no reply.")
    ap.add_argument("--me")
    ap.add_argument("--limit", type=int, default=1000)
    ap.add_argument("--json", action="store_true")
    ap.add_argument("--timeout", type=float, default=30)
    a = ap.parse_args()
    if a.limit < 1:
        fail(64, "--limit has to be 1 or more")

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

    answered = set()
    for m in msgs:
        if m.get("from_handle") == me:
            continue
        for ref in (m.get("thread_id"), request_id(m.get("payload"))):
            if ref:
                answered.add(ref)
    pending = [m for m in msgs
               if m.get("from_handle") == me and m.get("type") in ("question", "handoff") and m.get("id") not in answered]
    pending.sort(key=lambda m: str(m.get("created_at") or ""))

    # Who each recipient is: its bot and whether its chat is still open.
    where = {}
    if pending:
        bots = orca("bot", "list").get("bots", [])
        for b in bots if isinstance(bots, list) else []:
            name = b.get("name") if isinstance(b, dict) else None
            if not name:
                continue
            for c in chats_of(name):
                where[PREFIX + str(c.get("id"))] = (name, str(c.get("id")), bool(c.get("closed")))

    out = []
    for m in pending:
        bot, chat, closed = where.get(m.get("to_handle"), (None, None, None))
        out.append({"id": m.get("id"), "type": m.get("type"), "to": m.get("to_handle"), "to_bot": bot, "to_chat": chat,
                    "to_chat_closed": closed, "subject": m.get("subject") or "", "body": m.get("body") or "",
                    "created_at": m.get("created_at")})
    full = len(msgs) >= a.limit
    warn = (f"The mailbox filled --limit {a.limit}: older pending messages may be missing; run it again with a higher --limit."
            if full else None)

    if a.json:
        print(json.dumps({"me": me, "pending": out, "warning": warn}, indent=2, ensure_ascii=False))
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
            else:
                print(f"  {p['to']} is not a chat of any bot in `{ORCA} bot list`: find who it was before sending it again.")
            print("  body:")
            for line in p["body"].splitlines() or [""]:
                print(f"    {line}")
        if warn:
            print(f"\n{warn}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
