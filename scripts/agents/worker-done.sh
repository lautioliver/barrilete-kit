#!/usr/bin/env bash
# Closes the task of an Orca worker with worker_done (kit/ADR-009 D10, #392).
#
# Usage: worker-done.sh --task <id> --dispatch <id> --from <handle> --body "<3 sentences>" [--report-path <file>] <result>
#   <result>: pr <n> | blockers | dropped "<reason>" | escalate "<reason>"
#
# A session is an Orca worker when its prompt carries a Task and a Dispatch ID; --task, --dispatch and
# --from are the --task-id, --dispatch-id and --from of the worker_done command in that prompt. --body is
# what Orca asks for: what you did, what you found, what is left. --report-path is the file with the
# report (a reviewer's review text), outside any worktree that gets removed.
#
# It runs, once, the worker_done command of the preamble (`orca orchestration send --type worker_done`,
# without --environment: the preamble's addressing) with the result in the subject ("pr 412",
# "blockers", "dropped: <reason>", "escalate: <reason>"; a reason is one line) and the outcome Orca asks for:
# succeeded when the work finished (pr, blockers: a review with blockers did finish), failed when it
# could not finish (dropped, escalate). It exits with orca's status: if it fails, follow the recovery
# orca prints. It does not touch the worktree lock: release it before (ADR-009 D10).
#
# Without --task or --dispatch the session is not an Orca worker: it exits with 64 and runs nothing (a
# bk agent still closes with bk done; ADR-005). Any other invalid input also exits with 64.
set -uo pipefail

usage() { echo "worker-done.sh: $1" >&2; sed -n '4,5p' "$0" | sed 's/^# //' >&2; exit 64; }

task="" dispatch="" from="" body="" body_set=no report=""
while [ $# -gt 0 ]; do
  case "$1" in
    --task) [ $# -ge 2 ] || usage "--task needs a value"; task=$2; shift 2 ;;
    --dispatch) [ $# -ge 2 ] || usage "--dispatch needs a value"; dispatch=$2; shift 2 ;;
    --from) [ $# -ge 2 ] || usage "--from needs a value"; from=$2; shift 2 ;;
    --body) [ $# -ge 2 ] || usage "--body needs a value"; body=$2; body_set=yes; shift 2 ;;
    --report-path) [ $# -ge 2 ] && [ -n "$2" ] || usage "--report-path needs a file"; report=$2; shift 2 ;;
    -h|--help) sed -n '2,20p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    --*) usage "unknown option $1" ;;
    *) break ;;
  esac
done

if [ -z "$task" ] || [ -z "$dispatch" ]; then
  usage "no Orca Task and Dispatch IDs: this session is not an Orca worker (a bk agent closes with bk done)"
fi
[ -n "$from" ] || usage "--from is missing (the --from of the worker_done command in your prompt)"
[ "$body_set" = yes ] && [ -n "$body" ] || usage "--body is missing (what you did, what you found, what is left)"

[ $# -ge 1 ] || usage "the result is missing"
case "$1" in
  pr)
    [ $# -eq 2 ] || usage "pr takes one PR number"
    case "$2" in ''|*[!0-9]*) usage "pr takes a PR number, not '$2'" ;; esac
    subject="pr $2"; outcome=succeeded ;;
  blockers)
    [ $# -eq 1 ] || usage "blockers takes no arguments"
    subject="blockers"; outcome=succeeded ;;
  dropped|escalate)
    [ $# -eq 2 ] && [ -n "$2" ] || usage "$1 takes one non-empty reason"
    case "$2" in *$'\n'*|*$'\r'*) usage "$1 takes a one-line reason (it goes in the subject)" ;; esac
    subject="$1: $2"; outcome=failed ;;
  *) usage "unknown result '$1'" ;;
esac

args=(orchestration send --from "$from" --type worker_done --subject "$subject" --body "$body"
  --task-id "$task" --dispatch-id "$dispatch" --outcome "$outcome")
[ -z "$report" ] || args+=(--report-path "$report")
orca "${args[@]}"
