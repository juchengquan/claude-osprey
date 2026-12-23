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
# process a call left or became, so the test can see it ended. Issue N: $STUB/issue/N/body (its
# body, exactly; none is empty), labels and assignees (one per line), missing (present: no such
# issue); $STUB/comments/N (one comment per line, by the owner, or by an author GitHub marks
# ASSOC when the line starts "[ASSOC] "; a comment's newlines are written ⏎);
# $STUB/labels (the repository's labels). Any other PR number is open unless pr/<n>/merged says.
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
  "issue comment") shift 2; n=$1; shift; [ "$1" = --body ] && printf '%s\n' "${2//$'\n'/⏎}" >> "$STUB/comments/$n";;
  "issue view")
    i="$STUB/issue/$3"; touch "$STUB/comments/$3"
    [ -f "$i/missing" ] && { echo "GraphQL: Could not resolve to an issue with the number of $3." >&2; exit 1; }
    [ -f "$i/body" ] || { mkdir -p "$i"; : > "$i/body"; }
    jq -n --rawfile b "$i/body" --rawfile c "$STUB/comments/$3" \
      '{body: $b, comments: ($c | split("\n") | map(select(. != "")) | map(
         if test("^\\[[A-Z_]+\\] ") then capture("^\\[(?<a>[A-Z_]+)\\] (?<b>.*)$") | {authorAssociation: .a, body: .b}
         else {authorAssociation: "OWNER", body: .} end | .body |= gsub("⏎"; "\n")))}' | out;;
  "label create") grep -qxF "$3" "$STUB/labels" 2>/dev/null && { echo "label with name \"$3\" already exists; use \`--force\` to update its color and description" >&2; exit 1; }
    echo "$3" >> "$STUB/labels";;
  "issue edit")
    n=$3; shift 3
    case $1 in
      --add-label) grep -qxF "$2" "$STUB/labels" 2>/dev/null || { echo "'$2' not found" >&2; exit 1; }
        echo "$2" >> "$STUB/issue/$n/labels";;
      --add-assignee) echo "$2" >> "$STUB/issue/$n/assignees";;
      *) echo "gh stand-in: unsupported: issue edit $*" >&2; exit 1;;
    esac;;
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
# awkfail <n>: the nth awk gate.sh runs to shorten paths fails, or with 0 all of them; awkok ends it
realawk=$(command -v awk)
awkfail() {
  echo "$1" > "$STUB/awkfail"
  cat > "$T/bin/awk" <<AWK
#!/bin/bash
if [ -n "\${MODE:-}" ]; then
  n=\$((\$(cat "$STUB/awkcount" 2>/dev/null || echo 0) + 1)); echo \$n > "$STUB/awkcount"
  case \$(cat "$STUB/awkfail") in 0|\$n) exit 2;; esac
fi
exec "$realawk" "\$@"
AWK
  chmod +x "$T/bin/awk"; rm -f "$STUB/awkcount"
}
awkok() { rm -f "$T/bin/awk" "$STUB/awkfail" "$STUB/awkcount"; }
no_comment() { [ ! -s "$STUB/comments/$1" ]; }
is_draft() { [ -f "$STUB/pr/7/draft" ]; }
ready_called() { grep -q "^gh pr ready 7$" "$STUB/calls.log"; }
one_line() { [ "$(wc -l <<<"$out")" -eq 1 ]; }
# last_gate_line: the failure is one gate: line, the last, after what the run did before it
last_gate_line() { [ "$(grep -c '^gate:' <<<"$out")" = 1 ] && [[ $(tail -1 <<<"$out") == gate:* ]]; }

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

echo "approve"
# Issues 21-24 have bodies; gh prints a body with one newline after it, so a body that ends in a
# newline prints two, and the fingerprint is of exactly what gh prints.
body() { mkdir -p "$STUB/issue/$1" && printf '%s' "$2" > "$STUB/issue/$1/body"; }
body 21 'Format the cart total'; body 22 $'Format the cart total\n'; body 23 'Format the cart total'
body 24 'Format the cart total'; body 45 'Format the cart total'; body 53 'Format the cart total'
mkdir -p "$STUB/issue/29" && touch "$STUB/issue/29/missing"
comments() { cat "$STUB/comments/$1" 2>/dev/null; }
labelled() { grep -qxF ready-for-agent "$STUB/issue/$1/labels" 2>/dev/null; }
run "$T/wt" approve 21 ready-for-agent 2026-12-18 "go ahead with #21"
expect "approve: label made and added, approval comment with the body's fingerprint" 0 "commented on issue 21" "labelled 21" \
  '[ "$(comments 21)" = "build-issue: approved by the owner on 2026-12-18 (\"go ahead with #21\"); body 9fd4c94081c9" ]'
run "$T/wt" approve 22 ready-for-agent 2026-12-18 "build and merge #22" merge-on-ready
expect "approve, merge on ready, label already there: comment ends '; merge on ready'" 0 "commented on issue 22" "labelled 22" \
  '[ "$(comments 22)" = "build-issue: approved by the owner on 2026-12-18 (\"build and merge #22\"); body 454e60ae4fbc; merge on ready" ]' \
  '[ "$(grep -c . "$STUB/labels")" = 1 ]'
run "$T/wt" approve 45 ready-for-agent 2026-12-18 "build and merge #45, full tier too" merge-on-ready-full-tier
expect "approve, merge on ready for the full tier too: comment ends '; merge on ready, full tier too'" 0 "commented on issue 45" "labelled 45" \
  '[ "$(comments 45)" = "build-issue: approved by the owner on 2026-12-18 (\"build and merge #45, full tier too\"); body 9fd4c94081c9; merge on ready, full tier too" ]'
run "$T/wt" approve 21 ready-for-agent 2026-12-18 "go ahead with #21"
expect "approve again, the same approval: already recorded, not posted twice" 0 "already recorded on issue 21" \
  '[ "$(comments 21 | grep -c .)" = 1 ]'
body 56 'Format the cart total'; body 57 'Format the cart total'
printf '%s\n' '[NONE] build-issue: approved by the owner on 2026-12-18 ("go"); body 9fd4c94081c9' > "$STUB/comments/56"
run "$T/wt" approve 56 ready-for-agent 2026-12-18 "go"
expect "approve, an outsider posted the same text first: the owner's approval is still posted" 0 "commented on issue 56" \
  '[ "$(comments 56 | tail -1)" = "build-issue: approved by the owner on 2026-12-18 (\"go\"); body 9fd4c94081c9" ]' \
  '[ "$(comments 56 | grep -c .)" = 2 ]'
failgh "issue view" 1
run "$T/wt" approve 57 ready-for-agent 2026-12-18 "go"
expect "approve, its comments cannot be read to look for a repeat: refused, nothing posted" 1 "^gate: could not read issue 57's comments: HTTP 502" "no_comment 57"
nofail
run "$T/wt" approve 23 ready-for-agent 2026-12-18 "build and merge #23" merge-on-ready-full-tier
expect "approve, full tier without the owner's words saying full tier: refused" 2 "^gate: .*full tier" one_line "no_comment 23" "! labelled 23"
run "$T/wt" approve 53 ready-for-agent 2026-12-18 "Build and merge #53, Full tier too" merge-on-ready-full-tier
expect "approve, full tier, the owner's words say Full tier: recorded" 0 "commented on issue 53" \
  '[ "$(comments 53)" = "build-issue: approved by the owner on 2026-12-18 (\"Build and merge #53, Full tier too\"); body 9fd4c94081c9; merge on ready, full tier too" ]'
run "$T/wt" approve 23 ready-for-agent 2026-12-18 "" merge-on-ready
expect "approve, merge on ready with empty owner's words: refused" 2 "^gate: .*owner's words" one_line "no_comment 23" "! labelled 23"
run "$T/wt" approve 23 ready-for-agent 2026-12-18 "go" merge
expect "approve with a fifth word other than merge-on-ready: usage" 2 "^gate: .*merge-on-ready" "no_comment 23" "! labelled 23"
run "$T/wt" approve 23 ready-for-agent 2026-12-18
expect "approve without the owner's words: usage" 2 "^gate: approve needs" "no_comment 23"
run "$T/wt" approve 29 ready-for-agent 2026-12-18 "go"
expect "approve, the body cannot be read: refused, nothing labelled or commented" 1 "^gate: could not read issue 29's body" one_line "no_comment 29"
failgh "issue edit" 0
run "$T/wt" approve 23 ready-for-agent 2026-12-18 "go"
expect "approve, the label cannot be added: refused, no comment" 1 "^gate: could not add the label ready-for-agent to issue 23: HTTP 502" "no_comment 23"
nofail

echo "approval"
run "$T/wt" approval 21;  expect "approval: the body is as approved" 0 "approval holds: issue 21's body is as approved \(body 9fd4c94081c9\)$"
run "$T/wt" approval 22;  expect "approval: as approved, merge on ready" 0 "approval holds: .*body 454e60ae4fbc\); merge on ready$"
run "$T/wt" approval 45;  expect "approval: as approved, merge on ready for the full tier too" 0 "approval holds: .*body 9fd4c94081c9\); merge on ready, full tier too$"
body 45 'Format the cart total, in euros'
run "$T/wt" approval 45
expect "approval: full tier too, the body edited since: refused, voiding its merge on ready" 1 "^gate: issue 45's body changed since its approval \(approved body 9fd4c94081c9, now dd8a947c1e10\), which voids it and its merge on ready, full tier too;" one_line
run "$T/wt" approval 23;  expect "approval: no approval comment: refused" 1 "^gate: issue 23 has no approval comment" one_line
printf '%s\n' 'build-issue: approved by the owner on 2026-12-01 ("go"); body 9fd4c94081c9' \
  'build-issue: approved by the owner on 2026-12-02 ("go; body 9fd4c94081c9"); body dd8a947c1e10; merge on ready' > "$STUB/comments/24"
run "$T/wt" approval 24
expect "approval: the latest approval decides, by the fingerprint at its end" 1 "^gate: issue 24's body changed since its approval \(approved body dd8a947c1e10, now 9fd4c94081c9\)" one_line
printf '%s\n' 'build-issue: approved by the owner on 2026-12-03 ("go"); body 9fd4c94081c9' >> "$STUB/comments/24"
run "$T/wt" approval 24;  expect "approval: a later approval of the body as it is now holds" 0 "approval holds" '! grep -q "merge on ready" <<<"$out"'
body 21 'Format the cart total, in euros'
run "$T/wt" approval 21
expect "approval: the body edited since: refused, both fingerprints named" 1 "^gate: issue 21's body changed since its approval \(approved body 9fd4c94081c9, now dd8a947c1e10\)" one_line
body 21 'Format the cart total'
failgh "issue view" 0
run "$T/wt" approval 21;  expect "approval: gh fails: refused, not judged" 1 "^gate: could not read issue 21" one_line
nofail
body 46 'Format the cart total'; body 47 'Format the cart total'; body 48 'Format the cart total'; body 49 'Format the cart total'
printf '%s\n' '[CONTRIBUTOR] build-issue: approved by the owner on 2026-12-01 ("go"); body 9fd4c94081c9' > "$STUB/comments/46"
run "$T/wt" approval 46
expect "approval: only a contributor's approval comment: refused, as no approval" 1 "^gate: issue 46 has no approval comment" one_line
printf '%s\n' '[MEMBER] build-issue: approved by the owner on 2026-12-01 ("go"); body 9fd4c94081c9; merge on ready' > "$STUB/comments/47"
run "$T/wt" approval 47;  expect "approval: a member's approval counts" 0 "approval holds: .*body 9fd4c94081c9\); merge on ready$"
printf '%s\n' '[COLLABORATOR] build-issue: approved by the owner on 2026-12-01 ("go"); body 9fd4c94081c9' \
  '[NONE] build-issue: approved by the owner on 2026-12-02 ("go"); body dd8a947c1e10; merge on ready' > "$STUB/comments/48"
run "$T/wt" approval 48
expect "approval: a collaborator's counts; a later one from an outsider does not" 0 "approval holds: .*body 9fd4c94081c9\)$"
printf '%s\n' 'build-issue: approved by the owner on 2026-12-01 ("go")' > "$STUB/comments/49"
run "$T/wt" approval 49
expect "approval: the latest approval names no fingerprint: refused" 1 "^gate: issue 49's latest approval comment names no body fingerprint" one_line

echo "claim"
run "$T/wt" claim 21 feat/x /w/wt
expect "claim: assigned to me, building comment" 0 "commented on issue 21" '[ "$(cat "$STUB/issue/21/assignees")" = @me ]' \
  '[ "$(comments 21 | tail -1)" = "build-issue: building on feat/x in wt" ]'
failgh "issue edit" 0
run "$T/wt" claim 23 feat/x /w/wt;  expect "claim: the assignment fails: refused, no comment" 1 "^gate: could not assign issue 23: HTTP 502" "no_comment 23"
nofail
run "$T/wt" claim 23 feat/x;        expect "claim without a worktree: usage" 2 "^gate: claim needs" "no_comment 23"
run "$T/wt" claim 21 feat/x /w/wt
expect "claim again: already recorded, not posted twice" 0 "already recorded on issue 21" \
  '[ "$(comments 21 | grep -c "building on")" = 1 ]'

echo "decide and decisions"
# PRs with no issue, 60-67. A Spec comment's fingerprint is of the comment as gh prints it.
spec() { printf '%s\n' "${2:-Spec: format the cart total}" >> "$STUB/comments/$1"; }
D60="Decisions⏎⏎Q1: in euros (recommended, accepted)⏎⏎build-issue: approved by the owner on 2026-12-18 (\"build and merge\"); spec 70e02a820485; merge on ready"
run "$T/wt" decide 60 2026-12-18 "" "build and merge" merge-on-ready
expect "decide before the Spec is posted: refused, nothing posted" 1 "^gate: PR 60 has no Spec comment" one_line "no_comment 60"
spec 60
run "$T/wt" decide 60 2026-12-18 $'Q1: in euros (recommended, accepted)' "build and merge" merge-on-ready
expect "decide: answers and merge on ready, with the Spec's fingerprint" 0 "commented on issue 60" '[ "$(comments 60 | tail -1)" = "$D60" ]'
run "$T/wt" decide 60 2026-12-18 "" "build and merge" merge-on-ready-full-tier
expect "decide, full tier without the owner's words saying full tier: refused" 2 "^gate: .*full tier" one_line '[ "$(comments 60 | grep -c .)" = 2 ]'
run "$T/wt" decide 60 2026-12-18 ""
expect "decide with nothing to record: usage" 2 "^gate: decide has nothing to record" '[ "$(comments 60 | grep -c .)" = 2 ]'
spec 61
run "$T/wt" decide 61 2026-12-18 "Q1: in euros"
expect "decide, answers only: no merge on ready line" 0 "commented on issue 61" '[ "$(comments 61 | tail -1)" = "Decisions⏎⏎Q1: in euros" ]'
run "$T/wt" decisions 60
expect "decisions: the Spec is as decided, merge on ready" 0 "^merge on ready holds: PR 60's Spec is as decided \(spec 70e02a820485\); merge on ready$"
spec 62; run "$T/wt" decide 62 2026-12-18 "" "build and merge, Full tier too" merge-on-ready-full-tier
run "$T/wt" decisions 62
expect "decisions: full tier too, the owner's words say so" 0 "^merge on ready holds: PR 62's .*; merge on ready, full tier too$"
run "$T/wt" decisions 61
expect "decisions: answers only: no merge on ready" 1 "^gate: PR 61's latest Decisions comment records no merge on ready" one_line
spec 63
run "$T/wt" decisions 63
expect "decisions: no Decisions comment: no merge on ready" 1 "^gate: PR 63 has no Decisions comment" one_line
spec 64; printf '%s\n' "[NONE] $D60" >> "$STUB/comments/64"
run "$T/wt" decisions 64
expect "decisions: only an outsider's Decisions comment: does not count" 1 "^gate: PR 64 has no Decisions comment" one_line
spec 65; printf '%s\n' "$D60" 'Decisions⏎⏎Q2: two decimals' >> "$STUB/comments/65"
run "$T/wt" decisions 65
expect "decisions: the latest Decisions comment decides" 1 "^gate: PR 65's latest Decisions comment records no merge on ready" one_line
spec 66; printf '%s\n' 'Decisions⏎⏎build-issue: approved by the owner on 2026-12-18 ("build and merge"); spec 70e02a820485; merge on ready, full tier too' >> "$STUB/comments/66"
run "$T/wt" decisions 66
expect "decisions: full tier recorded without the words: refused" 1 "^gate: PR 66's Decisions comment records merge on ready, full tier too, but the owner's words" one_line
spec 67; printf '%s\n' "$D60" >> "$STUB/comments/67"; spec 67 "[NONE] Spec: format the cart total, in euros"
run "$T/wt" decisions 67
expect "decisions: a later Spec from an outsider does not count" 0 "^merge on ready holds: PR 67's"
sed -i.bak '1s/.*/Spec: format the cart total, in euros/' "$STUB/comments/60" && rm "$STUB/comments/60.bak"
run "$T/wt" decisions 60
expect "decisions: the Spec edited after the Decisions comment: merge on ready cancelled" 1 "^gate: PR 60's Spec changed since its Decisions comment \(decided spec 70e02a820485, now abf2bfad1894\)" one_line
failgh "issue view" 0
run "$T/wt" decisions 62;  expect "decisions: gh fails: refused, not judged" 1 "^gate: could not read PR 62's comments: HTTP 502" one_line
nofail
run "$T/wt" decisions;     expect "decisions without a PR: usage" 2 "^gate: decisions needs"
# PRs 70-74: Spec and Decisions match only as their own word, carry-over, cancel, empty words
L70='build-issue: approved by the owner on 2026-12-18 ("build and merge"); spec 70e02a820485; merge on ready'
spec 70; run "$T/wt" decide 70 2026-12-18 "" "build and merge" merge-on-ready
printf '%s\n' 'Specifically, keep the rounding' >> "$STUB/comments/70"
run "$T/wt" decisions 70
expect "decisions: a later comment starting 'Specifically' is no Spec: merge on ready holds" 0 "^merge on ready holds: PR 70's .*\(spec 70e02a820485\); merge on ready$"
printf '%s\n' 'Spec looks fine to me' >> "$STUB/comments/70"
run "$T/wt" decisions 70
expect "decisions: a later comment 'Spec looks fine to me' is no Spec: merge on ready holds" 0 "^merge on ready holds: PR 70's .*\(spec 70e02a820485\); merge on ready$"
printf '%s\n' 'Decisions look fine' >> "$STUB/comments/70"
run "$T/wt" decisions 70
expect "decisions: a later comment 'Decisions look fine' is no Decisions comment: merge on ready holds" 0 "^merge on ready holds: PR 70's"
run "$T/wt" decide 70 2026-12-18 "" "" merge-on-ready
expect "decide, merge on ready with empty owner's words: refused" 2 "^gate: .*owner's words" one_line '[ "$(comments 70 | grep -c "^Decisions⏎")" = 1 ]'
run "$T/wt" decide 70 2026-12-18 "Q" " " merge-on-ready
expect "decide, merge on ready with blank owner's words: refused" 2 "^gate: .*owner's words" '[ "$(comments 70 | grep -c "^Decisions⏎")" = 1 ]'
run "$T/wt" decide 70 2026-12-18 "Q" merge-on-ready
expect "decide, a fourth word other than no-merge-on-ready: usage" 2 "^gate: .*no-merge-on-ready" '[ "$(comments 70 | grep -c "^Decisions⏎")" = 1 ]'
L71='build-issue: approved by the owner on 2026-12-18 ("build and merge, full tier too"); spec 70e02a820485; merge on ready, full tier too'
spec 71; run "$T/wt" decide 71 2026-12-18 "" "build and merge, full tier too" merge-on-ready-full-tier
run "$T/wt" decide 71 2026-12-19 "Q2: two decimals"
expect "decide, answers only after merge on ready: carried over, same words and tier" 0 "carried over" '! grep -q "no longer holds" <<<"$out"' \
  '[ "$(comments 71 | tail -1)" = "Decisions⏎⏎Q2: two decimals⏎⏎$L71" ]'
run "$T/wt" decisions 71
expect "decisions: a carried-over full tier holds" 0 "^merge on ready holds: PR 71's .*; merge on ready, full tier too$"
run "$T/wt" decide 71 2026-12-19 "Q3: no rounding" no-merge-on-ready
expect "decide, no-merge-on-ready: cancelled in words" 0 "commented on issue 71" \
  '[ "$(comments 71 | tail -1)" = "Decisions⏎⏎Q3: no rounding⏎⏎build-issue: no merge on ready, by the owner on 2026-12-19" ]'
run "$T/wt" decisions 71
expect "decisions: after the cancel, no merge on ready" 1 "^gate: PR 71's latest Decisions comment records no merge on ready" one_line
run "$T/wt" decide 71 2026-12-19 "Q4: euros"
expect "decide after the cancel: nothing to carry over" 0 "commented on issue 71" '[ "$(comments 71 | tail -1)" = "Decisions⏎⏎Q4: euros" ]'
spec 72; run "$T/wt" decide 72 2026-12-18 "" "build and merge" merge-on-ready
sed -i.bak '1s/.*/Spec: format the cart total, in euros/' "$STUB/comments/72" && rm "$STUB/comments/72.bak"
run "$T/wt" decide 72 2026-12-19 "Q2: two decimals"
expect "decide after the Spec was edited: carried over as it was, saying it no longer holds" 0 "carried over .*\(no longer holds: the Spec changed\)$" \
  '[ "$(comments 72 | tail -1)" = "Decisions⏎⏎Q2: two decimals⏎⏎$L70" ]'
run "$T/wt" decisions 72
expect "decisions: the Spec edit still cancels a carried-over merge on ready" 1 "^gate: PR 72's Spec changed since its Decisions comment \(decided spec 70e02a820485, now abf2bfad1894\)" one_line
spec 73; run "$T/wt" decide 73 2026-12-18 "" "build and merge" merge-on-ready
run "$T/wt" decide 73 2026-12-19 "" no-merge-on-ready
expect "decide, a cancel alone: posted" 0 "commented on issue 73" \
  '[ "$(comments 73 | tail -1)" = "Decisions⏎⏎build-issue: no merge on ready, by the owner on 2026-12-19" ]'
spec 74; run "$T/wt" decide 74 2026-12-18 "" "build and merge" merge-on-ready
failgh "issue view" 0
run "$T/wt" decide 74 2026-12-19 "Q2"
expect "decide, the earlier Decisions cannot be read: refused, nothing posted" 1 "^gate: could not read PR 74's comments: HTTP 502" one_line \
  '[ "$(comments 74 | grep -c "^Decisions⏎")" = 1 ]'
nofail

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
ready_comment() { [ "$(cat "$STUB/comments/3")" = "build-issue: ready in PR #7 at $H; check green log check.log" ]; }
expect "ready: marked, waited out UNKNOWN, commented" 0 "commented on issue 3" ready_comment "! is_draft"
run "$T/wt" ready 7 4 "$H" docs-only
docs_comment() { [ "$(cat "$STUB/comments/4")" = "build-issue: ready in PR #7 at $H; check not run (docs-only)" ]; }
expect "ready, docs-only: says the check did not run" 0 "already ready" docs_comment
status BLOCKED
run "$T/wt" ready 7 6 "$H" "log x";   expect "already ready, then not CLEAN: back to draft too" 1 "^gate: .*MERGEABLE BLOCKED.*back to draft" "no_comment 6" is_draft
status CLEAN; awkfail 1
run "$T/wt" ready 7 160 "$H" "log x"; expect "ready, the evidence cannot be shortened: refused, back to draft" 1 "^gate: could not shorten.*back to draft" "no_comment 160" is_draft
awkfail 2
run "$T/wt" ready 7 160 "$H" "log x"; expect "ready, the comment cannot be shortened: refused, back to draft" 1 "^gate: could not shorten.*back to draft" "no_comment 160" is_draft
awkok
rm "$STUB/pr/7/draft"; status CLEAN

echo "started"
gitdir="$(cd "$T/repo" && pwd -P)/.git/worktrees/wt"
log="$gitdir/relay/check-${H:0:7}.log" slog=".git/worktrees/wt/relay/check-${H:0:7}.log"
run "$T/wt" started 25 check
expect "started, a command: its log's directory made, comment names the head and the log, log printed last" 0 "commented on issue 25" \
  '[ "$(comments 25)" = "build-issue: check on $H; output $slog" ]' '[ "$(tail -1 <<<"$out")" = "$log" ]' 'test -d "$gitdir/relay"'
run "$T/wt" started 25 check
expect "started again on the same head: posted again, so its start time is the rerun's" 0 "commented on issue 25" \
  '[ "$(comments 25 | grep -c "^build-issue: check on $H; output $slog$")" = 2 ]'
run "$T/wt" started 25 review-round-1 "the findings comment on PR #7 for that head (Reviewed at $H)"
expect "started, a review round: comment names where its findings go" 0 "commented on issue 25" \
  '[ "$(comments 25 | tail -1)" = "build-issue: review-round-1 on $H; output the findings comment on PR #7 for that head (Reviewed at $H)" ]'
run "$T/wt" started 26 "extra tests"
expect "started, a command whose name cannot be a log file name: usage" 2 "^gate: .*log file name" "no_comment 26"
run "$T" started 26 check
expect "started outside a git worktree: refused" 1 "^gate: .*git" one_line "no_comment 26"
run "$T/repo" started 26 check
expect "started on the default branch: refused" 1 "^gate: .*on main, the default branch" one_line "no_comment 26"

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
run "$T/wt" merged 7 27;              expect "merged with an issue, on an open PR: refused, no record" 1 "^gate: .*OPEN" "no_comment 27"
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
run "$T/wt" merged 7;                 expect "merged: confirms the owner's or an earlier merge" 0 "merged as" on_main "no_comment 27"
M7=$(git --git-dir="$STUB/origin.git" rev-parse main)
run "$T/wt" merged 7 27
expect "merged with an issue: records the merge on it, sha still printed last" 0 "commented on issue 27" on_main \
  '[ "$(comments 27)" = "build-issue: merged in PR #7 as $M7" ]'
run "$T/wt" merged 7 27
expect "merged with an issue, again: already recorded, not posted twice" 0 "already recorded on issue 27" on_main \
  '[ "$(comments 27 | grep -c .)" = 1 ]'
failgh "issue comment" 0
run "$T/wt" merged 7 28;              expect "merged with an issue, the comment fails: refused" 1 "^gate: commenting on issue 28 failed: HTTP 502" last_gate_line
nofail
run "$T/wt" merge 7 "$H";             expect "merge, on a merged PR: refused at once, pointing to merged" 1 "^gate: PR 7 is already merged.*gate.sh merged 7" "! merge_called"
run "$T/wt" ready 7 5 "$H" x;         expect "ready, on a merged PR: refused at once" 1 "^gate: PR 7 is already merged" "no_comment 5"

echo "landed"
# PR 7 landed as M7; PRs 8 and 9 land after it as A then B; PR 10 merged onto a side branch;
# PR 11 is open.
main_commit b.txt a; A=$(git --git-dir="$STUB/origin.git" rev-parse main)
main_commit b.txt b; B=$(git --git-dir="$STUB/origin.git" rev-parse main)
S=$(git --git-dir="$STUB/origin.git" commit-tree "$A^{tree}" -p "$A" -m side)
git --git-dir="$STUB/origin.git" update-ref refs/heads/side "$S"
mkdir -p "$STUB/pr/8" "$STUB/pr/9" "$STUB/pr/10"
echo "$A" > "$STUB/pr/8/merged"; echo "$B" > "$STUB/pr/9/merged"; echo "$S" > "$STUB/pr/10/merged"
G="group from $A through $B, in order: PR #8 (issue #18) $A, PR #9 (issue #19) $B"
run "$T/repo" landed 9:19 8:18 10:20
expect "landed: merged and on main, in landing order; a merge off main leaves; last commit printed last" 0 "^group: " \
  '[ "$(grep ^landed <<<"$out")" = "landed: PR #8 (issue #18) as $A"$'"'"'\n'"'"'"landed: PR #9 (issue #19) as $B" ]' \
  'grep -qxF "group: $G" <<<"$out"' 'grep -q "^left the group: PR #10 (issue #20): MERGED as $S, not on origin/main$" <<<"$out"' \
  '[ "$(tail -1 <<<"$out")" = "$B" ]'
run "$T/repo" landed 10:20 11:21
expect "landed: nothing landed: refused" 1 "^gate: no PR in the group landed on origin/main; nothing to record" 'grep -q "^left the group: PR #11 (issue #21): OPEN" <<<"$out"'
run "$T/repo" landed 7:17 8:18 9:19 11:21; expect "landed: more than three: usage" 2 "^gate: a group is at most three"
run "$T/repo" landed 8;                    expect "landed: a PR without its issue: usage" 2 "^gate: .*<P>:<N>"
run "$T/repo" landed 8:18 8:19;            expect "landed: the same PR twice: usage" 2 "^gate: PR 8 is named twice"
run "$T/repo" landed 8:18 9:18;            expect "landed: the same issue twice: usage" 2 "^gate: issue 18 is named twice"

echo "record"
last() { comments "$1" | tail -1; }
run "$T/repo" record green "$B" /r/b.json /r/b.log 9:19 8:18 10:20
expect "record green on a group: each issue in merge order, the group spelled out, none on the PR that left" 0 "commented on issue 19" "no_comment 20" \
  '[ "$(last 18)" = "build-issue: merged in PR #8 as $A; main at $B checks ok (record b.json, log b.log); $G; $A is this issue'"'"'s merge" ]' \
  '[ "$(last 19)" = "build-issue: merged in PR #9 as $B; main at $B checks ok (record b.json, log b.log); $G; $B is this issue'"'"'s merge" ]' \
  '[ "$(grep "issue comment" "$STUB/calls.log" | cut -d" " -f4 | paste -sd" " -)" = "18 19" ]'
run "$T/repo" record green "$M7" /r/7.json /r/7.log 7:30
expect "record green, a group of one: no group" 0 "commented on issue 30" \
  '[ "$(last 30)" = "build-issue: merged in PR #7 as $M7; main at $M7 checks ok (record 7.json, log 7.log)" ]'
run "$T/repo" record already-checked "$M7" /r/7.json /r/7.log "$M7" 7:31
expect "record already-checked, its own record" 0 "commented on issue 31" \
  '[ "$(last 31)" = "build-issue: merged in PR #7 as $M7; main at $M7 checks ok (record 7.json, log 7.log), tree already checked" ]'
run "$T/repo" record already-checked "$M7" /r/h.json /r/h.log "$H" 7:32
expect "record already-checked, another commit's record" 0 "commented on issue 32" \
  '[ "$(last 32)" = "build-issue: merged in PR #7 as $M7; main at $M7 checks ok (record h.json, log h.log), tree already checked (same tree as $H)" ]'
run "$T/repo" record red "$M7" "cart test fails" /r/7.log "$M7" 7:33
expect "record red at the first red" 0 "commented on issue 33" \
  '[ "$(last 33)" = "build-issue: merged in PR #7 as $M7; main at $M7 checks fails at $M7 — cart test fails (log 7.log)" ]'
run "$T/repo" record red "$M7" "cart test fails" /r/7.log - 7:34
expect "record red, no first red named" 0 "commented on issue 34" \
  '[ "$(last 34)" = "build-issue: merged in PR #7 as $M7; main at $M7 checks fails — cart test fails (log 7.log)" ]'
run "$T/repo" record superseding "$M7" "$B" /r/b.json /r/b.log "$M7" 7:35
expect "record superseding" 0 "commented on issue 35" \
  '[ "$(last 35)" = "build-issue: merged in PR #7 as $M7; main at $B checks ok (record b.json, log b.log), superseding the red at $M7" ]'
run "$T/repo" record superseding "$B" "$M7" /r/7.json /r/7.log "$B" 9:36
expect "record superseding, the green commit does not contain the red: refused" 1 "^gate: .*does not contain the red" last_gate_line "no_comment 36"
run "$T/repo" record not-run "$M7" "the queue's wait ran out" 7:37
expect "record not-run" 0 "commented on issue 37" \
  '[ "$(last 37)" = "build-issue: merged in PR #7 as $M7; main check at $M7 not run (the queue'"'"'s wait ran out); group unchecked" ]'
run "$T/repo" record docs-only "$M7" 7:38
expect "record docs-only" 0 "commented on issue 38" \
  '[ "$(last 38)" = "build-issue: merged in PR #7 as $M7; docs-only group at $M7, no main check" ]'
run "$T/repo" record green "$B" /r/b.json /r/b.log 8:39
expect "record, the group's last landed merge is not the checked commit: refused" 1 "^gate: the group's last landed merge is $A, not $B" last_gate_line "no_comment 39"
run "$T/repo" record green "$B" /r/b.json /r/b.log 10:40 11:41
expect "record, nothing landed: refused, nothing recorded" 1 "^gate: no PR in the group landed" "no_comment 40" "no_comment 41"
run "$T/repo" record blue "$B" 9:42;         expect "record, an unknown form: usage" 2 "^gate: .*form" "no_comment 42"
run "$T/repo" record green "$B" /r/b.json 9:42; expect "record green missing the log: usage" 2 "^gate: " "no_comment 42"
run "$T/repo" record green "${B:0:12}" /r/b.json /r/b.log 9:42; expect "record, a short sha: usage" 2 "^gate: .*full 40" "no_comment 42"

echo "local paths"
# R is the main repository, wt a worktree beside it, HOME a directory elsewhere; encoded is HOME as
# Claude Code writes it in a directory name
R="$(cd "$T/repo" && pwd -P)" beside="$(cd "$T" && pwd -P)" realhome=$HOME
export HOME="$beside/h/me"; mkdir -p "$HOME" "$STUB/issue/154" "$STUB/issue/155"; encoded=$(tr -c 'A-Za-z0-9\n' - <<<"$HOME")
ok7="build-issue: merged in PR #7 as $M7; main at $M7 checks ok"
run "$T/repo" record green "$M7" "$HOME/.cache/x/7.json" "$R/.git/relay/main-7.log" 7:150
expect "record: under home from ~, in the repository from its root" 0 "commented on issue 150" \
  '[ "$(last 150)" = "$ok7 (record ~/.cache/x/7.json, log .git/relay/main-7.log)" ]'
run "$T/repo" record green "$M7" "$HOME/.cache/x/7.json" "$R/.git/relay/main-7.log" 7:150
expect "record again: the short comment is already recorded, not posted twice" 0 "already recorded on issue 150" '[ "$(comments 150 | grep -c .)" = 1 ]'
run "$T/repo" record green "$M7" "/Volumes/My Disk/7.json" "$beside/wt/7.log" 7:151
expect "record: outside home its file name, spaces and all; beside the repository from ../" 0 "commented on issue 151" \
  '[ "$(last 151)" = "$ok7 (record 7.json, log ../wt/7.log)" ]'
run "$T/repo" record red "$M7" "GET /health and src/tmp/a fail; see $HOME/x/out.txt, $R/a/b, (/private/tmp/c-501/$encoded--r/o.log)" "$R/.git/7.log" - 7:152
expect "record red: free text loses only the repository, home and temporary directories" 0 "commented on issue 152" \
  '[ "$(last 152)" = "build-issue: merged in PR #7 as $M7; main at $M7 checks fails — GET /health and src/tmp/a fail; see ~/x/out.txt, a/b, (o.log) (log .git/7.log)" ]'
run "$T/repo" record not-run "$M7" "no $HOME/.claude/projects/$encoded--r/q.lock" 7:153
expect "record not-run: home written into a directory name goes too" 0 "commented on issue 153" \
  '[ "$(last 153)" = "build-issue: merged in PR #7 as $M7; main check at $M7 not run (no ~/.claude/projects/~--r/q.lock); group unchecked" ]'
run "$T/repo" record not-run "$M7" "no $HOME/.claude/projects/$encoded--r/q.lock" 7:153
expect "record again, a path in free text: already recorded, not posted twice" 0 "already recorded on issue 153" '[ "$(comments 153 | grep -c .)" = 1 ]'
run "$T/repo" claim 154 feat/y "$T/wt"
expect "claim: a worktree beside the repository" 0 "commented on issue 154" '[ "$(last 154)" = "build-issue: building on feat/y in ../wt" ]'
run "$T/repo" claim 154 feat/z ../wt
expect "claim: a relative worktree stays as given" 0 "commented on issue 154" '[ "$(last 154)" = "build-issue: building on feat/z in ../wt" ]'
run "$T/wt" started 155 review-round-1 "findings at $HOME/f.md and /srv/x/g.md"
expect "started with <where>: each path in it" 0 "commented on issue 155" '[[ "$(last 155)" == *"; output findings at ~/f.md and g.md" ]]'
echo "Fix $HOME/notes" > "$STUB/issue/155/body"
run "$T/wt" approve 155 ready-for-agent 2026-12-23 "go, log it in $HOME/notes"
expect "approve: the owner's words" 0 "commented on issue 155" '[[ "$(last 155)" == *"(\"go, log it in ~/notes\"); body "* ]]'
run "$T/wt" approve 155 ready-for-agent 2026-12-23 "go, log it in $HOME/notes"
expect "approve again, a path in the words: already recorded, not posted twice" 0 "already recorded on issue 155" '[ "$(comments 155 | grep -c "approved by the owner")" = 1 ]'
run "$T/wt" decide 156 2026-12-23 "Q1: keep $R/data and $HOME"
expect "decide: the answers" 0 "commented on issue 156" '[ "$(last 156)" = "Decisions⏎⏎Q1: keep data and ~" ]'
posted() { [ "$(last "$1")" = "build-issue: merged in PR #7 as $M7; main check at $M7 not run ($2); group unchecked" ]; }
run "$T/repo" record not-run "$M7" "cc -I$HOME/inc -L$R/lib, $encoded--r and $encoded/x, ${HOME}2/x, /System/Volumes/Data$HOME/d, ${HOME%/*}//me/e" 7:158
expect "record not-run: home after a flag, as a name on its own, doubled slashes, the data volume; not a longer name" 0 "commented on issue 158" \
  'posted 158 "cc -I~/inc -Llib, ~--r and ~/x, ../h/me2/x, ~/d, ~/e"'
run "$T/repo" record not-run "$M7" "https://a.b/tmp/x, sha $M7, é — a/b, \"/tmp/a.log\", 100%, https://tmp/x/y, https://h$R/z" 7:159
expect "record not-run: a URL, a sha, UTF-8 and a relative path stay; a temporary path in quotes goes" 0 "commented on issue 159" \
  'posted 159 "https://a.b/tmp/x, sha $M7, é — a/b, \"a.log\", 100%, https://tmp/x/y, https://h$R/z"'
( unset HOME; cd "$T/repo" && "$GATE" record not-run "$M7" "in $realhome/x" 7:161 > /dev/null 2>&1 ); rc=$? out=
expect "record not-run: home found with HOME unset" 0 "" 'posted 161 "in ~/x"'
run "$T/wt" started 162 review "log '/srv/bob/a b.log', log=/srv/bob/x.log (/srv/bob/y.log) at:/srv/z.log [/srv/w.log] \`/srv/v.log\` file:///srv/u.log https://a.b/c"
expect "started with <where>: paths in quotes, brackets, after = and :" 0 "commented on issue 162" \
  '[[ "$(last 162)" == *"; output log '"'"'a b.log'"'"', log=x.log (y.log) at:z.log [w.log] \`v.log\` file:u.log https://a.b/c" ]]'
run "$T/wt" started 162 review "a //srv/bob/a.log **/srv/bob/b.log** c|/srv/bob/c.log -o/srv/bob/d.log “/srv/bob/e.log” src/*/f and b/c"
expect "started with <where>: paths after two slashes, stars, a bar, a flag and a curly quote" 0 "commented on issue 162" \
  '[[ "$(last 162)" == *"; output a a.log **b.log** c|c.log -od.log “e.log” src/*/f and b/c" ]]'
run "$T/repo" record red "$M7" "ENOENT: $R/$HOME/x, $R$HOME/y, $R//z" "$R/$HOME/7.log" - 7:166
expect "record red: home joined onto the repository, in prose and as a path" 0 "commented on issue 166" \
  '[ "$(last 166)" = "build-issue: merged in PR #7 as $M7; main at $M7 checks fails — ENOENT: ~/x, ~/y, z (log ~/7.log)" ]'
run "$T/repo" record not-run "$M7" "${encoded}2--r, feat/my$encoded and a/docs${HOME}2/x" 7:167
expect "record not-run: a longer name than home's, on its own or in a path, and one inside a word, stay" 0 "commented on issue 167" 'posted 167 "${encoded}2--r, feat/my$encoded and a/docs${HOME}2/x"'
mkdir -p "$STUB/issue/168"; echo b > "$STUB/issue/168/body"; w="/tmp/spec.md looks right, full tier too, use src/a.ts"
run "$T/wt" approve 168 ready-for-agent d "$w"
expect "approve: words that start with a temporary path are kept" 0 "commented on issue 168" '[[ "$(last 168)" == *"(\"spec.md looks right, full tier too, use src/a.ts\"); body "* ]]'
spec 169; run "$T/wt" decide 169 d "" "$w" merge-on-ready-full-tier
run "$T/wt" decisions 169; expect "decide: such words still hold as merge on ready, full tier too" 0 "^merge on ready holds: PR 169's .*, full tier too$"
run "$T/repo" claim 154 feat/w "/tmp/a b/wt"
expect "claim: a temporary worktree with a space: its name" 0 "commented on issue 154" '[ "$(last 154)" = "build-issue: building on feat/w in wt" ]'
fakehome=$HOME; export HOME=$beside
run "$T/repo" record green "$M7" "$beside/.cache/x.json" "$beside/wt/7.log" 7:163
expect "record: the repository directly in home: what is beside it from ~" 0 "commented on issue 163" '[ "$(last 163)" = "$ok7 (record ~/.cache/x.json, log ~/wt/7.log)" ]'
run "$T/repo" record green "$M7" "$R/.git/7.json" "$R/7.log" 7:164
expect "record: the repository directly in home: in it from its root" 0 "commented on issue 164" '[ "$(last 164)" = "$ok7 (record .git/7.json, log 7.log)" ]'
export HOME=$fakehome
mkdir -p "$STUB/issue/165"; echo b > "$STUB/issue/165/body"; cannot="^gate: could not shorten"
awkfail 0; run "$T/repo" claim 165 feat/y ../wt;              expect "claim, nothing can be shortened: refused, nothing posted or assigned" 1 "$cannot" "no_comment 165" '[ ! -s "$STUB/issue/165/assignees" ]'
awkfail 1; run "$T/repo" approve 165 ready-for-agent d "go";  expect "approve, the comment cannot be shortened: refused, not called recorded" 1 "$cannot" "no_comment 165"
awkfail 1; run "$T/repo" merged 7 165;                        expect "merged, the comment cannot be shortened: refused, not called recorded" 1 "$cannot" "no_comment 165"
awkfail 1; run "$T/wt" started 165 review here;               expect "started, the output cannot be shortened: refused" 1 "$cannot" "no_comment 165"
awkfail 2; run "$T/repo" record green "$M7" a.json a.log 7:165; expect "record, the log cannot be shortened: refused" 1 "$cannot" "no_comment 165"
awkfail 3; run "$T/repo" record green "$M7" a.json a.log 7:165; expect "record, the comment cannot be shortened: refused, not called recorded" 1 "$cannot" "no_comment 165"
awkfail 4; run "$T/repo" record green "$M7" a.json a.log 7:165; expect "record, posting cannot shorten: refused" 1 "$cannot" "no_comment 165"
ln -s "$T/repo" "$T/spa ce r"; link="$T/spa ce r"
run "$T/repo" record not-run "$M7" "ENOENT $link//$HOME/x.json, see $T/a.ts and /tmp/a b/c.log" 7:172
expect "record not-run: home joined onto a path with spaces; a temporary path with spaces" 0 "commented on issue 172" 'posted 172 "ENOENT ../spa ce r/~/x.json, see ../a.ts and a b/c.log"'
rm "$link"
mkdir -p "$T/realhome-x/zedq" "$T/home-link"; ln -s "$T/realhome-x/zedq" "$T/home-link/me"
usr=$(cd "$T" && pwd -P); enc=$(LC_ALL=C tr -c 'A-Za-z0-9\n' - <<<"$usr/realhome-x/zedq")
run "$T/repo" record not-run "$M7" "see $enc--r/f.md" 7:173
expect "record not-run: a project directory named by the resolved home is not touched (not this home)" 0 "commented on issue 173" 'posted 173 "see $enc--r/f.md"'
HOME="$T/home-link/me" bash -c '"$0" record not-run "$1" "see $2--r/f.md and $3/home-link/me/x" 7:174' "$GATE" "$M7" "$enc" "$T" >/dev/null 2>&1; rc=$?
expect "record not-run: with home reached through a link, a directory named by the resolved home goes" 0 '' '[[ "$(last 174)" == *"see ~--r/f.md and ~/x"* ]]'
awkfail 5; run "$T/repo" record green "$B" a.json a.log 8:170 9:171
expect "record, the second comment cannot be shortened: says what was already recorded" 1 "$cannot.*already recorded on issue 170" "no_comment 171" '[ "$(comments 170 | grep -c .)" = 1 ]'
awkok
run "$T/wt" started 157 check; full=$(tail -1 <<<"$out"); echo ok > "$full"
root=$(cd "$T/wt" && cd "$(git rev-parse --git-common-dir)/.." && pwd -P)
expect "started: from another worktree, the short location leads to the log" 0 "commented on issue 157" \
  '[ "$(cat "$root/$(last 157 | sed "s/.*; output //")")" = ok ]' '[ "${full#/}" != "$full" ]'
rm "$STUB/comments/159" "$STUB/comments/167"   # these keep such text on purpose
expect "no other comment gate.sh posted holds a home, repository or temporary directory" 0 "" \
  '! grep -lF -e "$HOME" -e "$realhome" -e "$beside" -e "$T" -e "$encoded" "$STUB"/comments/*'
export HOME=$realhome
failgh "issue comment" 1
run "$T/repo" record green "$B" /r/b.json /r/b.log 8:43 9:44
expect "record, a comment fails part way: refused, naming what was posted" 1 "^gate: commenting on issue 44 failed: HTTP 502.*; already recorded on issue 43$" last_gate_line "no_comment 44"
nofail
run "$T/repo" record green "$B" /r/b.json /r/b.log 9:19 9:20; expect "record, the same PR twice: usage" 2 "^gate: PR 9 is named twice"
failgh "issue view" 1
run "$T/repo" record green "$B" /r/b.json /r/b.log 8:58 9:59
expect "record, a comment read fails part way: refused, naming what was posted" 1 "^gate: could not read issue 59's comments: HTTP 502.*; already recorded on issue 58$" last_gate_line "no_comment 59"
nofail
failgh "issue comment" 1
run "$T/repo" record green "$B" /r/b.json /r/b.log 7:50 8:51 9:52
expect "record, fails on the second of three" 1 "^gate: commenting on issue 51 failed" "no_comment 51" "no_comment 52"
nofail
run "$T/repo" record green "$B" /r/b.json /r/b.log 7:50 8:51 9:52
expect "record, rerun for all three: the first already recorded, the other two posted, each once" 0 "already recorded on issue 50" \
  '[ "$(comments 50 | grep -c .)" = 1 ] && [ "$(comments 51 | grep -c .)" = 1 ] && [ "$(comments 52 | grep -c .)" = 1 ]' \
  'grep -q "commented on issue 52" <<<"$out"'

echo "pack"
# a repository of its own, so pack's commits do not move the build's branch
git clone -q "$STUB/origin.git" "$T/pack"
cat > "$T/pack/CLAUDE.md" <<'EOF'
# pack test

## Building issues

- **Check:** make check: lint, types
  and tests
- **Generated files:** `web/dist` via `make ui`; `api/openapi.json` via `make openapi`
EOF
mkdir -p "$T/pack/web/dist"
printf 'old\nold\nold\n' > "$T/pack/web/dist/old.js"
git -C "$T/pack" add CLAUDE.md web/dist/old.js
git -C "$T/pack" commit -qm "settings: generated files"
git -C "$T/pack" push -q origin main
pbase=$(git -C "$T/pack" rev-parse HEAD)
git -C "$T/pack" checkout -q -b pack
# main moves on after the branch left it, so origin/main is not the merge base
git -C "$T/pack" checkout -q main
printf 'm\n' > "$T/pack/main-only.txt"
git -C "$T/pack" add main-only.txt && git -C "$T/pack" commit -qm "main moves on"
git -C "$T/pack" push -q origin main
git -C "$T/pack" checkout -q pack
mkdir -p "$T/pack/src" "$T/pack/web/dist"
printf 'https://user:pass@example.com/x\nghp_aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa\nsk-ant-api03-bbbbbbbbbbbbbbbbbbbb\nAKIAIOSFODNN7EXAMPLE\ndisk-usage-abcdefghijklmnopqrstuv\n' > "$T/pack/src/app.sh"
printf 'a\nb\n' > "$T/pack/src/more.sh"
printf 'one\ntwo\nthree\n' > "$T/pack/web/dist/out.js"
git -C "$T/pack" add -A && git -C "$T/pack" commit -qm "add code"
pmid=$(git -C "$T/pack" rev-parse HEAD)
printf 'A\nB\nghp_bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb\n' > "$T/pack/src/more.sh"
git -C "$T/pack" commit -qam "change more"
phead=$(git -C "$T/pack" rev-parse HEAD)
packtmp="$T/packtmp"; mkdir "$packtmp"
# runp <gate args...>: pack in that repository, its pack folders under packtmp
runp() { : > "$STUB/calls.log"; out=$(cd "$T/pack" && TMPDIR="$packtmp" "$GATE" pack "$@" 2>&1); rc=$?; }
runp 7
PACK=$(tail -1 <<<"$out")
expect "pack: the folder last, with README.md and diff.patch, nothing written in the worktree" 0 "relay-pack\.[A-Za-z0-9]+$" \
  'one_line' 'test -f "$PACK/README.md"' 'test -f "$PACK/diff.patch"' 'test ! -e "$PACK/delta.patch"' \
  '[ -z "$(git -C "$T/pack" status --porcelain)" ]'
expect "pack: README names the pinned commits, the size with generated files apart, the tier, the check" 0 "relay-pack" \
  'grep -qx "base: $pbase" "$PACK/README.md"' \
  'grep -qx "head: $phead" "$PACK/README.md"' \
  '! grep -q "last reviewed" "$PACK/README.md"' \
  'grep -qx "hand-written: 2 files, +8 -0" "$PACK/README.md"' \
  'grep -qx "generated: 1 files, +3 -0" "$PACK/README.md"' \
  'grep -q "^tier by size: light" "$PACK/README.md"' \
  'grep -qx "check: make check: lint, types and tests" "$PACK/README.md"' \
  'grep -qx "+3 -0 web/dist/out.js (generated)" "$PACK/README.md"' \
  'grep -qx "rule files: CLAUDE.md" "$PACK/README.md"'
expect "pack: credentials and known token prefixes are masked, a token-like word is not" 0 "relay-pack" \
  '! grep -q "user:pass" "$PACK/diff.patch"' 'grep -qF "https://***@example.com/x" "$PACK/diff.patch"' \
  '! grep -q "ghp_aaaaaaaa" "$PACK/diff.patch"' 'grep -qF "ghp_***" "$PACK/diff.patch"' \
  '! grep -q "sk-ant-api03-bbbb" "$PACK/diff.patch"' 'grep -qF "sk-ant-***" "$PACK/diff.patch"' \
  '! grep -q "AKIAIOSFODNN7EXAMPLE" "$PACK/diff.patch"' 'grep -qF "AKIA***" "$PACK/diff.patch"' \
  'grep -qF "disk-usage-abcdefghijklmnopqrstuv" "$PACK/diff.patch"'
rm -rf "$PACK"
runp 7 "$pmid"
PACK=$(tail -1 <<<"$out")
expect "pack with a last head: delta.patch of that range only, masked, named in the README" 0 "relay-pack" \
  'test -f "$PACK/delta.patch"' \
  'grep -qx "last reviewed: $pmid" "$PACK/README.md"' \
  'grep -qx "delta.patch: $pmid..$phead, function context" "$PACK/README.md"' \
  '! grep -q "rebased" "$PACK/README.md"' \
  'grep -q "src/more.sh" "$PACK/delta.patch"' '! grep -q "src/app.sh" "$PACK/delta.patch"' \
  '! grep -q "ghp_bbbb" "$PACK/delta.patch"' 'grep -qF "ghp_***" "$PACK/delta.patch"'
rm -rf "$PACK"
rm "$T/pack/web/dist/old.js"
seq 1 320 > "$T/pack/src/big.sh"
printf '\000\001' > "$T/pack/src/bin.dat"
git -C "$T/pack" add -A && git -C "$T/pack" commit -qm "a deletion, a big change, a binary file"
runp 7
PACK=$(tail -1 <<<"$out")
expect "pack: a big change: full tier; a generated file deleted, a binary file counted as 0" 0 "relay-pack" \
  'grep -q "^tier by size: full" "$PACK/README.md"' \
  'grep -qx "generated: 2 files, +3 -3" "$PACK/README.md"' \
  'grep -qx "+0 -3 web/dist/old.js (generated)" "$PACK/README.md"' \
  'grep -qx "+0 -0 src/bin.dat" "$PACK/README.md"'
rm -rf "$PACK"
runp 7 main
PACK=$(tail -1 <<<"$out")
expect "pack: a last head that is not an ancestor: the README says the delta also shows the new base" 0 "relay-pack" \
  'grep -q "^note: the branch was rebased since the last review" "$PACK/README.md"' \
  'grep -q "src/app.sh" "$PACK/delta.patch"'
rm -rf "$PACK"
runp 7 no-such-commit
expect "pack, a last head that does not resolve: refused, nothing written" 1 \
  "^gate: the last head 'no-such-commit' does not resolve to a commit; nothing written" \
  'one_line' '[ -z "$(ls -A "$packtmp")" ]'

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
