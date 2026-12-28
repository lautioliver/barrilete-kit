#!/usr/bin/env bash
# Installs the coordinador in the home of an Orca bot and keeps its list of encargados (kit/ADR-010 D3, D6, #417).
#
# Usage: install-coordinador.sh --home <bot home> [--project <name>] [--repo <owner/name> --checkout <main checkout> --encargado <bot name>]... [--rules-url <git url>] [--memory-url <git url>] [--dry-run]
#   --home       the bot's home, ~/.orca/bots/<name>/ (it has a bot.json)
#   --project    the project or organization the coordinador covers (needed the first time; later runs keep it)
#   --repo       a repo of the project, as owner/name; each one takes its own --checkout and --encargado
#   --checkout   the main checkout of that repo (not a worktree): the coordinador reads it, never changes it
#   --encargado  the name of the Orca bot that is the encargado of that repo (what `orca bot list` prints)
#   --rules-url  where `sync-rules` clones barrilete-rules from (default: https://github.com/<repo of rules.lock>.git); for tests and offline use
#   --memory-url  where `memory-index` clones the memory repo from (default: https://github.com/<repo of memory.lock>.git)
#   --dry-run    says what it would write and writes nothing
# The kit it installs from is the checkout this script lives in (it has to be a main checkout, not a worktree).
# Run it again for each repo you add: a repo that is already in the list is replaced, not repeated.
#
# What it writes, all inside the home, and nothing else:
#   encargados.json        {"project": …, "repos": [{"repo", "checkout", "encargado"}]}: which bot is the encargado of
#                          each repo and where its main checkout is. The coordinador reads it; it does not guess it from
#                          `orca bot list`. The repos of earlier runs are kept.
#   .claude/settings.json  the PreToolUse hook of the kit's guardrails (scripts/agents/guardrails.py), with the
#                          absolute path in the kit checkout. It fails closed: if guardrails.py is missing, or it ends
#                          with anything other than 0 or 2, the command is blocked (exit 2). The rest of the file is kept;
#                          a hook it wrote before is replaced, not repeated.
#   skills/coordinador/    a copy of .claude/skills/coordinador of the kit (Orca links .claude/skills to skills/).
#   skills/rotate-room-chat/  a copy of .claude/skills/rotate-room-chat of the kit: how the bot rotates its room chat (#426).
#   SOUL.md                a section between <!-- coordinador:begin --> and <!-- coordinador:end --> (project, the list,
#                          the skill, never merge) and, inside it, the rules of the role (kit/ADR-012 D7, #441): the block that
#                          `scripts/agents/sync-rules --role coordinador` prints for the `rules.lock` of the kit checkout this script
#                          lives in (the `*` rules, those of the role and the checkout's own). What was there is kept; the section is
#                          replaced, not repeated, so running it again after a PR that moves the lock updates the block. Without
#                          .barrilete/rules.lock in the kit the section is written with no rules block (and a warning).
#   memory-repo/           only with a memory.lock: the project's folder of the memory repo (see Shared memory below).
# It never touches AGENTS.md, CLAUDE.md or bot.json: Orca rewrites them.
#
# Everything is validated and prepared in temporary files first and then put in place, settings.json first: if
# settings.json cannot be written, nothing is installed (the skill does not go without its guardrails). If a later step
# fails, the steps already done are undone.
#
# Exit: 0 installed (or dry run), 64 usage (not a bot home, a repo without its checkout or encargado, a checkout that
# is not a main checkout, no project the first time), 65 the home's settings.json or encargados.json is not a JSON
# object, or its SOUL.md is not a UTF-8 regular file or has the begin marker with no end marker after it, 66 the kit
# lacks the skill, rotate-room-chat or guardrails.py (a --small project has no coordinador) or, with a rules.lock,
# scripts/agents/sync-rules, 67 sync-rules could not give the rules (bad lock, no network, a bad rule): nothing is written (it fails
# closed), 73 something in the home could not be written (what was there is put back).
# (With a rules.lock, sync-rules clones barrilete-rules, also on --dry-run: it needs the network or a --rules-url.)
#
# Shared memory (kit/ADR-012 D7, D8, #443, #469): with a .barrilete/memory.lock in the kit checkout, `scripts/agents/memory-index` reads the
# memory repo at that SHA, with this machine's git credentials, and the section also gets the index of the project's facts (id,
# type and first line). Only the project's folder, with no history, is left in the home's memory-repo/, where the bot reads a whole
# fact; each run replaces it, unless it has local changes or commits (then it stops). A line of the index over 300 characters, or
# an index over 16 KiB, stops the installer with 67.
# Run it again after each PR that moves the lock (it needs the network or a --memory-url, also on --dry-run). Without memory.lock
# the section has no index (and a warning), and a memory-repo/ left by an earlier run is not touched.
# Exits: 66 memory.lock with no scripts/agents/memory-index, 67 memory-index could not give the index (nothing is written), 65 a
# memory-repo/ in the home with local work, or that memory-index did not make (move it by hand).
set -uo pipefail

usage() { echo "install-coordinador.sh: $1" >&2; sed -n '4p' "$0" | sed 's/^# //' >&2; exit 64; }

home="" project="" dry=no rules_url="" memory_url=""
repos=()   # one line per repo: repo<TAB>checkout<TAB>encargado (a tab or a newline cannot be in a value)
cur_repo="" cur_checkout="" cur_enc=""
flush() {
  [ -z "$cur_repo$cur_checkout$cur_enc" ] && return 0
  [ -n "$cur_repo" ] || usage "--checkout and --encargado go after the --repo they belong to"
  [ -n "$cur_checkout" ] || usage "--repo $cur_repo needs a --checkout"
  [ -n "$cur_enc" ] || usage "--repo $cur_repo needs an --encargado"
  case "$cur_repo$cur_checkout$cur_enc" in *$'\n'*|*$'\r'*|*$'\t'*) usage "--repo, --checkout and --encargado take one line, with no tabs" ;; esac
  repos+=("$cur_repo"$'\t'"$cur_checkout"$'\t'"$cur_enc")
  cur_repo="" cur_checkout="" cur_enc=""
}
need() { [ "$1" -ge 2 ] && [ -n "$3" ] || usage "$2 needs a value"; }
while [ $# -gt 0 ]; do
  case "$1" in
    --home) need $# "$1" "${2:-}"; home=$2; shift 2 ;;
    --project) need $# "$1" "${2:-}"; project=$2; shift 2 ;;
    --repo) need $# "$1" "${2:-}"; flush; cur_repo=$2; shift 2 ;;
    --checkout) need $# "$1" "${2:-}"; [ -z "$cur_checkout" ] || usage "--checkout twice for the same --repo"; cur_checkout=$2; shift 2 ;;
    --encargado) need $# "$1" "${2:-}"; [ -z "$cur_enc" ] || usage "--encargado twice for the same --repo"; cur_enc=$2; shift 2 ;;
    --rules-url) need $# "$1" "${2:-}"; rules_url=$2; shift 2 ;;
    --memory-url) need $# "$1" "${2:-}"; memory_url=$2; shift 2 ;;
    --dry-run) dry=yes; shift ;;
    -h|--help) sed -n '2,55p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) usage "unknown argument $1" ;;
  esac
done
flush
[ -n "$home" ] || usage "--home is missing"

home_abs=$(cd "$home" 2>/dev/null && pwd -P) || usage "$home is not a folder"
[ -f "$home_abs/bot.json" ] || usage "$home_abs is not the home of an Orca bot (it has no bot.json)"

# main_checkout <dir>: prints the absolute top of a main checkout, or fails.
main_checkout() {
  local d top gd cd_
  d=$(cd "$1" 2>/dev/null && pwd -P) || return 1
  top=$(git -C "$d" rev-parse --show-toplevel 2>/dev/null) || return 1
  top=$(cd "$top" && pwd -P)
  [ "$top" = "$d" ] || return 1
  gd=$(cd "$d" && x=$(git rev-parse --git-dir) && cd "$x" && pwd -P) || return 1
  cd_=$(cd "$d" && x=$(git rev-parse --git-common-dir) && cd "$x" && pwd -P) || return 1
  [ -n "$gd" ] && [ "$gd" = "$cd_" ] || return 1
  printf '%s\n' "$d"
}

kit=$(main_checkout "$(dirname "$0")/../..") || usage "the kit this script lives in is not a main checkout (a worktree is deleted later): run it from the project's main checkout"
if [ ! -f "$kit/.claude/skills/coordinador/SKILL.md" ]; then
  echo "install-coordinador.sh: $kit has no .claude/skills/coordinador (a --small project does not install it)." >&2; exit 66
fi
if [ ! -f "$kit/.claude/skills/rotate-room-chat/SKILL.md" ]; then
  echo "install-coordinador.sh: $kit has no .claude/skills/rotate-room-chat: the bot could not rotate its room chat (#426)." >&2; exit 66
fi
if [ ! -f "$kit/scripts/agents/guardrails.py" ]; then
  echo "install-coordinador.sh: $kit has no scripts/agents/guardrails.py: the bot would have no guardrails." >&2; exit 66
fi

case "$project" in *$'\n'*|*$'\r'*) usage "--project takes one line" ;; esac
case "$project$kit" in *"<!-- coordinador:"*) usage "--project and the kit's path cannot contain the markers of the SOUL.md section" ;; esac

# Validate every repo before anything is written, and make their checkouts absolute.
entries=()
for line in ${repos[@]+"${repos[@]}"}; do
  IFS=$'\t' read -r r c e <<<"$line"
  [[ "$r" =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]] || usage "--repo $r is not owner/name"
  c_abs=$(main_checkout "$c") || usage "--checkout $c (of $r) is not the main checkout of a git repo (a worktree does not count)"
  entries+=("$r"$'\t'"$c_abs"$'\t'"$e")
done

# The rules of the role (kit/ADR-012 D7): the block sync-rules prints for the rules.lock of the kit, never a file of the machine.
# Without rules.lock there is no SHA to pin: no block. With it, any failure stops before anything is written.
export RULES_BLOCK=""
if [ -f "$kit/.barrilete/rules.lock" ]; then
  if [ ! -f "$kit/scripts/agents/sync-rules" ]; then
    echo "install-coordinador.sh: $kit has .barrilete/rules.lock and no scripts/agents/sync-rules: the bot's rules cannot be read." >&2; exit 66
  fi
  rules_args=(--root "$kit" --role coordinador)
  [ -z "$rules_url" ] || rules_args+=(--url "$rules_url")
  RULES_BLOCK=$(python3 "$kit/scripts/agents/sync-rules" "${rules_args[@]}") || {
    echo "install-coordinador.sh: sync-rules could not give the rules of the role (see above): nothing was written." >&2; exit 67; }
else
  echo "install-coordinador.sh: warning: $kit has no .barrilete/rules.lock: the section is written with no rules block." >&2
fi

# The index of the project's shared memory (kit/ADR-012 D7, D8): memory-index copies the project's folder of the memory repo, at
# the SHA of memory.lock, into a temporary folder and prints the index; that copy is what ends up in the home's memory-repo/.
# Without memory.lock there is no index. With it, any failure stops before anything is written.
export MEMORY_BLOCK="" MEMORY_TMP=""
if [ -e "$kit/.barrilete/memory.lock" ] || [ -L "$kit/.barrilete/memory.lock" ]; then
  if [ ! -f "$kit/scripts/agents/memory-index" ]; then
    echo "install-coordinador.sh: $kit has .barrilete/memory.lock and no scripts/agents/memory-index: the shared memory cannot be read." >&2; exit 66
  fi
  # A memory-repo/ with local work, or that memory-index did not make, is never replaced.
  if [ -e "$home_abs/memory-repo" ] || [ -L "$home_abs/memory-repo" ]; then
    python3 "$kit/scripts/agents/memory-index" --check "$home_abs/memory-repo" || {
      echo "install-coordinador.sh: $home_abs/memory-repo is not replaced: move it by hand (keep what you need) and run this again. Nothing was written." >&2; exit 65; }
  fi
  MEMORY_TMP=$(mktemp -d "${TMPDIR:-/tmp}/bot-memory-XXXXXX") || { echo "install-coordinador.sh: could not create a temporary folder: nothing was written." >&2; exit 73; }
  # exec (below) drops these traps: from there on the Python step removes the folder.
  trap 'rm -rf "$MEMORY_TMP"' EXIT; trap 'exit 130' INT; trap 'exit 143' TERM
  memory_args=(--root "$kit" --dest "$MEMORY_TMP/memory-repo" --shown-path "$home_abs/memory-repo")
  [ -z "$memory_url" ] || memory_args+=(--url "$memory_url")
  MEMORY_BLOCK=$(python3 "$kit/scripts/agents/memory-index" "${memory_args[@]}") || {
    rm -rf "$MEMORY_TMP"
    echo "install-coordinador.sh: memory-index could not give the index of the shared memory (see above): nothing was written." >&2; exit 67; }
else
  echo "install-coordinador.sh: warning: $kit has no .barrilete/memory.lock: the section is written with no memory index." >&2
fi

exec python3 - "$home_abs" "$kit" "$project" "$dry" ${entries[@]+"${entries[@]}"} <<'PY'
import atexit, json, os, shutil, sys, tempfile

home, kit, project, dry = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4] == "yes"
new_repos = [tuple(a.split("\t")) for a in sys.argv[5:]]
rules_block = os.environ.get("RULES_BLOCK", "").rstrip("\n")   # the role's rules (kit/ADR-012 D7), or "" with no rules.lock
memory_block = os.environ.get("MEMORY_BLOCK", "").rstrip("\n")   # the index of the shared memory, or "" with no memory.lock
memory_tmp = os.environ.get("MEMORY_TMP", "")   # where memory-index left the copy of the memory
memory_dst = os.path.join(home, "memory-repo")
if memory_tmp:
    atexit.register(shutil.rmtree, memory_tmp, ignore_errors=True)
MARK = "(kit/ADR-010 D6)"
BEGIN, END = "<!-- coordinador:begin -->", "<!-- coordinador:end -->"
settings = os.path.join(home, ".claude", "settings.json")
listfile = os.path.join(home, "encargados.json")
skill_src = os.path.join(kit, ".claude", "skills", "coordinador")
skill_dst = os.path.join(home, "skills", "coordinador")
rotate_src = os.path.join(kit, ".claude", "skills", "rotate-room-chat")   # to rotate the room chat (#426)
rotate_dst = os.path.join(home, "skills", "rotate-room-chat")
soul = os.path.join(home, "SOUL.md")


def fail(code, msg):
    print(f"install-coordinador.sh: {msg}", file=sys.stderr)
    sys.exit(code)


def dq(s):
    """s between double quotes for sh: only \\ " $ and ` are special there (an apostrophe or a space stays literal)."""
    for c in '\\"$`':
        s = s.replace(c, "\\" + c)
    return '"' + s + '"'


def read_json_object(path):
    """The JSON object in path, or {} if there is no file. 65 if it is not a regular file, not JSON or not an object."""
    if not os.path.lexists(path):
        return {}
    if os.path.islink(path) or not os.path.isfile(path):
        fail(65, f"{path} is not a regular file; fix it by hand")
    try:
        with open(path, encoding="utf-8") as f:
            data = json.load(f)
    except (OSError, ValueError) as e:
        fail(65, f"{path} is not valid JSON ({e}); fix it by hand, nothing was written")
    if not isinstance(data, dict):
        fail(65, f"{path} is not a JSON object; fix it by hand, nothing was written")
    return data


guard = dq(os.path.join(kit, "scripts", "agents", "guardrails.py"))
command = (f"f={guard}; [ -f \"$f\" ] || {{ echo \"coordinador: $f is missing, the command is blocked {MARK}\" >&2; exit 2; }}; "
           f"python3 \"$f\"; rc=$?; [ \"$rc\" -eq 0 ] && exit 0; "
           f"[ \"$rc\" -eq 2 ] || echo \"coordinador: guardrails.py ended with $rc, the command is blocked {MARK}\" >&2; exit 2")

# settings.json: keep everything, drop a hook this script wrote before, add the current one.
data = read_json_object(settings)
hooks = data.setdefault("hooks", {})
if not isinstance(hooks, dict) or not isinstance(hooks.setdefault("PreToolUse", []), list):
    fail(65, f"{settings}: hooks.PreToolUse is not a list; fix it by hand, nothing was written")
groups = []
for g in hooks["PreToolUse"]:
    if isinstance(g, dict) and isinstance(g.get("hooks"), list):
        kept = [h for h in g["hooks"] if not (isinstance(h, dict) and MARK in str(h.get("command", "")))]
        if not kept and g["hooks"]:
            continue
        g = dict(g, hooks=kept)
    groups.append(g)
groups.append({"matcher": "Bash", "hooks": [{"type": "command", "command": command}]})
hooks["PreToolUse"] = groups
settings_text = json.dumps(data, indent=2, ensure_ascii=False) + "\n"

# encargados.json: keep the repos of earlier runs, replace the ones named now (same repo, same place), add the new ones.
lst = read_json_object(listfile)
cur = lst.get("repos", [])
if not isinstance(cur, list) or not all(isinstance(r, dict) for r in cur):
    fail(65, f"{listfile}: repos is not a list of objects; fix it by hand, nothing was written")
if not project:
    p = lst.get("project")
    if not isinstance(p, str) or not p:
        print("install-coordinador.sh: --project is missing (the first run needs it)", file=sys.stderr)
        sys.exit(64)
    project = p
if "\n" in project or "\r" in project or "<!-- coordinador:" in project:
    fail(64, "the project in encargados.json takes one line and no section markers")
lst["project"] = project
for repo, checkout, enc in new_repos:
    entry = {"repo": repo, "checkout": checkout, "encargado": enc}
    for i, r in enumerate(cur):
        if r.get("repo") == repo:
            cur[i] = entry
            break
    else:
        cur.append(entry)
lst["repos"] = cur
names = [r.get("encargado") for r in cur]
dup = sorted({n for n in names if n and names.count(n) > 1})
if dup:
    fail(64, f"the same encargado is the encargado of two repos ({', '.join(dup)}): one bot per repo, check the --encargado names")
list_text = json.dumps(lst, indent=2, ensure_ascii=False) + "\n"

# SOUL.md: keep what was there, replace the section if it exists.
section = "\n".join([
    BEGIN,
    "## Coordinador",
    "",
    f"I am the coordinador of the project **{project}** (kit/ADR-010): I sit above the encargados of its repos. The list of",
    f"repos, their main checkouts and their encargados is `{listfile}` (`encargados.json` in my home), and I follow the",
    "`coordinador` skill on every wake. I answer about any repo by reading its main checkout, I hand the code work to the",
    "repo's encargado with a handoff, and I never launch workers, touch worktrees, merge, approve or publish on a PR. The",
    "decisions are the person's. This section is written by `scripts/agents/install-coordinador.sh`: run it again instead of editing it.",
    *(["", rules_block] if rules_block else []),
    *(["", memory_block] if memory_block else []),
    END,
])
old = ""
if os.path.lexists(soul):
    if os.path.islink(soul) or not os.path.isfile(soul):
        fail(65, f"{soul} is not a regular file; fix it by hand, nothing was written")
    try:
        with open(soul, encoding="utf-8") as f:
            old = f.read()
    except UnicodeDecodeError:
        fail(65, f"{soul} is not UTF-8; fix it by hand, nothing was written")
    except OSError as e:
        fail(73, f"could not read {soul} ({e}); nothing was written")
# The section is the first BEGIN and the first END after it; a stray END before it is the person's text.
b = old.find(BEGIN)
e = old.find(END, b + len(BEGIN)) if b != -1 else -1
if b != -1 and e == -1:
    fail(65, f"{soul} has {BEGIN} with no {END} after it; fix it by hand, nothing was written")
update = b != -1
if update:
    soul_text = old[:b] + section + old[e + len(END):]
else:
    soul_text = old.rstrip("\n") + ("\n\n" if old.strip() else "") + section + "\n"

if dry:
    print(f"Would write {settings}: the guardrails hook -> {os.path.join(kit, 'scripts', 'agents', 'guardrails.py')}")
    print(f"Would write {listfile}: {len(lst['repos'])} repo(s) of {project}")
    print(f"Would copy {skill_src} to {skill_dst}")
    print(f"Would copy {rotate_src} to {rotate_dst}")
    print(f"Would {'update' if update else 'add'} the coordinador section of {soul}" + (", with the rules block" if rules_block else ""))
    if rules_block:
        print(f"Would write the rules block ({rules_block.splitlines()[0].split()[2]}) inside it")
    if memory_block:
        print(f"Would copy the project's shared memory to {memory_dst} and write its index ({memory_block.splitlines()[0].split()[2]}) in the section")
    print("Dry run: nothing was written.")
    sys.exit(0)

made = []   # temporary paths to remove if something fails


def cleanup():
    for p in made:
        if os.path.isdir(p) and not os.path.islink(p):
            shutil.rmtree(p, ignore_errors=True)
        elif os.path.lexists(p):
            os.unlink(p)


def temp_file(target, text):
    d = os.path.dirname(target)
    os.makedirs(d, exist_ok=True)
    fd, p = tempfile.mkstemp(prefix=".coordinador-", dir=d)
    made.append(p)
    with os.fdopen(fd, "w", encoding="utf-8") as f:
        f.write(text)
    if os.path.exists(target):
        shutil.copymode(target, p)
    else:
        os.chmod(p, 0o644)
    return p


undo = []   # what to run, in reverse, to put back what was in place before


def rollback():
    for step in reversed(undo):
        try:
            step()
        except OSError as e:
            print(f"install-coordinador.sh: could not undo a step ({e}); check {home} by hand", file=sys.stderr)


def put(target, tmp):
    """Replaces target with tmp (a temporary file made by temp_file) and leaves how to undo it."""
    old_copy = temp_file(target, open(target, encoding="utf-8").read()) if os.path.exists(target) else None
    os.replace(tmp, target)
    made.remove(tmp)
    undo.append((lambda: os.replace(old_copy, target)) if old_copy else (lambda: os.unlink(target)))


try:
    # Everything is prepared first, settings.json first: if it cannot be written, nothing else is.
    if os.path.exists(settings) and not os.access(settings, os.W_OK):
        raise PermissionError(f"{settings} is not writable")
    settings_tmp = temp_file(settings, settings_text)
    list_tmp = temp_file(listfile, list_text)
    os.makedirs(os.path.dirname(skill_dst), exist_ok=True)
    skill_tmp = tempfile.mkdtemp(prefix=".coordinador-", dir=os.path.dirname(skill_dst))
    made.append(skill_tmp)
    shutil.copytree(skill_src, os.path.join(skill_tmp, "coordinador"), symlinks=True)
    rotate_tmp = tempfile.mkdtemp(prefix=".coordinador-", dir=os.path.dirname(rotate_dst))
    made.append(rotate_tmp)
    shutil.copytree(rotate_src, os.path.join(rotate_tmp, "rotate-room-chat"), symlinks=True)
    if memory_block:
        memory_new = tempfile.mkdtemp(prefix=".coordinador-", dir=home)
        made.append(memory_new)
        shutil.copytree(os.path.join(memory_tmp, "memory-repo"), os.path.join(memory_new, "memory-repo"), symlinks=True)
    soul_tmp = temp_file(soul, soul_text)
    # Then put in place, in that order; each step leaves how to undo it.
    put(settings, settings_tmp)
    put(listfile, list_tmp)
    if os.path.lexists(skill_dst):
        old_skill = os.path.join(skill_tmp, "old")
        os.rename(skill_dst, old_skill)
        undo.append(lambda: os.rename(old_skill, skill_dst))
    os.rename(os.path.join(skill_tmp, "coordinador"), skill_dst)
    undo.append(lambda: shutil.rmtree(skill_dst))
    if os.path.lexists(rotate_dst):
        old_rotate = os.path.join(rotate_tmp, "old")
        os.rename(rotate_dst, old_rotate)
        undo.append(lambda: os.rename(old_rotate, rotate_dst))
    os.rename(os.path.join(rotate_tmp, "rotate-room-chat"), rotate_dst)
    undo.append(lambda: shutil.rmtree(rotate_dst))
    if memory_block:
        if os.path.lexists(memory_dst):
            old_memory = os.path.join(memory_new, "old")
            os.rename(memory_dst, old_memory)
            undo.append(lambda: os.rename(old_memory, memory_dst))
        os.rename(os.path.join(memory_new, "memory-repo"), memory_dst)
        undo.append(lambda: shutil.rmtree(memory_dst))
    put(soul, soul_tmp)
except OSError as e:
    rollback()
    cleanup()
    fail(73, f"could not write in {home} ({e}); what was there before was put back")
cleanup()

print(f"Installed the coordinador of {project} in {home}:")
print(f"  {settings}: guardrails hook -> {os.path.join(kit, 'scripts', 'agents', 'guardrails.py')}")
print(f"  {listfile}: {len(lst['repos'])} repo(s)")
print(f"  {skill_dst}")
print(f"  {rotate_dst}")
print(f"  {soul}: coordinador section" + (", with the rules block" if rules_block else ""))
if memory_block:
    print(f"  {memory_dst}: the shared memory, at the SHA of memory.lock")
PY
