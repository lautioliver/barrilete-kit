#!/usr/bin/env bash
# Prepares the implementation of an issue: validates it can be taken, assigns it
# and creates the branch. Prints the issue context for the agent.
# Usage: prepare.sh <issue number> [--review] [--worktree] [--hotfix] [--name <desc>] | --test | --done
#   --review:  only validates and prints; does not assign or create the branch.
#   --name:    the description of the branch, instead of taking it from the title.
#   --worktree: creates (or resumes) the branch in the worktree of ADR-008, without touching the current
#               checkout: ../<repo>-wt/develop (standalone issue or hotfix) or ../<repo>-wt/<N> (sub-issue
#               of epic #N). Prints "Worktree: <path>".
#   --hotfix:  branch claude/hotfix/<n>-<desc> from main, PR to main.
#   --test:    from ../<repo>-wt/<N>, creates or moves ../<repo>-wt/<N>-test to its tip.
#   --done:    from ../<repo>-wt/develop, leaves it on a detached HEAD on origin/<base>.
set -euo pipefail
USO="Usage: $0 <issue number> [--review] [--worktree] [--hotfix] [--name <desc>] | --test | --done | --help"
if [ "${1:-}" = "--help" ] || [ "${1:-}" = "-h" ]; then
  cat <<AYUDA
$USO

Validates that the issue can be taken (open, not an epic, not blocked, no other person
assigned, no uncommitted changes), assigns it, creates the branch claude/<n>-<description>
from the base branch (or resumes the issue one, claude/<n>-* or claude/<type>/<n>-*, even if the
title changed; if there is more than one, it fails and lists them) and prints the issue with its
context. A branch of the issue that only exists on origin is not resumed on its own (nobody reviewed
it): it fails and says how to fetch it and look at its commits; once fetched, it is resumed.

With "agent_branch_type": true in .agent-kit.json the branch is claude/<type>/<n>-<desc>:
<type> comes from the type: label (feature→feat, bug→fix, task→chore, docs, audit; without
it, claude/<n>-<desc>); <desc>, from the title without the "Audit <area>:" prefix, the leading
verb (except in bugs and audits) and filler words, in 30 characters at most without cutting words.

  --review   Only validates and prints: does not assign or create the branch.
  --hotfix   A hotfix (ADR-008 D1, D5): branch claude/hotfix/<n>-<desc> from origin/main and PR to main,
             whatever the base branch. With --worktree it goes in ../<repo>-wt/develop.
  --name <desc>
             Picks the description (e.g. for the second PR of an issue): creates that branch
             (or resumes it if it exists locally and its PR is not merged or closed; if it
             is, it fails: pick another name) even if the issue already has another one. If it
             only exists on origin, it fails like without --name. With --worktree, it goes
             in ../<repo>-wt/<n>-<desc>.
  --worktree  The same, but in its own worktree (../<repo>-wt/<n>), without touching the
              current checkout: useful to run several issues in parallel.
              - Prints "Worktree: <path>". Work there with absolute paths or
                git -C <path>: if the current directory is reset between commands,
                you would commit in the main checkout.
              - If the branch is already in a worktree outside ../<repo>-wt/, it fails without assigning.
              - Exit 75 if the worktree is busy: another live agent holds it (the message says who)
                or it has uncommitted changes. Nothing is assigned or switched.
              - Takes a lock (agent-lock, in the worktree's git directory; scripts/agents/worktree-lock.sh):
                if another live agent holds the worktree, it fails without assigning and says who.
                If it fails after taking a new lock, it releases it on exit.
                Subagents of one process set WORKTREE_LOCK_AGENT; release with WORKTREE_LOCK_AGENT=<name> worktree-lock.sh release <worktree>.
              - When the issue ends (PR opened), prepare.sh --done from develop/ (see below). An epic's
                worktree is removed when the epic closes (cleanup.sh, or by hand:
                git worktree remove <path>).
  --test     Run from an epic's worktree (../<repo>-wt/<N>): creates ../<repo>-wt/<N>-test on a
             detached HEAD at its tip (or moves it there if it exists and is clean) to run the full
             suite, and records the epic's worktree in <its git dir>/source-worktree. Prints
             "Test worktree: <path>". Does not call GitHub, so it does not check that <N> is an epic
             (an old ../<repo>-wt/<n> of an issue passes too), and it does not look at the lock of a
             suite running in <N>-test. It stays until the epic closes.
  --done     Run from ../<repo>-wt/develop when an issue ends (PR opened): leaves it on a detached
             HEAD on origin/<base>, so the next issue starts clean and the merged branch can be
             deleted. Exit 75 (nothing moved) with uncommitted changes or commits not on origin.
             It does not release the worktree lock.

Environment:
  BK_HUMAN   Login of the person responsible (a leading @ and the case are ignored). It wins
             over the token's user. Required when the agent runs with a GitHub App token
             (gh api user gives 403): without it, the script stops with exit 64.
  AGENT_BRANCH_TYPE
             1 or 0: wins over "agent_branch_type" of .agent-kit.json.
AYUDA
  exit 0
fi
# The worktrees go next to the main checkout (the first in the list), even if this is run from another one.
wt_raiz() {
  local raiz
  raiz=$(git worktree list --porcelain | awk '/^worktree /{print substr($0, 10); exit}')
  raiz=$(cd "$raiz" && pwd -P)
  echo "$(dirname "$raiz")/$(basename "$raiz")-wt"
}
# es_worktree <path>: whether <path> is a registered worktree of this repo.
es_worktree() {
  local w
  while IFS= read -r w; do
    [ -d "$w" ] && [ "$(cd "$w" && pwd -P)" = "$1" ] && return 0
  done < <(git worktree list --porcelain | sed -n 's/^worktree //p')
  return 1
}
sucio() { [ -n "$(git -C "$1" status --porcelain)" ]; }
# --test (ADR-008 D3): from <repo>-wt/<N>, <repo>-wt/<N>-test on a detached HEAD at its tip.
if [ "${1:-}" = "--test" ]; then
  [ $# -eq 1 ] || { echo "$USO" >&2; exit 64; }
  WTR=$(wt_raiz)
  actual=$(cd "$(git rev-parse --show-toplevel)" && pwd -P)
  if [ "$(dirname "$actual")" != "$WTR" ] || ! [[ "$(basename "$actual")" =~ ^[0-9]+$ ]]; then
    echo "prepare.sh --test: run it from the epic's worktree, $WTR/<N> (here: $actual)." >&2; exit 64
  fi
  TEST="$actual-test"; punta=$(git -C "$actual" rev-parse HEAD)
  sucio "$actual" && echo "Warning: the uncommitted changes of $actual are not in the test worktree." >&2
  if [ -e "$TEST" ]; then
    es_worktree "$TEST" || { echo "prepare.sh --test: $TEST exists and is not a worktree of this repo." >&2; exit 1; }
    sucio "$TEST" && { echo "prepare.sh --test: $TEST has uncommitted changes; clean it before moving it." >&2; exit 75; }
    git -C "$TEST" switch -q --detach "$punta"
  else
    git worktree add -q --detach "$TEST" "$punta"
  fi
  printf '%s\n' "$actual" >"$(git -C "$TEST" rev-parse --absolute-git-dir)/source-worktree"
  echo "Test worktree: $TEST"
  echo "From: $actual at $(git -C "$actual" rev-parse --short HEAD) (detached HEAD)"
  exit 0
fi
HACER=""
if [ "${1:-}" = "--done" ]; then
  [ $# -eq 1 ] || { echo "$USO" >&2; exit 64; }
  HACER="done"; N=""; shift
else
  N="${1:?$USO}"; N="${N#\#}"; shift
fi
REVISAR=""; WORKTREE=""; NOMBRE=""; HOTFIX=""
while [ $# -gt 0 ]; do
  case "$1" in
    --review) REVISAR=1 ;;
    --worktree) WORKTREE=1 ;;
    --hotfix) HOTFIX=1 ;;
    --name) [ $# -ge 2 ] && [ -n "$2" ] && [[ "$2" != --* ]] || { echo "$USO" >&2; exit 64; }
            NOMBRE="$2"; shift ;;
    --name=?*) NOMBRE="${1#--name=}" ;;
    *) echo "$USO" >&2; exit 64 ;;
  esac
  shift
done
[ -n "$HACER" ] || [[ "$N" =~ ^[0-9]+$ ]] || { echo "$USO" >&2; exit 64; }
BASE="${BASE:-<BASE_BRANCH>}"   # the template init replaces <BASE_BRANCH>
# Uninitialized template (the placeholder is still there): the remote default branch, with a warning.
if [[ "$BASE" == "<"*">" ]]; then
  defecto=$(git symbolic-ref -q --short refs/remotes/origin/HEAD 2>/dev/null || true); defecto="${defecto#origin/}"
  [ -n "$defecto" ] || defecto=$(git ls-remote --symref origin HEAD 2>/dev/null | sed -n 's|^ref: refs/heads/\([^[:space:]]*\)[[:space:]]*HEAD$|\1|p')
  [ -n "$defecto" ] || { echo "prepare.sh: the base branch is not configured ($BASE). Set BASE=<branch>." >&2; exit 64; }
  echo "Warning: the base branch is not configured ($BASE); using the remote default branch, $defecto. For another one, set BASE." >&2
  BASE="$defecto"
fi
# A hotfix comes off main and its PR goes to main, whatever the base (ADR-008 D1, D5).
[ -n "$HOTFIX" ] && BASE=main
# --done (ADR-008 D1): develop/ goes back to a detached HEAD on origin/<base> when an issue ends.
if [ "$HACER" = "done" ]; then
  WTR=$(wt_raiz)
  actual=$(cd "$(git rev-parse --show-toplevel)" && pwd -P)
  [ "$actual" = "$WTR/develop" ] || { echo "prepare.sh --done: run it from $WTR/develop (here: $actual)." >&2; exit 64; }
  sucio "$actual" && { echo "prepare.sh --done: $actual has uncommitted changes. Commit and push them, or discard them." >&2; exit 75; }
  rama=$(git branch --show-current)
  # What matters is the commits, not whether the branch is on origin: a branch with no commits of its own can be left
  # without pushing it, and commits on a detached HEAD would be lost just the same.
  git fetch -q origin || { echo "prepare.sh --done: could not fetch origin (network or permissions?)." >&2; exit 1; }
  if [ -n "$(git rev-list -1 HEAD --not --remotes=origin)" ]; then
    echo "prepare.sh --done: ${rama:-the detached HEAD} has commits that are not on origin. Push them first (git push origin HEAD)." >&2; exit 75
  fi
  git switch -q --detach "origin/$BASE"
  echo "Worktree: $actual is on origin/$BASE (detached HEAD)."
  [ -n "$rama" ] && echo "The branch $rama stays: delete it once its PR is merged."
  exit 0
fi
REPO=$(gh repo view --json nameWithOwner -q .nameWithOwner)
# The responsible person: BK_HUMAN (an agent that runs as a GitHub App has no "authenticated user": gh api user
# gives 403 and a bot cannot be assigned), or else the user of the token.
YO="${BK_HUMAN:-}"
if [ -z "$YO" ]; then
  yo_err=""
  if ! YO=$(gh api user -q .login 2>&1); then yo_err="$YO"; YO=""; fi
  if [ -z "$YO" ]; then
    echo "prepare.sh: could not tell who is responsible. gh api user said: $yo_err" >&2
    echo "If the token has no user (a GitHub App?), set BK_HUMAN=<login of the person who launched the agent>; otherwise fix the gh error above." >&2
    exit 64
  fi
fi
# GitHub logins are case-insensitive and have no @: normalize so the comparisons and --add-assignee work.
YO="${YO#@}"; YO=$(printf '%s' "$YO" | LC_ALL=C tr '[:upper:]' '[:lower:]')
[[ "$YO" =~ ^[a-z0-9]([a-z0-9-]*[a-z0-9])?$ ]] || { echo "prepare.sh: '$YO' is not a valid GitHub login (check BK_HUMAN)." >&2; exit 64; }

issue=$(gh api "repos/$REPO/issues/$N")
error() { echo "CANNOT TAKE #$N: $*" >&2; exit 1; }

[ "$(jq -r '.pull_request // empty' <<<"$issue")" ] && error "it is a PR, not an issue."
[ "$(jq -r .state <<<"$issue")" = "open" ] || error "it is closed."
if [ "$(jq -r '(.sub_issues_summary.total // 0) > (.sub_issues_summary.completed // 0)' <<<"$issue")" = "true" ]; then
  ver=""
  [ -f .claude/skills/project-status/available.sh ] && ver=" (see .claude/skills/project-status/available.sh)"
  error "it is an epic with open sub-issues. Implement its sub-issues$ver."
fi
# Issue dependencies are a new GitHub feature: if the repo does not have it (404), it continues without blockers.
bloq=""
if deps=$(gh api "repos/$REPO/issues/$N/dependencies/blocked_by" 2>/dev/null); then
  bloq=$(jq -r '[.[] | select(.state == "open") | "#\(.number) \(.title)"] | join("; ")' <<<"$deps")
fi
[ -n "$bloq" ] && error "it is blocked by: $bloq"
otros=$(jq -r --arg yo "$YO" '[.assignees[].login | select(ascii_downcase != $yo)] | join(", ")' <<<"$issue")
# Assigned = responsible (create-issue assigns it according to .github/team.json): it belongs to that person.
[ -n "$otros" ] && error "it belongs to $otros (responsible). Ask them for it or reassign it: gh issue edit $N --remove-assignee <login> --add-assignee $YO"

titulo=$(jq -r .title <<<"$issue")
# The project's options (.agent-kit.json at the root of the repo; the env var wins, for the tests).
kit_json="$(git rev-parse --show-toplevel)/.agent-kit.json"
kit_opcion() { [ -f "$kit_json" ] && jq -r "$1 // empty" "$kit_json" 2>/dev/null || true; }
case "${AGENT_BRANCH_TYPE:-$(kit_opcion .agent_branch_type)}" in 1|true) CON_TIPO=1 ;; *) CON_TIPO="" ;; esac
IDIOMA=$(kit_opcion .language); [ "$IDIOMA" = es ] || IDIOMA=en
TIPO=""
if [ -n "$CON_TIPO" ]; then
  TIPO=$(jq -r '[.labels[].name | select(startswith("type:") or startswith("tipo:")) | sub("^(type|tipo):"; "")] | first // empty' <<<"$issue")
  case "$TIPO" in feature) TIPO=feat ;; bug) TIPO=fix ;; task) TIPO=chore ;; esac
  TIPO=$(printf '%s' "$TIPO" | LC_ALL=C tr -cd '[:lower:]' | cut -c1-20)
fi
# slug <text> <mode>: lowercase, no accents, only [a-z0-9-].
#   cut (claude/<n>-…): ≤ 40 characters, as always. name (--name): ≤ 50 characters, no word cut.
#   prune (claude/<type>/<n>-…): without the "Audit <area>:" prefix, the leading verb (except in bugs and
#   audits: their title may start with the symptom) and filler words, ≤ 30 characters without cutting words.
#   In Spanish the leading verb is the one ending in -ar/-er/-ir ("PR 1 mergeado" keeps "pr").
slug() {
  printf '%s' "$1" | MODO="$2" TIPO="$TIPO" IDIOMA="$IDIOMA" perl -CS -MUnicode::Normalize -0777 -ne '
    my $t = lc NFD($_); $t =~ s/\pM//g;
    if ($ENV{MODO} eq "cut") { $t =~ s/[^a-z0-9]+/-/g; $t =~ s/^-+|-+$//g; $t =~ s/^(.{1,40})(-.*)?$/$1/ if length($t) > 40; print $t; exit; }
    my @p;
    if ($ENV{MODO} eq "prune") {
      $t = $1 if $t =~ /^(?:audit|auditoria)\b[^:\n]{0,60}:\s*(\S.*)$/s;
      my @todas = grep { length } split /[^a-z0-9]+/, $t;
      @p = @todas;
      my $verbo = $ENV{IDIOMA} eq "es" ? qr/^[a-z]{3,}(?:ar|er|ir)$/ : qr/^[a-z]+$/;
      shift @p if @p > 1 && $ENV{TIPO} !~ /^(?:fix|audit)$/ && $p[0] =~ $verbo;
      my @relleno = $ENV{IDIOMA} eq "es"
        ? qw(el la los las lo un una unos unas de del al a en y e o u que con por para se su sus es entre como)
        : qw(the a an of to in on at by for from with and or is are as into between that);
      my %relleno = map { $_ => 1 } @relleno;
      @p = grep { !$relleno{$_} } @p;
      @p = @todas unless @p;
    } else { @p = grep { length } split /[^a-z0-9]+/, $t; }
    my $max = $ENV{MODO} eq "prune" ? 30 : 50;
    my $s = "";
    for my $w (@p) { my $n = $s eq "" ? $w : "$s-$w"; last if length($n) > $max; $s = $n; }
    $s = substr($p[0], 0, $max) if $s eq "" && @p;
    print $s;'
}
if [ -n "$NOMBRE" ]; then desc=$(slug "$NOMBRE" name)
elif [ -n "$CON_TIPO" ]; then desc=$(slug "$titulo" prune)
else desc=$(slug "$titulo" cut); fi
[ -n "$desc" ] || { [ -n "$NOMBRE" ] && { echo "$USO" >&2; exit 64; }; desc=issue; }
# <n>-test is the name of an epic's test worktree (ADR-008 D3): an issue's worktree cannot take it.
[ -n "$WORKTREE" ] && [ "$desc" = test ] && { echo "prepare.sh: --worktree --name test is reserved for the test worktree of an epic (<N>-test). Pick another name." >&2; exit 64; }
# A hotfix of an agent is claude/hotfix/<n>-<desc>: the claude/ prefix keeps the CI checks of agent PRs (#376).
[ -n "$HOTFIX" ] && TIPO=hotfix
RAMA="claude/${TIPO:+$TIPO/}$N-$desc"
# If the issue already has a branch (claude/<n>-* or claude/<type>/<n>-*, whatever the option says, local or
# on origin), that one is resumed even if the title changed after taking it (#41) or the project turned the
# option on; one that only exists on origin is never resumed on its own (#331, below). With more than one none is chosen: they are listed. The ones of an already merged or closed PR
# do not count: a reopened issue starts again. With --name only that branch counts, and if its PR is already
# merged or closed it fails: the name is taken.
if [ -n "$NOMBRE" ]; then
  del_issue() { grep -xF "$RAMA" || true; }
else
  del_issue() { grep -E "^claude/([a-z]{1,20}/)?$N-[^/]+$" || true; }
fi
locales=$(git for-each-ref --format='%(refname:strip=2)' "refs/heads/claude/" | del_issue)
remotas=$(git ls-remote --heads origin "claude/$N-*" "claude/*/$N-*") || error "could not query the branches of origin (network or permissions?). Without that I could create a second branch for the issue."
remotas=$(awk '{sub("^refs/heads/", "", $2); print $2}' <<<"$remotas" | del_issue)
existentes=""
for r in $(printf '%s\n%s\n' "$locales" "$remotas" | sort -u); do
  estado=$(gh pr list -R "$REPO" --head "$r" --state all --json state -q '.[0].state' 2>/dev/null || true)
  case "$estado" in
    MERGED|CLOSED)
      # With --name the name is fixed: a new branch cannot be created with it.
      [ -z "$NOMBRE" ] || error "the PR of $r is already $(tr '[:upper:]' '[:lower:]' <<<"$estado"): create the branch with another --name <desc>."
      continue ;;
  esac
  existentes+="$r"$'\n'
done
existentes=$(sed '/^$/d' <<<"$existentes")
if [ "$(grep -c . <<<"$existentes")" -gt 1 ]; then
  error "it has more than one branch: $(paste -sd ' ' - <<<"$existentes"). Delete the extra ones, resume one by hand or create another one with --name <desc>."
fi
[ -n "$existentes" ] && RAMA="$existentes"
# Only on origin: it is not resumed on its own (#331), not even asked for by name (--name): anyone with push
# access can push claude/<n>-… (and the --name ones are guessable: segunda, pr-2), and in the checkout the
# Claude Code hooks (.claude/settings.json) would run that branch's scripts. It is fetched by hand after
# looking at it, and then it is resumed as a local one.
SOLO_REMOTA=""; SIN_REVISAR=""; EN_ORIGIN=()
[ -n "$existentes" ] && ! grep -qx "$RAMA" <<<"$locales" && SOLO_REMOTA=1
# Whoever pushed it picks the name, and the person pastes the command: it goes quoted (;, $( and | are valid in a ref).
if [ -n "$SOLO_REMOTA" ]; then
  r=$(printf '%q' "$RAMA")
  SIN_REVISAR="the issue already has a branch that only exists on origin, not reviewed: $r. To resume it, fetch it and look at its changes: git fetch origin $r:$r && git log -p $(printf '%q' "origin/$BASE")..$r — then run prepare.sh again (it resumes it as a local one). For another branch: --name <another desc>."
fi
grep -qx "$RAMA" <<<"$remotas" && EN_ORIGIN=("refs/heads/$RAMA:refs/remotes/origin/$RAMA")
# gh prints the 404 JSON on stdout when there is no epic: the exit code is used.
# Only a 404 means "no epic": with --worktree, another error would put a sub-issue in develop/ (and it would stay there).
padre=""; padre_err=$(mktemp)
if ! padre=$(gh api "repos/$REPO/issues/$N/parent" 2>"$padre_err"); then
  padre=""
  if [ -n "$WORKTREE" ] && ! grep -q "HTTP 404" "$padre_err"; then
    echo "CANNOT TAKE #$N: could not tell whether it belongs to an epic (gh api .../parent: $(head -c 300 "$padre_err")). Try again." >&2
    rm -f "$padre_err"; exit 1
  fi
fi
rm -f "$padre_err"
# The worktree (ADR-008): <repo>-wt/<N> for a sub-issue of epic #N, <repo>-wt/develop for a standalone issue or a
# hotfix; with --name, <repo>-wt/<n>-<desc>. DEFECTO is the one without --name.
if [ -n "$WORKTREE" ]; then
  WTR=$(wt_raiz)
  epica=""; [ -n "$padre" ] && [ -z "$HOTFIX" ] && epica=$(jq -r '.number // empty' <<<"$padre")
  [[ "$epica" =~ ^[0-9]+$ ]] || epica=""
  DEFECTO="$WTR/${epica:-develop}"
  WT="$DEFECTO"; [ -n "$NOMBRE" ] && WT="$WTR/$N-$desc"
fi

echo "# Issue #$N: $titulo"
echo "Labels: $(jq -r '[.labels[].name] | join(", ")' <<<"$issue")"
echo "URL: $(jq -r .html_url <<<"$issue")"
[ -n "$padre" ] && echo "Epic: $(jq -r '"#\(.number) \(.title)"' <<<"$padre")"
bloquea=""
if deps=$(gh api "repos/$REPO/issues/$N/dependencies/blocking" 2>/dev/null); then
  bloquea=$(jq -r '[.[] | select(.state == "open") | "#\(.number)"] | join(", ")' <<<"$deps")
fi
[ -n "$bloquea" ] && echo "Blocks: $bloquea (when this one is closed, they get unblocked)"
echo
jq -r '.body // "(no body)"' <<<"$issue"
comentarios=$(gh api "repos/$REPO/issues/$N/comments" -q '.[] | "\n--- @\(.user.login):\n\(.body)"')
[ -n "$comentarios" ] && { echo; echo "## Comments"; echo "$comentarios"; }
echo

if [ -n "$REVISAR" ]; then
  [ -n "$SIN_REVISAR" ] && echo "Warning: $SIN_REVISAR" >&2
  echo "(--review: nothing was assigned and no branch was created. Proposed branch: $RAMA${WORKTREE:+, proposed worktree: $WT})"
  exit 0
fi
# Before fetching, switching, locking or assigning: nothing is left half done.
[ -n "$SIN_REVISAR" ] && error "$SIN_REVISAR"

# Several agents in parallel can collide on the .git locks: only that is retried.
# Fetches the base and, if the issue already has a branch on origin, that one too (to resume or compare).
traer() {
  local intento err
  for intento in 1 2 3; do
    err=$(git fetch -q origin "$BASE" ${EN_ORIGIN[@]+"${EN_ORIGIN[@]}"} 2>&1) && return 0
    grep -Eq "\.lock'|cannot lock ref" <<<"$err" || break
    [ "$intento" -lt 3 ] && sleep "$intento"
  done
  echo "$err" >&2; return 1
}
# The local branch is behind the origin one (another clone pushed): a warning is printed, nothing is overwritten.
atrasada() {
  [ ${#EN_ORIGIN[@]} -gt 0 ] && git show-ref -q --verify "refs/heads/$RAMA" \
    && ! git merge-base --is-ancestor "origin/$RAMA" "$RAMA" \
    && echo "Warning: origin/$RAMA has commits that your local branch does not have. Fetch them (git pull --ff-only) before continuing." >&2
  return 0
}

# Where the branch already is (if it is). prune forgets the worktrees whose folder was deleted by hand.
git worktree prune
en_uso=$(git worktree list --porcelain | awk -v r="branch refs/heads/$RAMA" '/^worktree /{w=substr($0, 10)} $0 == r {print w}')
if [ -n "$en_uso" ]; then
  [ -d "$en_uso" ] || error "the branch $RAMA is in a locked worktree whose folder does not exist ($en_uso). If nobody uses it: git worktree unlock \"$en_uso\" && git worktree prune"
  en_uso=$(cd "$en_uso" && pwd -P)
  # A branch already in a worktree of <repo>-wt/ (develop/, <N>/, an old <n>/) is resumed there.
  [ -n "$WORKTREE" ] && [ "$(dirname "$en_uso")" = "$WTR" ] && WT="$en_uso"
fi

if [ -z "$WORKTREE" ]; then
  [ -n "$(git status --porcelain)" ] && error "there are uncommitted changes in the working tree."
  actual=$(cd "$(git rev-parse --show-toplevel)" && pwd -P)
  [ -n "$en_uso" ] && [ "$en_uso" != "$actual" ] && error "the branch $RAMA is already in use in another worktree: $en_uso"
  # First the branch, then the assignment: if something fails, the issue is not left assigned.
  traer
  if git show-ref -q --verify "refs/heads/$RAMA"; then
    git switch -q "$RAMA"; echo "Existing branch: $RAMA (resuming)"; atrasada
  else
    git switch -q -c "$RAMA" "origin/$BASE"; echo "New branch: $RAMA (from origin/$BASE)"
  fi
  echo "PR base: $BASE"
  gh issue edit "$N" -R "$REPO" --add-assignee "$YO" >/dev/null
  echo "Assigned to @$YO."
  exit 0
fi

# --worktree: the worktree is validated and created before assigning, so a failure does not leave the issue assigned.
[ -n "$en_uso" ] && [ "$en_uso" != "$WT" ] && error "the branch $RAMA is already in use in another worktree: $en_uso"
# A busy worktree exits with 75: another live agent holds it, or it has uncommitted changes (ADR-008 D1).
ocupado() { echo "CANNOT TAKE #$N: $*" >&2; exit 75; }
CAMBIAR=""
if [ -n "$en_uso" ]; then
  [ -n "$(git -C "$WT" status --porcelain)" ] && error "there are uncommitted changes in the worktree $WT."
elif [ -e "$WT" ]; then
  # develop/ and <N>/ are shared: the branch is switched there, one issue at a time.
  es_worktree "$WT" || error "$WT already exists and is not a worktree of this repo."
  # A --name worktree (<n>-<desc>) belongs to its branch: it is not switched.
  [ "$WT" = "$DEFECTO" ] || error "$WT already exists and is not the worktree of $RAMA."
  CAMBIAR=1
fi
# #267: a worktree has one live owner. Claiming it is how this agent says "mine"; if another live agent
# already holds it, stop: it is not shared (scripts/agents/worktree-lock.sh). A new worktree is claimed after creating it.
# If prepare.sh fails after taking a new lock, it releases it on exit: an agent that did not start does not keep
# the worktree. A lock that was already this agent's before (renewed) is kept.
CANDADO_SH="$(dirname "${BASH_SOURCE[0]}")/../../../scripts/agents/worktree-lock.sh"
soltar_si_falla() {
  local rc=$?
  [ "$rc" -ne 0 ] && [ -n "$CANDADO_NUEVO" ] && "$CANDADO_SH" release "$WT" >/dev/null 2>&1
  exit "$rc"
}
tomar_candado() {
  local r previo
  previo=$("$CANDADO_SH" status "$WT") \
    || error "could not read the lock of the worktree $WT (scripts/agents/worktree-lock.sh failed)."
  r=$("$CANDADO_SH" claim "$WT") \
    || error "could not take the lock of the worktree $WT (scripts/agents/worktree-lock.sh failed)."
  case "$r" in
    claimed)
      CANDADO=1
      case "$previo" in free|stale) CANDADO_NUEVO=1; trap soltar_si_falla EXIT ;; esac ;;
    held:*) ocupado "the worktree $WT is in use. ${r#held: }" ;;
    *) error "unexpected answer taking the lock of the worktree $WT: $r" ;;
  esac
}
CANDADO=""; CANDADO_NUEVO=""
[ -d "$WT" ] && tomar_candado
[ -n "$CAMBIAR" ] && sucio "$WT" && ocupado "the worktree $WT has uncommitted changes (of another issue?). Commit and push them, or discard them, before switching it to $RAMA."
traer
if [ -n "$en_uso" ]; then
  echo "Existing branch: $RAMA (resuming)"; atrasada
elif [ -n "$CAMBIAR" ] && git show-ref -q --verify "refs/heads/$RAMA"; then
  git -C "$WT" switch -q "$RAMA"; echo "Existing branch: $RAMA (resuming)"; atrasada
elif [ -n "$CAMBIAR" ] && [ -n "$SOLO_REMOTA" ]; then
  git -C "$WT" switch -q --no-track -c "$RAMA" "origin/$RAMA"; echo "Existing branch: $RAMA (resuming from origin)"
elif [ -n "$CAMBIAR" ]; then
  git -C "$WT" switch -q --no-track -c "$RAMA" "origin/$BASE"; echo "New branch: $RAMA (from origin/$BASE)"
elif git show-ref -q --verify "refs/heads/$RAMA"; then
  mkdir -p "$(dirname "$WT")"; git worktree add -q "$WT" "$RAMA"
  echo "Existing branch: $RAMA (resuming)"; atrasada
else
  mkdir -p "$(dirname "$WT")"; git worktree add -q --no-track -b "$RAMA" "$WT" "origin/$BASE"
  echo "New branch: $RAMA (from origin/$BASE)"
fi
[ -n "$CANDADO" ] || tomar_candado
gh issue edit "$N" -R "$REPO" --add-assignee "$YO" >/dev/null
echo "Worktree: $WT"
echo "PR base: $BASE"
echo "Assigned to @$YO."
