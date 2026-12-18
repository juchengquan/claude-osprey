#!/bin/bash
# The fixed steps of build-issue's gate, merge and clean-up. The skill's prose says when each
# runs; this only does it. Each prints what it did. A condition that fails prints one line
# starting "gate:" and exits 1 (2 for a usage error or a missing tool); nothing after it runs.
#
#   gate.sh uptodate P [seam ...]   from the build's worktree: does PR P need a rebase? Yes
#                                   (exit 1) when GitHub reports a conflict, or the default
#                                   branch's new commits touch a file the PR changes or a seam
#                                   (a path, directory or glob, such as the check runner)
#   gate.sh ready P N <head> <evidence>
#                                   PR P's head is <head>; mark it ready, wait until it reads
#                                   MERGEABLE and CLEAN, and comment on issue N
#                                   "build-issue: ready in PR #P at <head>; check green <evidence>"
#                                   (<evidence> docs-only: "check not run (docs-only)")
#   gate.sh merge P <head>          squash-merge PR P pinned to <head>; confirm the merge
#                                   commit is on the default branch; print it last
#   gate.sh merged P                confirm only, for a PR merged elsewhere
#   gate.sh cleanup <worktree> <branch>
#                                   from outside the worktree: remove it, the local branch and
#                                   the remote branch, saying which were already gone
#
# <head> is a full 40-character sha. GATE_WAIT (seconds, default 120) bounds each wait on
# GitHub, polled every GATE_INTERVAL seconds (default 5). Needs git and gh (or gh-cli).
set -u
die() { echo "gate: $*" >&2; exit 1; }
usage() { echo "gate: $*; see the top of $0" >&2; exit 2; }
GH=$(command -v gh || command -v gh-cli) || { echo "gate: neither gh nor gh-cli is installed" >&2; exit 2; }
WAIT=${GATE_WAIT:-120} INTERVAL=${GATE_INTERVAL:-5}

full_sha() { [[ $1 =~ ^[0-9a-f]{40}$ ]] || usage "<head> must be a full 40-character sha, not '$1'"; }
default_branch() {
  db=$("$GH" repo view --json defaultBranchRef -q .defaultBranchRef.name) && [ -n "$db" ] ||
    die "could not read the default branch from GitHub"
}
# pr_state P: sets head, draft, mergeable and status, waiting while GitHub reads UNKNOWN
pr_state() {
  local s waited=0
  while :; do
    s=$("$GH" pr view "$1" --json headRefOid,isDraft,mergeable,mergeStateStatus \
          -q '[.headRefOid, (.isDraft|tostring), .mergeable, .mergeStateStatus] | join(" ")') ||
      die "could not read PR $1"
    read -r head draft mergeable status <<<"$s"
    [ "$mergeable" != UNKNOWN ] && [ "$status" != UNKNOWN ] && return
    [ "$waited" -ge "$WAIT" ] && die "PR $1 still reads $mergeable $status after ${WAIT}s; try again later"
    sleep "$INTERVAL"; waited=$((waited + INTERVAL))
  done
}
# confirm_merged P: the PR is MERGED and its merge commit is on origin/<default branch>
confirm_merged() {
  local s waited=0
  while :; do
    s=$("$GH" pr view "$1" --json state,mergeCommit -q '.state + " " + (.mergeCommit.oid // "")') ||
      die "could not read PR $1"
    [ "${s%% *}" = MERGED ] && [ -n "${s#* }" ] && break
    [ "$waited" -ge "$WAIT" ] && die "PR $1 is ${s%% *}, not MERGED"
    sleep "$INTERVAL"; waited=$((waited + INTERVAL))
  done
  m=${s#* }
  default_branch
  git fetch -q origin || die "git fetch origin failed"
  git merge-base --is-ancestor "$m" "origin/$db" 2>/dev/null ||
    die "PR $1's merge commit $m is not on origin/$db"
  echo "PR #$1 merged as $m, on origin/$db"
  echo "$m"
}

cmd=${1:-}; shift 2>/dev/null
case $cmd in
uptodate)
  [ $# -ge 1 ] || usage "uptodate needs a PR number"
  P=$1; shift
  default_branch
  git fetch -q origin || die "git fetch origin failed"
  pr_state "$P"
  [ "$(git rev-parse HEAD)" = "$head" ] || die "this worktree's HEAD is not the PR's head $head; push or reset it first"
  case "$mergeable $status" in
    CONFLICTING*|*DIRTY) die "rebase: GitHub reports a conflict ($mergeable $status)";;
    *BEHIND) die "rebase: GitHub reports the branch behind $db, which must be up to date to merge";;
  esac
  base=$(git merge-base HEAD "origin/$db") || die "no merge base with origin/$db"
  new=$(git diff --name-only "$base" "origin/$db")
  [ -z "$new" ] && { echo "up to date: origin/$db has not changed a file since $(git rev-parse --short "$base")"; exit 0; }
  both=$(comm -12 <(sort <<<"$new") <(git diff --name-only "$base" HEAD | sort))
  [ -n "$both" ] && die "rebase: origin/$db changed files this PR changes: $(paste -sd' ' - <<<"$both")"
  for seam in "$@"; do
    while read -r f; do
      # shellcheck disable=SC2254 # a seam may be a glob
      case $f in $seam|$seam/*) die "rebase: origin/$db changed $f, under the seam $seam";; esac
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
  if [ "$draft" = true ]; then
    "$GH" pr ready "$P" >/dev/null || die "gh pr ready $P failed"
    echo "marked PR #$P ready for review"
  else echo "PR #$P already ready for review"; fi
  pr_state "$P"
  if [ "$head" != "$H" ] || [ "$mergeable $status" != "MERGEABLE CLEAN" ]; then
    "$GH" pr ready "$P" --undo >/dev/null && echo "PR #$P back to draft"
    [ "$head" = "$H" ] || die "PR $P's head moved to $head while it was being readied"
    die "PR $P reads $mergeable $status, not MERGEABLE CLEAN"
  fi
  echo "PR #$P reads MERGEABLE CLEAN at $H"
  if [ "$E" = docs-only ]; then E="check not run (docs-only)"; else E="check green $E"; fi
  c="build-issue: ready in PR #$P at $H; $E"
  "$GH" issue comment "$N" --body "$c" >/dev/null || die "PR $P is ready but commenting on issue $N failed; post: $c"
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
  "$GH" pr merge "$P" --squash --match-head-commit "$H" >/dev/null || die "GitHub refused to merge PR $P at $H"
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
    git worktree remove "$W" 2>/dev/null || die "the worktree $W has uncommitted or untracked files; nothing removed"
    echo "removed worktree $W"
  else git worktree prune; echo "worktree $W: already gone"; fi
  if git show-ref -q --verify "refs/heads/$B"; then
    tip=$(git rev-parse "$B")
    git branch -q -D "$B" || die "could not delete the local branch $B"
    echo "deleted local branch $B (its tip was $tip)"
  else echo "local branch $B: already gone"; fi
  git ls-remote -q --exit-code --heads origin "$B" >/dev/null; rc=$?
  case $rc in
    0) git push -q origin --delete "$B" || die "could not delete the remote branch $B"; echo "deleted remote branch $B";;
    2) echo "remote branch $B: already gone";;
    *) die "could not reach origin to look for the branch $B";;
  esac
  ;;
*) usage "unknown step '${cmd}'";;
esac
