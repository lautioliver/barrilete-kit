#!/usr/bin/env python3
"""How much context the room chat of each bot carries, so the person knows which one to rotate (#426).

Usage: context.py [--db <path>] [--threshold <tokens>] [--all] [--json]
  --db         Orca's agent-session-domain.db (default: $ORCA_SESSION_DB, else
               ~/Library/Application Support/orca/agent-session-domain.db, where Orca keeps it on macOS)
  --threshold  from how many tokens a chat is marked OVER (default 250000; 250k and 1.5m are accepted)
  --all        also the room chats Orca already closed (by default only the open ones)
  --timeout    seconds to wait for each orca call (default 30)
  --json       one JSON object: {"threshold", "closed_unknown_for", "chats": [{bot, chat, title, session, context, over, closed}]}

Pairing a room chat with its Claude session. It comes from an internal database of Orca, with no CLI and no docs: the
table agent_session_records of agent-session-domain.db, one row per chat (session_id bot-group-member-<id> for a room
seat), whose record_json has launchDirectory (the bot's home, with its bot.json), accountHome.path (the
CLAUDE_CONFIG_DIR the session ran with) and providerHandleChain (the Claude session ids, the last one current). The
database is opened read-only. If Orca changes that shape, this script stops with 65 and says what is missing: it never
guesses a pairing from titles or folders (a bot can have two room chats with the same title).

The context of a chat is the input of the last turn of its main thread (input_tokens + cache_read_input_tokens +
cache_creation_input_tokens of the last assistant message that is not a subagent's), in
<accountHome>/projects/*/<session>.jsonl: what the next turn starts from, after any compaction.

Which room chats are closed comes from `orca bot chats --bot <name> --all`. A bot orca does not answer for (in time, or
at all: its home may be gone) has its chats listed as if open, and the script says which bots those are.

Exit: 0 measured (also when some chat is over the threshold), 64 usage, 65 the database is not the shape described
above, 66 there is no database at that path, 74 the database could not be read.
"""
import argparse
import glob
import json
import os
import sqlite3
import subprocess
import sys
import urllib.parse

ORCA = os.environ.get("ORCA_CLI_COMMAND") or "orca"
DEFAULT_DB = os.path.expanduser("~/Library/Application Support/orca/agent-session-domain.db")
ROOM_PREFIX = "bot-group-member-"


def fail(code, msg):
    print(f"context.py: {msg}", file=sys.stderr)
    sys.exit(code)


def schema_changed(what):
    fail(65, f"Orca's session database changed its schema ({what}): this script cannot pair room chats with their "
             "sessions and does not guess it. Update context.py to the new shape.")


def tokens(text):
    t = text.strip().lower()
    mult = 1
    if t.endswith("k"):
        mult, t = 1000, t[:-1]
    elif t.endswith("m"):
        mult, t = 1000000, t[:-1]
    try:
        n = int(float(t) * mult)
    except ValueError:
        raise argparse.ArgumentTypeError(f"{text} is not a number of tokens (e.g. 250000 or 250k)")
    if n < 1:
        raise argparse.ArgumentTypeError("the threshold has to be 1 or more")
    return n


def human(n):
    return f"{n // 1000}k" if n is not None else "-"   # down: 249600 is 249k, never a 250k that is not OVER


def read_records(path):
    if not os.path.isfile(path):
        fail(66, f"there is no Orca session database at {path} (pass --db or ORCA_SESSION_DB)")
    try:
        db = sqlite3.connect("file:" + urllib.parse.quote(os.path.abspath(path)) + "?mode=ro", uri=True)
        try:
            cols = {r[1] for r in db.execute("PRAGMA table_info(agent_session_records)")}
            if not cols:
                schema_changed("there is no table agent_session_records")
            missing = {"session_id", "record_json"} - cols
            if missing:
                schema_changed("agent_session_records has no " + ", ".join(sorted(missing)))
            rows = db.execute("SELECT session_id, record_json FROM agent_session_records WHERE session_id LIKE ?",
                              (ROOM_PREFIX + "%",)).fetchall()
        finally:
            db.close()
    except sqlite3.Error as e:
        fail(74, f"could not read {path} ({e})")
    out = []
    for sid, raw in rows:
        try:
            rec = json.loads(raw)
        except (TypeError, ValueError):
            schema_changed(f"the record of {sid} is not JSON")
        if not isinstance(rec, dict):
            schema_changed(f"the record of {sid} is not an object")
        home = rec.get("launchDirectory")
        acct = rec.get("accountHome")
        if "providerHandleChain" not in rec:   # an empty list is a chat with no turn yet; no key is another schema
            schema_changed(f"the record of {sid} has no providerHandleChain")
        chain = rec["providerHandleChain"]
        if not isinstance(home, str) or not home:
            schema_changed(f"the record of {sid} has no launchDirectory")
        if not isinstance(acct, dict) or not isinstance(acct.get("path"), str):
            schema_changed(f"the record of {sid} has no accountHome.path")
        if not isinstance(chain, list):
            schema_changed(f"the providerHandleChain of {sid} is not a list")
        session = None
        if chain:
            last = chain[-1]
            handle = last.get("handle") if isinstance(last, dict) else None
            if not isinstance(handle, dict) or not isinstance(handle.get("sessionId"), str):
                schema_changed(f"the last providerHandleChain entry of {sid} has no handle.sessionId")
            session = handle["sessionId"]
        out.append({"chat": sid, "home": home, "account": acct["path"], "session": session,
                    "title": rec.get("conversationName") if isinstance(rec.get("conversationName"), str) else ""})
    return out


def bot_name(home):
    try:
        with open(os.path.join(home, "bot.json"), encoding="utf-8") as f:
            name = json.load(f).get("name")
        if isinstance(name, str) and name:
            return name
    except (OSError, ValueError, AttributeError):
        pass
    return os.path.basename(home.rstrip("/"))


def context_of(account, session):
    """The context of the last main-thread turn of the session, or None (no transcript, no turn yet)."""
    paths = glob.glob(os.path.join(glob.escape(account), "projects", "*", glob.escape(session) + ".jsonl"))
    if not paths:
        return None, "no transcript"
    last = None
    try:
        path = max(paths, key=os.path.getmtime)   # a transcript removed after the glob raises OSError here
        with open(path, encoding="utf-8", errors="replace") as f:
            for line in f:
                try:
                    d = json.loads(line)
                except ValueError:
                    continue   # a line being written
                if not isinstance(d, dict) or d.get("type") != "assistant" or d.get("isSidechain"):
                    continue
                msg = d.get("message")
                u = msg.get("usage") if isinstance(msg, dict) else None
                if isinstance(u, dict):
                    vals = [u.get(k) or 0 for k in ("input_tokens", "cache_read_input_tokens", "cache_creation_input_tokens")]
                    if all(isinstance(v, int) and not isinstance(v, bool) for v in vals):
                        last = sum(vals)
    except OSError as e:
        return None, f"transcript unreadable ({e.strerror})"
    return (last, None) if last is not None else (None, "no turns yet")


def closed_chats(bots, timeout):
    """({chat id: closed}, [bots orca did not answer for]) from `orca bot chats --bot <name> --all`."""
    out, unknown = {}, []
    for name in sorted(bots):
        try:
            p = subprocess.run([ORCA, "bot", "chats", "--bot", name, "--all", "--json"], capture_output=True, text=True,
                               timeout=timeout)
            data = json.loads(p.stdout) if p.returncode == 0 else None
        except (OSError, ValueError, subprocess.TimeoutExpired):
            data = None
        chats = data.get("result", {}).get("chats") if isinstance(data, dict) and isinstance(data.get("result"), dict) else None
        if not isinstance(chats, list):
            unknown.append(name)
            continue
        for c in chats:
            if isinstance(c, dict) and c.get("id"):
                out[str(c["id"])] = bool(c.get("closed"))
    return out, unknown


def main():
    ap = argparse.ArgumentParser(description="Context of the room chat of each bot.")
    ap.add_argument("--db", default=os.environ.get("ORCA_SESSION_DB") or DEFAULT_DB)
    ap.add_argument("--threshold", type=tokens, default=250000)
    ap.add_argument("--all", action="store_true")
    ap.add_argument("--json", action="store_true")
    ap.add_argument("--timeout", type=float, default=30)
    a = ap.parse_args()
    if a.timeout <= 0:
        ap.error("--timeout has to be more than 0")

    rows = read_records(a.db)
    for r in rows:
        r["bot"] = bot_name(r["home"])
    closed, unknown = closed_chats({r["bot"] for r in rows}, a.timeout) if rows else ({}, [])
    chats = []
    for r in rows:
        is_closed = closed.get(r["chat"])
        if is_closed and not a.all:
            continue
        ctx, why = context_of(r["account"], r["session"]) if r["session"] else (None, "no session")
        chats.append({"bot": r["bot"], "chat": r["chat"], "title": r["title"], "session": r["session"], "context": ctx,
                      "note": why, "over": ctx is not None and ctx >= a.threshold, "closed": is_closed})
    chats.sort(key=lambda c: (-(c["context"] or 0), c["bot"], c["chat"]))

    if a.json:
        print(json.dumps({"threshold": a.threshold, "closed_unknown_for": unknown, "chats": chats}, indent=2,
                         ensure_ascii=False))
        return 0
    if unknown:
        print(f"Could not ask `{ORCA} bot chats` which room chats are closed for: {', '.join(unknown)}. Their chats are "
              "listed, closed ones included.")
    print(f"Room chats, threshold {human(a.threshold)} ({a.threshold} tokens):")
    if not chats:
        print("  (none)")
    wb = max([len(c["bot"]) for c in chats] + [3])
    wc = max([len(c["chat"]) for c in chats] + [4])
    wt = max([len(c["title"]) for c in chats] + [5])
    for c in chats:
        size = human(c["context"]) if c["context"] is not None else c["note"]
        flags = ("  OVER" if c["over"] else "") + ("  (closed)" if c["closed"] else "")
        print(f"  {c['bot']:<{wb}}  {c['chat']:<{wc}}  {c['title']:<{wt}}  {size:>6}{flags}")
    over = [c for c in chats if c["over"]]
    if over:
        print(f"{len(over)} over the threshold: rotate them with the rotate-room-chat skill.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
