#!/bin/bash
# The fixed steps of build-issue's gate, merge and clean-up. The skill's prose says when each
# runs; this only does it. Each prints what it did.
#
#   gate.sh uptodate P [seam ...]   from the build's worktree: does PR P need a rebase? Yes
#                                   (exit 3, "rebase: <why>") when GitHub reports a conflict
#                                   (CONFLICTING, DIRTY, or BEHIND), or the default branch's
#                                   new commits touch a file the PR changes or a seam (a path,
#                                   directory or glob, such as the check runner)
#   gate.sh ready P N <head> <evidence>
#                                   PR P's head is <head>; mark it ready, wait until it reads
#                                   MERGEABLE and CLEAN, and comment on issue N
#                                   "build-issue: ready in PR #P at <head>; check green <evidence>"
#                                   (<evidence> docs-only: "check not run (docs-only)"). On any
#                                   failure after marking it ready, it goes back to draft.
#   gate.sh merge P <head>          squash-merge PR P pinned to <head>; confirm the merge
#                                   commit is on the default branch; print it last
#   gate.sh merged P                confirm only, for a PR merged elsewhere
#   gate.sh cleanup <worktree> <branch>
#                                   from outside the worktree: remove it, the local branch and
#                                   the remote branch, saying which were already gone
#
# Exit codes: 0 done; 1 a condition failed or a call failed, as one line starting "gate:", and
# nothing after it ran; 2 a usage error or a missing tool; 3 (uptodate only) rebase.
# <head> is a full 40-character sha. GATE_WAIT (seconds, default 120) bounds each wait on
# GitHub, polled every GATE_INTERVAL seconds (default 5); GATE_CALL_LIMIT (default 60) bounds
# each gh call and each git call that reaches origin. Needs git and gh (or gh-cli).
set -u
undo=
usage() { echo "gate: $*; see the top of $0" >&2; exit 2; }
seconds() { [[ $2 =~ ^[0-9]+$ ]] && [ "$2" -gt 0 ] || usage "$1 must be a whole number of seconds above 0, not '$2'"; }
WAIT=${GATE_WAIT:-120} INTERVAL=${GATE_INTERVAL:-5} LIMIT=${GATE_CALL_LIMIT:-60}
seconds GATE_WAIT "$WAIT"; seconds GATE_INTERVAL "$INTERVAL"; seconds GATE_CALL_LIMIT "$LIMIT"
GH=$(command -v gh || command -v gh-cli) || { echo "gate: neither gh nor gh-cli is installed" >&2; exit 2; }
tmpd=$(mktemp -d "${TMPDIR:-/tmp}/relay-gate.XXXXXX") || { echo "gate: cannot make a temporary directory" >&2; exit 2; }
trap 'rm -rf "$tmpd"' EXIT
errf=$tmpd/err outf=$tmpd/out

# bounded <command...>: run it with its stderr kept for why, and its output printed when it ends.
# It runs as its own process group (set -m), its output in a file, so neither a child it leaves
# behind nor one that holds the output open can keep the caller waiting. After LIMIT seconds the
# group gets TERM, and KILL two seconds later; then it returns 124.
bounded() {
  local rc
  rm -f "$tmpd/timeout"
  (
    set -m
    "$@" </dev/null >"$outf" 2>"$errf" & pid=$!
    ( sleep "$LIMIT"; touch "$tmpd/timeout"; kill -TERM -- -"$pid"; sleep 2; kill -KILL -- -"$pid" ) </dev/null >/dev/null 2>&1 &
    dog=$!
    wait "$pid"; rc=$?
    [ -f "$tmpd/timeout" ] && kill -KILL -- -"$pid"   # what outlived the TERM, children included
    kill -- -"$dog"
    exit "$rc"
  ) 2>/dev/null
  rc=$?
  [ -f "$tmpd/timeout" ] && { echo "timed out after ${LIMIT}s" > "$errf"; return 124; }
  cat "$outf"
  return "$rc"
}
# why: the last line the failed call printed
why() { local l; l=$(grep -v '^[[:space:]]*$' "$errf" | tail -1); echo "${l:-no message}"; }
# die <reason>: one line, after putting back to draft a PR this run marked ready
die() {
  local m=$*
  if [ -n "$undo" ]; then
    if bounded "$GH" pr ready "$undo" --undo >/dev/null; then m="$m; PR #$undo back to draft"
    else m="$m; PR #$undo is still marked ready: run gh pr ready $undo --undo"; fi
  fi
  echo "gate: $m" >&2; exit 1
}
full_sha() { [[ $1 =~ ^[0-9a-f]{40}$ ]] || usage "<head> must be a full 40-character sha, not '$1'"; }
fetch() { bounded git fetch -q origin || die "git fetch origin failed: $(why)"; }
default_branch() {
  db=$(bounded "$GH" repo view --json defaultBranchRef -q .defaultBranchRef.name) && [ -n "$db" ] ||
    die "could not read the default branch from GitHub: $(why)"
}
# pr_state P: sets head, draft, mergeable and status, waiting while GitHub reads UNKNOWN;
# a merged or closed PR fails at once
pr_state() {
  local s state waited=0
  while :; do
    s=$(bounded "$GH" pr view "$1" --json state,headRefOid,isDraft,mergeable,mergeStateStatus \
          -q '[.state, .headRefOid, (.isDraft|tostring), .mergeable, .mergeStateStatus] | join(" ")') ||
      die "could not read PR $1: $(why)"
    read -r state head draft mergeable status <<<"$s"
    case $state in
      MERGED) die "PR $1 is already merged; confirm it with: gate.sh merged $1";;
      CLOSED) die "PR $1 is closed";;
    esac
    [ "$mergeable" != UNKNOWN ] && [ "$status" != UNKNOWN ] && return
    [ "$waited" -ge "$WAIT" ] && die "PR $1 still reads $mergeable $status after ${WAIT}s; try again later"
    sleep "$INTERVAL"; waited=$((waited + INTERVAL))
  done
}
# confirm_merged P: the PR is MERGED and its merge commit is on origin/<default branch>
confirm_merged() {
  local s waited=0
  while :; do
    s=$(bounded "$GH" pr view "$1" --json state,mergeCommit -q '.state + " " + (.mergeCommit.oid // "")') ||
      die "could not read PR $1: $(why)"
    [ "${s%% *}" = MERGED ] && [ -n "${s#* }" ] && break
    [ "${s%% *}" = CLOSED ] && die "PR $1 is closed, not merged"
    [ "$waited" -ge "$WAIT" ] && die "PR $1 is ${s%% *}, not MERGED"
    sleep "$INTERVAL"; waited=$((waited + INTERVAL))
  done
  m=${s#* }
  default_branch
  fetch
  git merge-base --is-ancestor "$m" "origin/$db" 2>/dev/null ||
    die "PR $1's merge commit $m is not on origin/$db"
  echo "PR #$1 merged as $m, on origin/$db"
  echo "$m"
}
rebase() { echo "rebase: $*"; exit 3; }

cmd=${1:-}; shift 2>/dev/null
case $cmd in
uptodate)
  [ $# -ge 1 ] || usage "uptodate needs a PR number"
  P=$1; shift
  default_branch
  fetch
  pr_state "$P"
  [ "$(git rev-parse HEAD)" = "$head" ] || die "this worktree's HEAD is not the PR's head $head; push or reset it first"
  case "$mergeable $status" in
    CONFLICTING*|*DIRTY) rebase "GitHub reports a conflict ($mergeable $status)";;
    *BEHIND) rebase "GitHub reports the branch behind $db, which must be up to date to merge";;
  esac
  base=$(git merge-base HEAD "origin/$db") || die "no merge base with origin/$db"
  new=$(git diff --name-only "$base" "origin/$db")
  [ -z "$new" ] && { echo "up to date: origin/$db has not changed a file since $(git rev-parse --short "$base")"; exit 0; }
  both=$(comm -12 <(sort <<<"$new") <(git diff --name-only "$base" HEAD | sort))
  [ -n "$both" ] && rebase "origin/$db changed files this PR changes: $(paste -sd' ' - <<<"$both")"
  for seam in "$@"; do
    seam=${seam%/}
    while read -r f; do
      # shellcheck disable=SC2254 # a seam may be a glob
      case $f in $seam|$seam/*) rebase "origin/$db changed $f, under the seam $seam";; esac
    done <<<"$new"
  done
  echo "no rebase: origin/$db changed $(wc -l <<<"$new" | tr -d ' ') files since $(git rev-parse --short "$base"), none this PR changes${1:+ or under a seam}; GitHub reads $mergeable $status"
  ;;
ready)
  [ $# -eq 4 ] || usage "ready needs P N <head> <evidence>"
  P=$1 N=$2 H=$3 E=$4
  full_sha "$H"
  pr_state "$P"
  [ "$head" = "$H" ] || die "PR $P's head is $head, not $H: it moved; gate the new head"
  undo=$P   # from here on, any failure leaves the PR a draft, whoever marked it ready
  if [ "$draft" = true ]; then
    bounded "$GH" pr ready "$P" >/dev/null || die "gh pr ready $P failed: $(why)"
    echo "marked PR #$P ready for review"
  else echo "PR #$P already ready for review"; fi
  pr_state "$P"
  [ "$head" = "$H" ] || die "PR $P's head moved to $head while it was being readied"
  [ "$mergeable $status" = "MERGEABLE CLEAN" ] || die "PR $P reads $mergeable $status, not MERGEABLE CLEAN"
  echo "PR #$P reads MERGEABLE CLEAN at $H"
  if [ "$E" = docs-only ]; then E="check not run (docs-only)"; else E="check green $E"; fi
  c="build-issue: ready in PR #$P at $H; $E"
  bounded "$GH" issue comment "$N" --body "$c" >/dev/null || die "commenting on issue $N failed: $(why)"
  undo=
  echo "commented on issue $N: $c"
  ;;
merge)
  [ $# -eq 2 ] || usage "merge needs P <head>"
  P=$1 H=$2
  full_sha "$H"
  pr_state "$P"
  [ "$head" = "$H" ] || die "PR $P's head is $head, not the ready commit $H: it changed after it was checked; nothing merged"
  [ "$draft" = false ] || die "PR $P is a draft; nothing merged"
  [ "$mergeable $status" = "MERGEABLE CLEAN" ] || die "PR $P reads $mergeable $status, not MERGEABLE CLEAN; nothing merged"
  bounded "$GH" pr merge "$P" --squash --match-head-commit "$H" >/dev/null; rc=$?
  if [ "$rc" = 124 ]; then
    # no answer is not a refusal: GitHub may have merged it; look once
    s=$(bounded "$GH" pr view "$P" --json state -q .state)
    [ "$s" = MERGED ] || die "no answer from GitHub on merging PR $P within ${LIMIT}s; it may still merge: check with gate.sh merged $P"
  elif [ "$rc" != 0 ]; then die "GitHub refused to merge PR $P at $H: $(why)"; fi
  confirm_merged "$P"
  ;;
merged)
  [ $# -eq 1 ] || usage "merged needs a PR number"
  confirm_merged "$1"
  ;;
cleanup)
  [ $# -eq 2 ] || usage "cleanup needs <worktree> <branch>"
  W=$1 B=$2
  default_branch
  [ "$B" = "$db" ] && die "$B is the default branch; nothing removed"
  wabs=$(cd "$W" 2>/dev/null && pwd -P) || wabs=$W
  case "$(pwd -P)/" in "$wabs/"*) die "run cleanup from outside the worktree $W; nothing removed";; esac
  listed=
  while read -r p; do
    [ "$p" = "$W" ] || [ "$p" = "$wabs" ] || [ "$(cd "$p" 2>/dev/null && pwd -P)" = "$wabs" ] && listed=1
  done < <(git worktree list --porcelain | sed -n 's/^worktree //p')
  if [ -n "$listed" ] && [ -d "$W" ]; then
    git worktree remove "$W" 2>"$errf" || die "could not remove the worktree $W: $(why); nothing removed"
    echo "removed worktree $W"
  else git worktree prune; echo "worktree $W: already gone"; fi
  if git show-ref -q --verify "refs/heads/$B"; then
    tip=$(git rev-parse "$B")
    git branch -q -D "$B" 2>"$errf" || die "could not delete the local branch $B: $(why)"
    echo "deleted local branch $B (its tip was $tip)"
  else echo "local branch $B: already gone"; fi
  refs=$(bounded git ls-remote origin "refs/heads/$B") || die "could not reach origin to look for the branch $B: $(why)"
  # ls-remote matches a pattern's tail too (refs/heads/x finds refs/heads/a/refs/heads/x): keep exact
  if awk -v r="refs/heads/$B" '$2 == r { f = 1 } END { exit !f }' <<<"$refs"; then
    bounded git push -q origin --delete "$B" || die "could not delete the remote branch $B: $(why)"
    echo "deleted remote branch $B"
  else echo "remote branch $B: already gone"; fi
  ;;
*) usage "unknown step '${cmd}'";;
esac
