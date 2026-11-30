#!/usr/bin/env bash
# Cleans up what agents leave behind in ../<repo>-wt/ (ADR-008) and lists the branches of closed issues:
# - develop/ is never removed;
# - <n>/, <N>-test/ and <n>-<desc>/ (prepare.sh --worktree, --test, --name) go when issue/epic #n closes, unless their
#   branch has an open PR (some projects close the issue when opening it);
# - review-<pr>-<suffix>/ goes when PR #pr closes;
# - any other registered worktree is loose (also one named with digits that are not an issue on GitHub, a 404): it
#   goes unless its branch has an open PR;
# - what is not a registered worktree (copies, drafts) is listed as loose and never removed.
# A worktree with uncommitted changes, with commits that are not on origin (nor the head of one of its closed or merged PRs:
# a squash merge with the branch deleted, a review on refs/review), or whose lock (worktree-lock.sh) a live agent holds is
# only listed, never removed; --delete checks that again right before removing it. One whose folder was deleted by
# hand is listed with the hint to run git worktree prune.
# - the claude/<n>-… and claude/<type>/<n>-… branches (local or remote) whose PR was closed without merging: they are only listed, with
#   the command to delete them (git push origin --delete; gh pr close --delete-branch fails from a
#   detached HEAD). Deleting a branch can lose work, so the person decides. It is decided
#   by the state of the PR on GitHub, not by ancestry (works with squash and rebase).
# Without --delete it only lists; --delete only removes worktrees. It never removes
# any if unsaved retros remain in <common .git>/pending-retros/ (or in retros-pendientes/, the 0.9 name): the run is not
# considered closed until they are saved with retro.sh.
# Usage: cleanup.sh [--delete]
set -euo pipefail
DELETE=""
case "${1:-}" in
  "") ;;
  --delete) DELETE=1 ;;
  *) echo "Usage: $0 [--delete]" >&2; exit 64 ;;
esac
REPO=$(gh repo view --json nameWithOwner -q .nameWithOwner)
PENDIENTES="$(git rev-parse --path-format=absolute --git-common-dir)/pending-retros"
PENDIENTES_VIEJO="$(git rev-parse --path-format=absolute --git-common-dir)/retros-pendientes"  # 0.9
errores=0

# Is the issue (or the PR: $3) closed? 0: closed, 1: open or could not be read (it says so and counts it as an error,
# and it is not touched), 2: GitHub says there is no such issue (404). The state of each issue is requested only once
# (bash 3.2: no associative arrays).
ESTADOS=$'\n'
cerrado() {
  local estado json
  estado=$(sed -n "s/^$1=//p" <<<"$ESTADOS")
  if [ -z "$estado" ]; then
    if json=$(gh api "repos/$REPO/issues/$1" 2>/dev/null) && estado=$(jq -er .state <<<"$json" 2>/dev/null); then :
    elif jq -e '.status == "404"' <<<"$json" >/dev/null 2>&1; then estado=missing
    else
      echo "Could not read the state of ${3:-issue} #$1 ($2): is gh authenticated? Not touching it." >&2
      estado=error; errores=1
    fi
    ESTADOS+="$1=$estado"$'\n'
  fi
  case $estado in closed) return 0 ;; missing) return 2 ;; *) return 1 ;; esac
}

# Does the branch have an open PR? Some projects close the issue when opening the PR: the worktree
# is still needed to fix what the review asks for. 0: open, 1: not open, 2: could not read them (it is not touched).
# It leaves in CABEZAS the head commits of its closed or merged PRs (they are on GitHub even if the branch is not on origin).
CABEZAS=""
pr_abierto() {
  local json abiertos
  CABEZAS=""
  [ -n "$1" ] || return 1
  if ! json=$(gh pr list --head "$1" --state all --json state,headRefOid 2>/dev/null) \
    || ! abiertos=$(jq -r '[.[] | select(.state == "OPEN")] | length' <<<"$json" 2>/dev/null) \
    || ! CABEZAS=$(jq -r '[.[] | select(.state != "OPEN") | .headRefOid // empty] | join(" ")' <<<"$json" 2>/dev/null); then
    echo "Could not read the PRs of $1: not touching it." >&2; errores=1; CABEZAS=""; return 2
  fi
  [ "${abiertos:-0}" != 0 ]
}

# ../<repo>-wt next to the main worktree, as prepare.sh builds it.
RAIZ_PRINCIPAL=$(git worktree list --porcelain | awk '/^worktree /{print substr($0, 10); exit}')
RAIZ_PRINCIPAL=$(cd "$RAIZ_PRINCIPAL" && pwd -P)
WTR="$(dirname "$RAIZ_PRINCIPAL")/$(basename "$RAIZ_PRINCIPAL")-wt"
LOCK="$(cd "$(dirname "$0")/../../.." && pwd)/scripts/agents/worktree-lock.sh"

# Why a worktree that could go must stay (empty: it can be removed). It runs in $( ), so it cannot set errores.
# $2: the head commits of its closed or merged PRs, separated by spaces: a HEAD that is one of them is on GitHub.
retenido() {
  local estado cabeza
  if [ -n "$(git -C "$1" status --porcelain 2>/dev/null)" ]; then echo "with uncommitted changes"; return; fi
  if [ -n "$(git -C "$1" rev-list HEAD --not --remotes=origin 2>/dev/null | head -1)" ]; then
    cabeza=$(git -C "$1" rev-parse HEAD 2>/dev/null) || cabeza=""
    if [ -z "$cabeza" ] || [[ " ${2:-} " != *" $cabeza "* ]]; then echo "with commits not on origin"; return; fi
  fi
  if ! estado=$("$LOCK" status "$1" 2>/dev/null); then echo "could not read its lock"; return; fi
  case "$estado" in held*) echo "held by a live agent" ;; esac
}

cerrados=(); retenidos=(); sueltos=()
REGISTRADOS=$(git worktree list --porcelain | sed -n 's/^worktree //p')
while read -r ruta; do
  [ -n "$ruta" ] || continue
  nombre="${ruta##*/}"
  [ "$nombre" = develop ] && continue
  # Its folder was deleted by hand: git still has it registered until git worktree prune.
  if [ ! -d "$ruta" ]; then retenidos+=("$ruta (registered, but its folder is gone: run git worktree prune)"); continue; fi
  rama=$(git -C "$ruta" branch --show-current 2>/dev/null || true)
  # <n>, <N>-test, <n>-<desc> or review-<pr>-<suffix>; if GitHub has no #n (404), the name means nothing: loose.
  tipo=suelto; r=0
  if [[ "$nombre" =~ ^([0-9]+)(-[a-z0-9-]+)?$ ]]; then
    n="${BASH_REMATCH[1]}"; r=0; cerrado "$n" "$ruta" || r=$?; tipo=issue
  elif [[ "$nombre" =~ ^review-([0-9]+)-.+$ ]]; then
    n="${BASH_REMATCH[1]}"; r=0; cerrado "$n" "$ruta" PR || r=$?; tipo=review   # a PR is an issue in the GitHub API
  fi
  if [ "$r" = 1 ]; then continue; fi       # open, or could not be read
  if [ "$r" = 2 ]; then tipo=suelto; fi   # 404
  if [ "$tipo" = issue ]; then
    r=0; pr_abierto "$rama" || r=$?
    case $r in
      0) continue ;;
      2) retenidos+=("$ruta (issue #$n closed, could not read its PRs: not removed)"); continue ;;
    esac
    motivo="issue #$n closed"
  elif [ "$tipo" = review ]; then
    # A review is detached on refs/review/<pr>-<suffix>: its HEAD is the head of the PR, not on origin.
    CABEZAS=$(gh api "repos/$REPO/pulls/$n" 2>/dev/null | jq -r '.head.sha // empty' 2>/dev/null) || CABEZAS=""
    motivo="loose: PR #$n closed"
  else
    r=0; pr_abierto "$rama" || r=$?
    case $r in
      0) retenidos+=("$ruta (loose, its branch has an open PR: not removed)"); continue ;;
      2) retenidos+=("$ruta (loose, could not read its PRs: not removed)"); continue ;;
    esac
    motivo="loose"
  fi
  por=$(retenido "$ruta" "$CABEZAS")
  [ "$por" = "could not read its lock" ] && errores=1
  if [ -n "$por" ]; then retenidos+=("$ruta ($motivo, $por: not removed)")
  else cerrados+=("$ruta|$motivo|$CABEZAS"); fi
done < <(awk -v p="$WTR/" 'index($0, p) == 1 && index(substr($0, length(p) + 1), "/") == 0' <<<"$REGISTRADOS")

# What is in ../<repo>-wt and is not a registered worktree: listed, never removed.
for e in "$WTR"/* "$WTR"/.[!.]* "$WTR"/..?*; do
  [ -e "$e" ] || [ -L "$e" ] || continue   # a symlink whose target is gone is listed too
  grep -qxF -- "$e" <<<"$REGISTRADOS" || sueltos+=("$e")
done

# Branches of closed issues (local or remote, no fetch: listing changes nothing), by the state of their PR.
ramas=(); avisos=()
while read -r rama; do
  [[ "$rama" =~ ^claude/([a-z]{1,20}/)?([0-9]+)- ]] || continue
  cerrado "${BASH_REMATCH[2]}" "$rama" || continue
  if ! estados=$(gh pr list --head "$rama" --state all --json number,state 2>/dev/null | jq -r '[.[].state] | join(",")' 2>/dev/null); then
    echo "Could not read the PRs of $rama." >&2; errores=1; continue
  fi
  case ",$estados," in
    *,MERGED,*|*,OPEN,*) continue ;;   # merged (also squash or rebase) or still open
    ,,) avisos+=("$rama (issue closed without a PR: review it before deleting it)"); continue ;;
  esac
  if git rev-parse -q --verify "refs/heads/$rama" >/dev/null \
    && [ -n "$(git rev-list "$rama" --not --remotes=origin 2>/dev/null)" ]; then
    avisos+=("$rama (PR closed without merging, with unpushed commits)"); continue
  fi
  ramas+=("$rama")
done < <({ git for-each-ref --format='%(refname:short)' refs/heads/claude/
           git for-each-ref --format='%(refname:lstrip=3)' refs/remotes/origin/claude/; } | sort -u)

if [ $((${#cerrados[@]} + ${#retenidos[@]} + ${#sueltos[@]} + ${#ramas[@]} + ${#avisos[@]})) -eq 0 ]; then
  [ "$errores" = 0 ] && echo "Nothing to clean up."
  exit "$errores"
fi
for r in ${cerrados[@]+"${cerrados[@]}"}; do m=${r#*|}; echo "- worktree ${r%%|*} (${m%%|*})"; done
for r in ${retenidos[@]+"${retenidos[@]}"}; do echo "- worktree $r"; done
for r in ${sueltos[@]+"${sueltos[@]}"}; do echo "- $r (loose, not a registered worktree: not removed)"; done
# Branches that are still in a worktree: git branch -D fails until it is removed.
EN_WT=$(git worktree list --porcelain | sed -n 's|^branch refs/heads/||p')
for r in ${ramas[@]+"${ramas[@]}"}; do
  if [ -z "$DELETE" ] && grep -qxF "$r" <<<"$EN_WT"; then
    echo "- rama $r (PR closed without merging; it has a worktree: delete it after --delete)"
  else echo "- rama $r (PR closed without merging)"; fi
done
for r in ${avisos[@]+"${avisos[@]}"}; do echo "- rama $r"; done

# The commands to delete the branches, at the end: after removing the worktrees.
comandos_ramas() {
  [ ${#ramas[@]} -gt 0 ] || return 0
  echo; echo "Branches are not deleted automatically. If the person confirms, one by one:"
  local en_wt; en_wt=$(git worktree list --porcelain | sed -n 's|^branch refs/heads/||p')
  # The local one first and with &&: if it cannot be deleted (it is still in a worktree), the remote one is not touched.
  for r in "${ramas[@]}"; do
    if grep -qxF "$r" <<<"$en_wt"; then
      if [ -n "$DELETE" ]; then echo "  $r: still in a worktree (with changes or locked); remove it before deleting the branch"
      else echo "  $r: after --delete"; fi
    elif git rev-parse -q --verify "refs/heads/$r" >/dev/null; then
      echo "  git branch -D $r && git push origin --delete $r"
    else echo "  git push origin --delete $r"; fi
  done
}
if [ -z "$DELETE" ]; then
  comandos_ramas
  echo; echo "To remove the worktrees: $0 --delete"
  exit "$errores"
fi

for dir in "$PENDIENTES" "$PENDIENTES_VIEJO"; do
  if ls "$dir"/*.md >/dev/null 2>&1; then
    echo "Not deleting anything: there are unsaved retros in $dir. Retry each one with" >&2
    echo ".claude/skills/improve-skills/retro.sh <file> and run this again." >&2
    exit 1
  fi
done
for r in ${cerrados[@]+"${cerrados[@]}"}; do
  cabezas=${r##*|}; r=${r%%|*}
  # Again right before removing it: an agent may have come in (lock, commit) since it was listed.
  por=$(retenido "$r" "$cabezas")
  if [ -n "$por" ]; then
    echo "Not removed: $r ($por since it was listed)."
    [ "$por" = "could not read its lock" ] && errores=1
    continue
  fi
  if git worktree remove "$r" 2>/dev/null; then echo "Removed: $r"
  else echo "cleanup.sh: could not remove $r (locked with git worktree lock?)." >&2; errores=1; fi
done
comandos_ramas
exit "$errores"
