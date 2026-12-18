#!/bin/bash
# Tests skills/build-issue/gate.sh without GitHub: a stand-in `gh` on PATH answers
# from files in a temporary directory, and a scratch repository pushes to a local
# bare origin, where the stand-in's squash merges land too. Cleans up after itself.
#
# usage: plugins/relay/tests/gate.test.sh
set -u
# git's own variables from a caller (a hook sets GIT_DIR) would aim every git call below at the
# caller's repository and its real remote
unset $(git rev-parse --local-env-vars 2>/dev/null) GIT_CONFIG_PARAMETERS
here="$(cd "$(dirname "$0")" && pwd)"
GATE="$here/../skills/build-issue/gate.sh"
T="$(mktemp -d "${TMPDIR:-/tmp}/relay-gate-test.XXXXXX")"
# kill what the stand-in left running (see child), then remove everything
trap 'kill $(cat "$T/stub/pids" 2>/dev/null) 2>/dev/null; rm -rf "$T"' EXIT
export STUB="$T/stub" GATE_WAIT=2 GATE_INTERVAL=1
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.com GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.com
mkdir -p "$T/bin" "$STUB/pr/7" "$STUB/comments"

# The stand-in GitHub CLI. PR 7 is the branch feat/x of $STUB/origin.git; its head is that
# branch's tip there. Files under $STUB/pr/7: draft (present: a draft), closed (present:
# closed), status (one mergeStateStatus per line, each read takes the first until one is left),
# merged (its merge commit). Files under $STUB: off-main (the next merge lands on a side branch),
# move-on-ready and move-on-merge (the head moves when the PR is marked ready, or just before a
# merge), hang (every call hangs, or only "<command> <subcommand>" when it says one),
# hang-after-merge (a merge lands, then the call hangs), child (each call leaves a long-lived
# child holding its output), child-ignores-term (that child alone ignores TERM), ignore-term
# (calls and their children ignore TERM), fail
# ("<command> <subcommand> <n>": that call fails after n that succeed). pids lists every
# process a call left or became, so the test can see it ended.
cat > "$T/bin/gh" <<'GH'
#!/bin/bash
echo "gh $*" >> "$STUB/calls.log"
[ -f "$STUB/ignore-term" ] && trap '' TERM
if [ -f "$STUB/child-ignores-term" ]; then ( trap '' TERM; exec sleep 20 ) & echo $! >> "$STUB/pids"
elif [ -f "$STUB/child" ]; then sleep 20 & echo $! >> "$STUB/pids"; fi
hang() { echo $$ >> "$STUB/pids"; exec sleep 30; }
[ -f "$STUB/hang" ] && { [ ! -s "$STUB/hang" ] || [ "$1 $2" = "$(cat "$STUB/hang")" ]; } && hang
if [ -f "$STUB/fail" ]; then
  read -r f1 f2 fn < "$STUB/fail"
  if [ "$1 $2" = "$f1 $f2" ]; then
    c=$(( $(cat "$STUB/failcount" 2>/dev/null || echo 0) + 1 )); echo $c > "$STUB/failcount"
    [ $c -gt "$fn" ] && { echo "HTTP 502: Bad Gateway (https://api.github.com/graphql)" >&2; exit 1; }
  fi
fi
q=; prev=; for a in "$@"; do [ "$prev" = -q ] && q=$a; prev=$a; done
out() { if [ -n "$q" ]; then jq -r "$q"; else cat; fi; }
pr="$STUB/pr/$3"
o="$STUB/origin.git"
move() { t=$(git --git-dir="$o" rev-parse feat/x^{tree}) &&
  git --git-dir="$o" update-ref refs/heads/feat/x "$(git --git-dir="$o" commit-tree "$t" -p feat/x -m moved)"; }
case "$1 $2" in
  "repo view") echo '{"defaultBranchRef":{"name":"main"}}' | out;;
  "pr view")
    head=$(git --git-dir="$o" rev-parse refs/heads/feat/x)
    st=$(head -1 "$pr/status" 2>/dev/null || echo CLEAN)
    [ "$(wc -l < "$pr/status" 2>/dev/null || echo 0)" -gt 1 ] && sed -i.bak 1d "$pr/status"
    case $st in UNKNOWN) m=UNKNOWN;; DIRTY) m=CONFLICTING;; *) m=MERGEABLE;; esac
    draft=false; [ -f "$pr/draft" ] && draft=true
    state=OPEN mc=null; [ -f "$pr/closed" ] && state=CLOSED
    [ -f "$pr/merged" ] && state=MERGED mc="{\"oid\":\"$(cat "$pr/merged")\"}"
    echo "{\"headRefOid\":\"$head\",\"headRefName\":\"feat/x\",\"isDraft\":$draft,\"mergeable\":\"$m\",\"mergeStateStatus\":\"$st\",\"state\":\"$state\",\"mergeCommit\":$mc}" | out;;
  "pr ready")
    case "$*" in *--undo*) touch "$pr/draft";; *) rm -f "$pr/draft"; if [ -f "$STUB/move-on-ready" ]; then move; fi;; esac;;
  "pr merge")
    want=; prev=; for a in "$@"; do [ "$prev" = --match-head-commit ] && want=$a; prev=$a; done
    case "$*" in *--squash*) ;; *) echo "stub: only squash merges" >&2; exit 1;; esac
    [ -f "$STUB/move-on-merge" ] && move
    [ "$want" = "$(git --git-dir="$o" rev-parse refs/heads/feat/x)" ] ||
      { echo "GraphQL: Head branch was modified. Review and try the merge again. (mergePullRequest)" >&2; exit 1; }
    to=main; [ -f "$STUB/off-main" ] && to=side && rm "$STUB/off-main"
    tmp="$STUB/merge.$$" && git clone -q "$o" "$tmp" && cd "$tmp" &&
      git merge -q --squash origin/feat/x && git commit -qm "PR #7" && git push -q origin "HEAD:refs/heads/$to" || exit 1
    git rev-parse HEAD > "$pr/merged"; cd / && rm -rf "$tmp"
    if [ -f "$STUB/hang-after-merge" ]; then hang; fi;;
  "issue comment") shift 2; n=$1; shift; [ "$1" = --body ] && printf '%s\n' "$2" >> "$STUB/comments/$n";;
  *) echo "gh stand-in: unsupported: $*" >&2; exit 1;;
esac
GH
chmod +x "$T/bin/gh"
export PATH="$T/bin:$PATH"
[ "$(command -v gh)" = "$T/bin/gh" ] || { echo "✗ the stand-in gh is not first on PATH; stopping before anything reaches GitHub"; exit 1; }

# A repository with a local origin; the build's worktree is wt on feat/x, pushed.
git init -q --bare -b main "$STUB/origin.git"
git clone -q "$STUB/origin.git" "$T/repo" 2>/dev/null && cd "$T/repo" || exit 1
mkdir shared && printf '1\n2\n3\n4\n5\n6\n7\n8\n' > a.txt && echo h > shared/helper.sh && echo b > b.txt
git add -A && git commit -qm init && git push -q origin HEAD:main
git worktree add -q -b feat/x "$T/wt" origin/main
(cd "$T/wt" && sed -i.bak 1s/1/one/ a.txt && rm a.txt.bak && git commit -qam "change a" && git push -q origin feat/x)
touch "$STUB/pr/7/draft"
main_commit() { (cd "$T/repo" && git pull -q origin main && echo "$2" >> "$1" && git commit -qam "main: $1" && git push -q origin HEAD:main); }
head7() { git --git-dir="$STUB/origin.git" rev-parse refs/heads/feat/x; }
set_head7() { git --git-dir="$STUB/origin.git" update-ref refs/heads/feat/x "$1"; }

failed=0
# run <dir> <gate args...>: sets out and rc; calls.log holds only this run's gh calls
run() { local d=$1; shift; : > "$STUB/calls.log"; out=$(cd "$d" && "$GATE" "$@" 2>&1); rc=$?; }
# expect <description> <exit code> <pattern the output contains> ['condition' ...], each condition
# a command line of its own that must succeed
expect() {
  local desc=$1 code=$2 pat=$3 c ok=1; shift 3
  [ "$rc" = "$code" ] && grep -qE -- "$pat" <<<"$out" || ok=
  for c in "$@"; do eval "$c" || { ok=; out+=$'\n'"(failed: $c)"; }; done
  if [ -n "$ok" ]; then echo "✓ $desc"; else echo "✗ $desc (exit $rc)"; sed 's/^/    /' <<<"$out"; failed=1; fi
}
status() { printf '%s\n' "$@" > "$STUB/pr/7/status"; }
failgh() { echo "$1 $2" > "$STUB/fail"; rm -f "$STUB/failcount"; }
nofail() { rm -f "$STUB/fail" "$STUB/failcount"; }
no_comment() { [ ! -s "$STUB/comments/$1" ]; }
is_draft() { [ -f "$STUB/pr/7/draft" ]; }
ready_called() { grep -q "^gh pr ready 7$" "$STUB/calls.log"; }
one_line() { [ "$(wc -l <<<"$out")" -eq 1 ]; }

echo "settings"
out=$(cd "$T/wt" && GATE_INTERVAL=0 "$GATE" uptodate 7 2>&1); rc=$?
expect "GATE_INTERVAL=0: refused, no endless loop" 2 "^gate: GATE_INTERVAL"
out=$(cd "$T/wt" && GATE_WAIT=soon "$GATE" uptodate 7 2>&1); rc=$?
expect "GATE_WAIT not a number: refused" 2 "^gate: GATE_WAIT"
# all_ended: every process the stand-in left or became has ended
all_ended() { local p; for p in $(cat "$STUB/pids" 2>/dev/null); do kill -0 "$p" 2>/dev/null && return 1; done; return 0; }
# timed <seconds> <dir> <gate args...>: run, and fail the run if it took longer
timed() { local lim=$1 t0=$SECONDS; shift; run "$@"; took=$((SECONDS - t0)); [ "$took" -le "$lim" ] || out+=$'\n'"(took ${took}s)"; }
in_time() { [ "$took" -le "$1" ]; }
touch "$STUB/hang"
GATE_CALL_LIMIT=1 timed 6 "$T/wt" uptodate 7
expect "a gh call that hangs: cut off and refused" 1 "^gate: .*timed out after 1s" "in_time 6" all_ended
touch "$STUB/child"; : > "$STUB/pids"
GATE_CALL_LIMIT=1 timed 6 "$T/wt" uptodate 7
expect "a hung call's child is ended with it" 1 "^gate: .*timed out after 1s" "in_time 6" all_ended
touch "$STUB/child-ignores-term"; : > "$STUB/pids"
GATE_CALL_LIMIT=1 timed 6 "$T/wt" uptodate 7
expect "the call ends on TERM, its child ignores it: the child is killed too" 1 "^gate: .*timed out after 1s" "in_time 6" all_ended
rm "$STUB/child-ignores-term"
touch "$STUB/ignore-term"; : > "$STUB/pids"
GATE_CALL_LIMIT=1 timed 8 "$T/wt" uptodate 7
expect "a call and child that ignore TERM: killed after the grace" 1 "^gate: .*timed out after 1s" "in_time 8" all_ended
rm "$STUB/hang" "$STUB/ignore-term"; : > "$STUB/pids"
timed 10 "$T/wt" uptodate 7
expect "a child left holding the output does not keep the caller waiting" 0 "up to date" "in_time 10"
kill $(cat "$STUB/pids") 2>/dev/null; rm "$STUB/child"; : > "$STUB/pids"

echo "uptodate"
run "$T/wt" uptodate 7;               expect "main not moved: up to date" 0 "up to date"
main_commit shared/helper.sh x
run "$T/wt" uptodate 7;               expect "main moved elsewhere: no rebase" 0 "no rebase"
run "$T/wt" uptodate 7 shared;        expect "main touched a named seam: rebase" 3 "^rebase: .*shared/helper.sh"
run "$T/wt" uptodate 7 shared/;       expect "a seam with a trailing slash: rebase" 3 "^rebase: .*shared/helper.sh"
for s in BLOCKED UNSTABLE DRAFT; do
  status $s
  run "$T/wt" uptodate 7;             expect "$s is no conflict: no rebase" 0 "no rebase"
done
status DIRTY
run "$T/wt" uptodate 7;               expect "GitHub reports a conflict: rebase" 3 "^rebase: GitHub reports a conflict"
status BEHIND
run "$T/wt" uptodate 7;               expect "GitHub reports the branch BEHIND: rebase" 3 "^rebase: .*behind"
status UNKNOWN
run "$T/wt" uptodate 7;               expect "GitHub never answers: refused, not a rebase" 1 "^gate: .*UNKNOWN"
status CLEAN
failgh "pr view" 0
run "$T/wt" uptodate 7;               expect "gh fails: refused with its reason on one line, not a rebase" 1 "^gate: could not read PR 7: HTTP 502" one_line
nofail
(cd "$T/wt" && echo local >> b.txt && git commit -qam local)
run "$T/wt" uptodate 7;               expect "local HEAD not the PR head: refused, not a rebase" 1 "^gate: .*not the PR's head"
(cd "$T/wt" && git reset -q --hard origin/feat/x)
main_commit a.txt y
run "$T/wt" uptodate 7;               expect "main touched a file the PR changes: rebase" 3 "^rebase: .*a.txt"
(cd "$T/wt" && git rebase -q origin/main && git push -qf origin feat/x)

echo "ready"
H=$(head7); M=$(git --git-dir="$STUB/origin.git" rev-parse main)
run "$T/wt" ready 7 3 "$M" "log x";   expect "head mismatch: refused" 1 "^gate: .*moved" "no_comment 3" is_draft "! ready_called"
run "$T/wt" ready 7 3 "${H:0:12}" x;  expect "short sha: refused" 2 "^gate: .*full 40" "no_comment 3"
status UNKNOWN BLOCKED
run "$T/wt" ready 7 3 "$H" "log x";   expect "not CLEAN after ready: refused, back to draft" 1 "^gate: .*MERGEABLE BLOCKED.*back to draft" "no_comment 3" is_draft
status CLEAN UNKNOWN
run "$T/wt" ready 7 3 "$H" "log x";   expect "UNKNOWN after ready, timed out: refused, back to draft" 1 "^gate: .*UNKNOWN.*back to draft" "no_comment 3" is_draft
status CLEAN
failgh "pr view" 1
run "$T/wt" ready 7 3 "$H" "log x";   expect "gh fails after ready: refused, back to draft" 1 "^gate: .*HTTP 502.*back to draft" "no_comment 3" is_draft
failgh "issue comment" 0
run "$T/wt" ready 7 3 "$H" "log x";   expect "the comment fails: refused, back to draft" 1 "^gate: commenting on issue 3 failed.*back to draft" "no_comment 3" is_draft
nofail
touch "$STUB/move-on-ready"
run "$T/wt" ready 7 3 "$H" "log x";   expect "head moves while readied: refused, back to draft" 1 "^gate: .*moved to .*while it was being readied" "no_comment 3" is_draft
rm "$STUB/move-on-ready"; set_head7 "$H"
touch "$STUB/pr/7/closed"
run "$T/wt" ready 7 3 "$H" "log x";   expect "a closed PR: refused at once" 1 "^gate: PR 7 is closed" "no_comment 3" "! ready_called"
rm "$STUB/pr/7/closed"
status UNKNOWN UNKNOWN CLEAN
run "$T/wt" ready 7 3 "$H" "log /w/check.log"
ready_comment() { [ "$(cat "$STUB/comments/3")" = "build-issue: ready in PR #7 at $H; check green log /w/check.log" ]; }
expect "ready: marked, waited out UNKNOWN, commented" 0 "commented on issue 3" ready_comment "! is_draft"
run "$T/wt" ready 7 4 "$H" docs-only
docs_comment() { [ "$(cat "$STUB/comments/4")" = "build-issue: ready in PR #7 at $H; check not run (docs-only)" ]; }
expect "ready, docs-only: says the check did not run" 0 "already ready" docs_comment
status BLOCKED
run "$T/wt" ready 7 6 "$H" "log x";   expect "already ready, then not CLEAN: back to draft too" 1 "^gate: .*MERGEABLE BLOCKED.*back to draft" "no_comment 6" is_draft
rm "$STUB/pr/7/draft"; status CLEAN

echo "merge"
main_before=$(git --git-dir="$STUB/origin.git" rev-parse main)
main_unmoved() { [ "$(git --git-dir="$STUB/origin.git" rev-parse main)" = "$main_before" ]; }
merge_called() { grep -q "^gh pr merge" "$STUB/calls.log"; }
run "$T/wt" merge 7 "$M";             expect "head is not the ready commit: refused, nothing merged" 1 "^gate: .*not the ready commit" main_unmoved
touch "$STUB/pr/7/draft"
run "$T/wt" merge 7 "$H";             expect "a draft: refused" 1 "^gate: .*draft" main_unmoved
rm "$STUB/pr/7/draft"
status BLOCKED
run "$T/wt" merge 7 "$H";             expect "not MERGEABLE CLEAN: refused, nothing merged" 1 "^gate: .*MERGEABLE BLOCKED" main_unmoved "! merge_called"
status CLEAN
touch "$STUB/pr/7/closed"
run "$T/wt" merge 7 "$H";             expect "a closed PR: refused at once" 1 "^gate: PR 7 is closed" main_unmoved "! merge_called"
rm "$STUB/pr/7/closed"
touch "$STUB/move-on-merge"
run "$T/wt" merge 7 "$H";             expect "GitHub refuses the pinned merge: refused, its reason on one line" 1 "^gate: GitHub refused to merge PR 7 .*Head branch was modified" main_unmoved one_line
rm "$STUB/move-on-merge"; set_head7 "$H"
run "$T/wt" merged 7;                 expect "merged, on an open PR: refused" 1 "^gate: .*OPEN"
touch "$STUB/off-main"
run "$T/wt" merge 7 "$H";             expect "merge commit not on main: refused" 1 "^gate: .*not on origin/main" main_unmoved
rm "$STUB/pr/7/merged"
echo "pr merge" > "$STUB/hang"
GATE_CALL_LIMIT=1 run "$T/wt" merge 7 "$H"
expect "the merge call hangs, nothing merged: no answer, not refused" 1 "^gate: no answer from GitHub .*gate.sh merged 7" main_unmoved "! grep -q refused <<<\"\$out\""
rm "$STUB/hang"; touch "$STUB/hang-after-merge"
GATE_CALL_LIMIT=1 run "$T/wt" merge 7 "$H"
expect "the merge lands, then the call hangs: confirmed merged" 0 "merged as" "! main_unmoved"
rm "$STUB/hang-after-merge" "$STUB/pr/7/merged"; git --git-dir="$STUB/origin.git" update-ref refs/heads/main "$main_before"
run "$T/wt" merge 7 "$H"
on_main() { [ "$(tail -1 <<<"$out")" = "$(git --git-dir="$STUB/origin.git" rev-parse main)" ]; }
expect "merge: pinned squash merge, on main, sha printed last" 0 "merged as" on_main
grep -q -- "--match-head-commit $H" "$STUB/calls.log" && echo "✓ merge pinned to the ready commit" || { echo "✗ merge not pinned"; failed=1; }
run "$T/wt" merged 7;                 expect "merged: confirms the owner's or an earlier merge" 0 "merged as" on_main
run "$T/wt" merge 7 "$H";             expect "merge, on a merged PR: refused at once, pointing to merged" 1 "^gate: PR 7 is already merged.*gate.sh merged 7" "! merge_called"
run "$T/wt" ready 7 5 "$H" x;         expect "ready, on a merged PR: refused at once" 1 "^gate: PR 7 is already merged" "no_comment 5"

echo "cleanup"
touch "$T/wt/leftover"
run "$T/repo" cleanup "$T/wt" feat/x
expect "untracked files in the worktree: refused with git's reason" 1 "^gate: could not remove the worktree $T/wt: .+; nothing removed" \
  'test -d "$T/wt"' '! grep -q "no message" <<<"$out"'
rm "$T/wt/leftover"
run "$T/repo" cleanup "$T/wt" main;   expect "the default branch: refused" 1 "^gate: .*default branch" 'test -d "$T/wt"'
run "$T/wt" cleanup "$T/wt" feat/x;   expect "from inside the worktree: refused" 1 "^gate: .*outside" 'test -d "$T/wt"'
remote_x() { git --git-dir="$STUB/origin.git" show-ref -q refs/heads/feat/x; }
run "$T/repo" cleanup "$T/nowhere" x; expect "a branch named like another's tail: that one untouched" 0 "remote branch x: already gone" remote_x
git -C "$T/repo" push -q origin "$M:refs/heads/z/refs/heads/x"
tail_x() { git --git-dir="$STUB/origin.git" show-ref -q refs/heads/z/refs/heads/x; }
run "$T/repo" cleanup "$T/nowhere" x; expect "a branch ending in refs/heads/<branch>: untouched" 0 "remote branch x: already gone" tail_x
tip=$(git -C "$T/repo" rev-parse feat/x)
gone() { [ ! -d "$T/wt" ] && ! git -C "$T/repo" show-ref -q refs/heads/feat/x && ! remote_x; }
run "$T/repo" cleanup "$T/wt" feat/x; expect "cleanup: worktree, local and remote branch removed, old tip printed" 0 "deleted remote branch feat/x" gone 'grep -q "its tip was $tip" <<<"$out"'
run "$T/repo" cleanup "$T/wt" feat/x
expect "cleanup again: each already gone" 0 "worktree .* already gone" \
  'grep -q "local branch feat/x: already gone" <<<"$out"' 'grep -q "remote branch feat/x: already gone" <<<"$out"'

echo "gh-cli"
mkdir "$T/bin2" && mv "$T/bin/gh" "$T/bin2/gh-cli"
for t in git jq; do ln -s "$(command -v $t)" "$T/bin2/$t"; done
PATH="$T/bin2:/usr/bin:/bin" command -v gh >/dev/null && { echo "✗ a gh is still on the gh-cli test's PATH"; exit 1; }
out=$(cd "$T/repo" && PATH="$T/bin2:/usr/bin:/bin" "$GATE" merged 7 2>&1); rc=$?
expect "works with gh-cli where gh is missing" 0 "merged as"

[ $failed = 0 ] && echo "all passed" || echo "FAILED"
exit $failed
