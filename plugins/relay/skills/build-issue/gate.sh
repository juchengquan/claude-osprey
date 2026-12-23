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
#   gate.sh merged P [N]            confirm only, for a PR merged elsewhere or already confirmed;
#                                   with N, comment on issue N
#                                   "build-issue: merged in PR #P as <merge commit>"
#   gate.sh cleanup <worktree> <branch>
#                                   from outside the worktree: remove it, the local branch and
#                                   the remote branch, saying which were already gone
#   gate.sh approve N <label> <date> <owner's words> [merge-on-ready | merge-on-ready-full-tier]
#                                   record the owner's approval of issue N's body as it reads now:
#                                   make <label> where it is missing, add it, and comment
#                                   "build-issue: approved by the owner on <date> ("<words>"); body <fp>",
#                                   ending "; merge on ready" with merge-on-ready, or
#                                   "; merge on ready, full tier too" with merge-on-ready-full-tier,
#                                   which the owner's words must say ("full tier", in any case).
#                                   <fp> is the first 12 hex digits of the sha256 of the body
#                                   exactly as gh prints it
#   gate.sh approval N              does issue N's latest approval comment hold: is its <fp> the
#                                   body's now? Says whether it ends "; merge on ready" (", full
#                                   tier too"). Only comments from accounts GitHub marks OWNER,
#                                   MEMBER or COLLABORATOR count
#   gate.sh claim N <branch> <worktree>
#                                   assign issue N to @me; comment
#                                   "build-issue: building on <branch> in <worktree>"
#   gate.sh started N <run> [<where>]
#                                   from the build's worktree (never on the default branch), as a
#                                   long run on its HEAD starts:
#                                   comment "build-issue: <run> on <HEAD sha>; output <where>".
#                                   Without <where> (a command run), <where> is the log
#                                   <git dir>/relay/<run>-<short sha>.log: its directory is made,
#                                   and it is printed last. Posted each time, even when the same
#                                   text is already the latest, so it gives the rerun's start time
#   gate.sh decide P <date> <answers> [<owner's words> merge-on-ready | merge-on-ready-full-tier
#                                   | no-merge-on-ready]
#                                   for PR P with no issue, after its Spec comment (one whose first
#                                   word is "Spec"): comment "Decisions" on a line of its own, then
#                                   <answers> (may be empty when a merge word is given), then:
#                                   for merge on ready, the line
#                                   "build-issue: approved by the owner on <date> ("<words>"); spec <sfp>; merge on ready"
#                                   (", full tier too" with merge-on-ready-full-tier, which the
#                                   owner's words must say; the words are never empty). <sfp> is the
#                                   first 12 hex digits of the sha256 of the latest Spec comment
#                                   exactly as gh prints it. With no-merge-on-ready, the line
#                                   "build-issue: no merge on ready, by the owner on <date>". With
#                                   neither, the latest Decisions comment's merge on ready line, as
#                                   it is, carried over
#   gate.sh decisions P             does PR P's merge on ready hold: does its latest Decisions
#                                   comment (first line "Decisions") record it, say "full tier" for
#                                   the full tier, and is its <sfp> the latest Spec comment's now?
#                                   Reads only
#   gate.sh pack P [last head]
#                                   from the build's worktree: write the review pack for PR P, one
#                                   folder holding README.md, diff.patch and, with <last head>,
#                                   delta.patch, and print the folder last. It is pinned: base is
#                                   where HEAD left origin/<default branch>, head is HEAD, and
#                                   <last head> is resolved as a commit; when one does not resolve
#                                   it writes nothing and fails. diff.patch is base..head with
#                                   function context, delta.patch is <last head>..head (after a
#                                   rebase it also shows the new base's changes, which README.md
#                                   notes); the credentials in URLs and tokens with a known prefix
#                                   are masked. README.md names the pinned commits, each changed file,
#                                   the size in files and added/removed lines (the hand-written
#                                   ones apart from the *generated files* setting, read from the
#                                   head's CLAUDE.md or AGENTS.md), the tier that size suggests,
#                                   the *check* setting from the same file, and the rule files.
#                                   The folder is in the session's temporary directory, never in
#                                   the worktree.
#   gate.sh landed <P>:<N> ...      a group of at most three merges, each PR P with its issue N:
#                                   which landed (MERGED, its merge commit on the default branch),
#                                   in landing order; which left the group; the group's text
#                                   ("group from ... is this issue's merge" without the last part)
#                                   when more than one landed; the last landed merge commit, last
#   gate.sh record <form> <last> [<form args>] <P>:<N> ...
#                                   the group check's result, on the issue of every landed PR in
#                                   landing order, as "build-issue: merged in PR #P as <its merge>;
#                                   <result>[; <group>]"; <last> must still be the group's last
#                                   landed merge. <form args> and <result> by form:
#     green <record> <log>          main at <last> checks ok (record <record>, log <log>)
#     already-checked <record> <log> <checked head>
#                                   the same, then ", tree already checked", with
#                                   " (same tree as <checked head>)" when that is not <last>
#     red <what> <log> <first red>  main at <last> checks fails at <first red> — <what> (log <log>);
#                                   <first red> - leaves out "at <first red>"
#     superseding <green> <record> <log> <red>
#                                   main at <green> checks ok (record <record>, log <log>),
#                                   superseding the red at <red>; <green> must contain <red>
#     not-run <why>                 main check at <last> not run (<why>); group unchecked
#     docs-only                     docs-only group at <last>, no main check
#
# Exit codes: 0 done; 1 a condition failed or a call failed, as one line starting "gate:", and
# nothing after it ran; 2 a usage error or a missing tool; 3 (uptodate only) rebase.
# Only comments from accounts GitHub marks OWNER, MEMBER or COLLABORATOR are read. A comment that
# is already the issue's latest "build-issue:" comment, word for word, is not posted again (started
# aside): it says "already recorded", so a rerun after a failure is safe. A group names each PR and
# each issue once. No comment it posts holds an absolute local path, since a repository may be public:
# a path in the main repository is written from its root (.git/relay/x.log), one beside it from ../,
# any other under home from ~, and any other given as a log, record, worktree or evidence as its file
# name. A relative one is posted as given: give it from that root. When a text cannot be shortened,
# nothing is posted. What it prints for the caller to use keeps the full path. <head> is a full 40-character sha. GATE_WAIT (seconds, default 120) bounds each wait on
# GitHub, polled every GATE_INTERVAL seconds (default 5); GATE_CALL_LIMIT (default 60) bounds
# each gh call and each git call that reaches origin. Needs git and gh (or gh-cli); approve and
# approval need shasum too.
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
full_sha() { [[ $1 =~ ^[0-9a-f]{40}$ ]] || usage "${2:-<head>} must be a full 40-character sha, not '$1'"; }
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
}
rebase() { echo "rebase: $*"; exit 3; }
# short <mode>: stdin with its local paths shortened, as the top of this file says; what is already
# short stays as it is. <mode> says what stdin is:
#   text   prose: only the repository, home and temporary directories go, so "GET /health" stays
#   words  a few words that may name paths: each path in it starting with / becomes its file name. One
#          with spaces has to be quoted, or its end reads as more words
#   path   one path, spaces and all: still starting with /, it becomes its file name
# Where home may be meant it is replaced: odd text is better than a username. Callers use shorten.
short() {
  local common root home real rules= r name
  # home as HOME says and as the password database does, each also with its links followed
  for home in "${HOME:-}" "$(unset HOME; printf '%s' ~)"; do
    home=${home%/}
    case $home in /?*) ;; *) continue;; esac
    real=$(cd "$home" 2>/dev/null && pwd -P)
    for r in "$home" "$real" "${real#/private}"; do
      case $r in /?*) rules+="home"$'\t'"$r"$'\n'"home"$'\t'"/System/Volumes/Data$r"$'\n';; esac
    done
    # home as Claude Code writes it into a directory name: /Users/me is -Users-me, for each spelling
    # of home (its links followed too, which a project directory is named by). One like -root is an
    # ordinary word, so it counts only after a slash
    for r in "$home" "$real"; do
      [ -n "$r" ] || continue
      name=$(LC_ALL=C tr -c 'A-Za-z0-9\n' - <<<"$r")
      case $r in /*/*) ;; *) name=/$name;; esac
      rules+="name"$'\t'"$name"$'\n'
    done
  done
  if common=$(git rev-parse --git-common-dir 2>/dev/null) && [ -n "$common" ] && common=$(cd "$common" 2>/dev/null && pwd -P); then
    root=${common%/*}
    for r in "$root" "${root#/private}"; do
      [ -n "$r" ] || continue
      rules+="root"$'\t'"$r/"$'\n'
      [ -z "${r%/*}" ] || rules+="beside"$'\t'"${r%/*}/"$'\n'
    done
  fi
  r=${TMPDIR:-/tmp}; r=${r%/}
  for r in "$r" /private/tmp /tmp /private/var/folders /var/folders; do [ -n "$r" ] && rules+="temp"$'\t'"$r/"$'\n'; done
  LC_ALL=C RULES=$rules MODE=$1 awk '
    function base(p) { sub(/\/+$/, "", p); sub(/^.*\//, "", p); return p }
    # t as a regular expression, each slash in it one or more
    function re(t,   o, i, c) {
      o = ""
      for (i = 1; i <= length(t); i++) {
        c = substr(t, i, 1)
        o = o (c == "/" ? "/+" : (index("\\.[](){}*+?|^$", c) ? "\\" c : c))
      }
      return o
    }
    # the length of the path s starts with: all of s when it is one path; to the closing quote when q
    # is one; else to the end of the word
    function len(s, q) {
      if (mode == "path") return length(s)
      if (q ~ /["\047`]/ && index(s, q)) return index(s, q) - 1
      return match(s, /[] \t"\047`),;<>}|]/) ? RSTART - 1 : length(s)
    }
    # what o ends with since the last space, quote, bracket, or one of , ; < > = | :
    function tail(o) {
      o = substr(o, length(o) > 300 ? length(o) - 299 : 1)
      return match(o, /[^] \t"\047`(),;<>{}=|:[]*$/) ? substr(o, RSTART) : ""
    }
    # does a path start after o? Not inside a word, unless it is a flag (-I/usr), nor, for t starting
    # with two slashes, after the colon of a URL
    function starts(o, t) {
      if (o ~ /:$/ && o !~ /file:$/ && substr(t, 1, 2) == "//") return 0
      return tail(o) == "" || o !~ /[A-Za-z0-9_.~\/-]$/ || tail(o) ~ /^-+[A-Za-z][A-Za-z0-9-]*$/
    }
    # home joined onto another path (/a/b//Users/me/x), which the rules for that path would split
    function joined(s,   out, a, n, p) {
      out = ""
      while (homes != "" && match(s, homes)) {
        p = RSTART; n = RLENGTH; a = substr(s, p + n, 1); out = out substr(s, 1, p - 1)
        out = out (a !~ /[A-Za-z0-9_-]/ && tail(out) != "" && tail(out) !~ /^-+[A-Za-z][A-Za-z0-9-]*$/ ? "/~" : substr(s, p, n))
        s = substr(s, p + n)
      }
      return out s
    }
    # each <from> in s, replaced as its kind says: home wherever it is, unless it is straight under /
    # (/root), and the rest only where a path starts, so that src/tmp/a stays
    function swap(s, kind, from,   r, out, skip, a, n, p) {
      r = re(from); out = ""
      while (match(s, r)) {
        p = RSTART; n = RLENGTH; a = substr(s, p + n, 1); out = out substr(s, 1, p - 1)
        if (kind == "home") skip = a ~ /[A-Za-z0-9_-]/ || (from !~ /^\/[^\/]+\// && !starts(out, substr(s, p, n)))
        else if (kind == "name") skip = a ~ /[A-Za-z0-9]/ || (from !~ /^\// && out ~ /[A-Za-z0-9]$/)
        else skip = !starts(out, substr(s, p, n))
        if (skip) out = out substr(s, p, n)
        else if (kind == "home") out = out "~"
        else if (kind == "name") out = out (from ~ /^\// ? "/~" : "~")
        else if (kind == "beside") out = out "../"
        else if (kind == "root") out = out (a ~ /[A-Za-z0-9_.@+~-]/ ? "" : "./")
        else { n = len(substr(s, p), ""); out = out base(substr(s, p, n)) }
        s = substr(s, p + n)
      }
      return out s
    }
    BEGIN {
      mode = ENVIRON["MODE"]; n = split(ENVIRON["RULES"], line, "\n")
      for (k = 1; k <= n; k++) if (t = index(line[k], "\t")) { kinds[++m] = substr(line[k], 1, t - 1); froms[m] = substr(line[k], t + 1) }
      for (k = 1; k <= m; k++) if (kinds[k] == "home" && froms[k] ~ /^\/[^\/]+\//) homes = homes (homes == "" ? "" : "|") re(froms[k])
    }
    {
      s = joined($0)
      # the longest first, so that a directory goes before the one it is in, and home before the same
      # directory as the one the repository is in; temporary ones last
      split("", used)
      for (j = 1; j <= m; j++) {
        best = 0
        for (k = 1; k <= m; k++) if (!(k in used)) {
          l = (kinds[k] == "temp" ? 0 : 100000) + length(froms[k]) - (kinds[k] == "beside")
          if (!best || l > bestl) { best = k; bestl = l }
        }
        used[best] = 1; s = swap(s, kinds[best], froms[best])
      }
      if (mode == "path" && s ~ /^\/./) s = base(s)
      if (mode == "words") {
        gsub(/file:\/\/+/, "file:/", s); out = ""
        while (match(s, /\/+[^\/ \t]/)) {
          p = RSTART; n = RLENGTH - 1; out = out substr(s, 1, p - 1)
          if (tail(out) !~ /\// && starts(out, substr(s, p, n))) {
            n = len(substr(s, p), substr(out, length(out), 1)); out = out base(substr(s, p, n))
          } else out = out substr(s, p, n)
          s = substr(s, p + n)
        }
        s = out s
      }
      print s
    }'
}
# shorten <mode> <text> [<more>]: sets clean to <text> as short gives it. Where that fails it dies,
# saying <more>, so that no comment is posted, or taken as already there, without its paths checked
shorten() {
  clean=; [ -n "$2" ] || return 0
  clean=$(short "$1" <<<"$2") && [ -n "$clean" ] ||
    die "could not shorten the local paths in what was to be posted; nothing posted${3:-}"
}
# comment N <body>: post it on issue N, and say so
comment() {
  shorten text "$2"
  if recorded "$1" "$clean"; then echo "already recorded on issue $1: $clean"; return; fi
  post "$1" "$clean"
}
# post N <body> [<more>]: post it on issue (or PR) N, its local paths shortened, and say so. Every
# comment goes through here. A failure says <more> after why
post() {
  shorten text "$2" "${3:-}"
  bounded "$GH" issue comment "$1" --body "$clean" >/dev/null || die "commenting on issue $1 failed: $(why)${3:-}"
  echo "commented on issue $1: $clean"
}
# latest N <test>: the latest comment on issue or PR N whose body passes the jq <test>, from an
# account GitHub marks OWNER, MEMBER or COLLABORATOR; an empty line when there is none
latest() {
  bounded "$GH" issue view "$1" --json comments -q "[.comments[]
    | select(.authorAssociation == \"OWNER\" or .authorAssociation == \"MEMBER\" or .authorAssociation == \"COLLABORATOR\")
    | .body | select($2)] | last // \"\""
}
# the tests that pick a Spec comment (it starts `Spec:`, or its first line is Spec) and a Decisions
# comment (its first line is Decisions, as decide writes it): "Specifically", "Spec looks fine"
# and "Decisions look fine" are none of them
is_spec='(split("\n")[0] | test("^Spec(:|[[:space:]]*$)"))'
is_decisions='(split("\n")[0] | test("^Decisions[[:space:]]*$"))'

# recorded N <body> [<more>]: is <body> already issue N's latest build-issue: comment, word for
# word? A failure to read says <more> after why
recorded() {
  local l
  l=$(latest "$1" 'startswith("build-issue:")') || die "could not read issue $1's comments: $(why)${3:-}"
  [ "$l" = "$2" ]
}
# full_tier <words>: do the owner's words say "full tier", in any case?
full_tier() { [[ $(tr '[:upper:]' '[:lower:]' <<<"$1") == *"full tier"* ]]; }
# merge_word <word> <owner's words>: sets mor from merge-on-ready or merge-on-ready-full-tier
merge_word() {
  case $1 in
    merge-on-ready) mor="; merge on ready";;
    merge-on-ready-full-tier)
      full_tier "$2" || usage "merge-on-ready-full-tier needs the owner's words to say \"full tier\", and '$2' does not"
      mor="; merge on ready, full tier too";;
    *) usage "the last word is merge-on-ready, merge-on-ready-full-tier or nothing, not '$1'";;
  esac
  [ -n "${2//[[:space:]]/}" ] || usage "merge on ready needs the owner's words, quoted; they are empty"
}
# spec_fp P: sets sfp, the first 12 hex digits of the sha256 of PR P's latest Spec comment as gh
# prints it
spec_fp() {
  command -v shasum >/dev/null || { echo "gate: shasum is not installed" >&2; exit 2; }
  latest "$1" "$is_spec" > "$tmpd/spec" || die "could not read PR $1's comments: $(why)"
  [ -n "$(tr -d '[:space:]' < "$tmpd/spec")" ] || die "PR $1 has no Spec comment from the owner; post the spec first"
  sfp=$(shasum -a 256 < "$tmpd/spec" | cut -c1-12)
}
# fingerprint N: sets fp, the first 12 hex digits of the sha256 of issue N's body as gh prints it,
# hashed byte for byte (a body's own trailing newlines count)
fingerprint() {
  command -v shasum >/dev/null || { echo "gate: shasum is not installed" >&2; exit 2; }
  bounded "$GH" issue view "$1" --json body -q .body > "$tmpd/body" || die "could not read issue $1's body: $(why)"
  fp=$(shasum -a 256 < "$tmpd/body" | cut -c1-12)
}
# group <P>:<N> ...: which PRs landed (MERGED, merge commit an ancestor of origin/<default
# branch>), printed in landing order with those that left; sets gp, gn, gc (PR, issue, merge
# commit, in landing order), last, and grp (the group's text, empty for one)
group() {
  local pair p n s st c i seen= seen_n=
  [ $# -ge 1 ] || usage "a group needs at least one <P>:<N>"
  [ $# -le 3 ] || usage "a group is at most three PRs, not $#"
  for pair in "$@"; do
    [[ $pair =~ ^[0-9]+:[0-9]+$ ]] || usage "each PR in a group is <P>:<N>, the PR and its issue, not '$pair'"
    [[ " $seen " == *" ${pair%%:*} "* ]] && usage "PR ${pair%%:*} is named twice in the group"
    [[ " $seen_n " == *" ${pair#*:} "* ]] && usage "issue ${pair#*:} is named twice in the group"
    seen+=" ${pair%%:*}" seen_n+=" ${pair#*:}"
  done
  default_branch
  fetch
  : > "$tmpd/landed"
  for pair in "$@"; do
    p=${pair%%:*} n=${pair#*:}
    s=$(bounded "$GH" pr view "$p" --json state,mergeCommit -q '.state + " " + (.mergeCommit.oid // "")') ||
      die "could not read PR $p: $(why)"
    st=${s%% *} c=${s#* }
    if [ "$st" = MERGED ] && [ -n "$c" ] && git merge-base --is-ancestor "$c" "origin/$db" 2>/dev/null; then
      # landing order: a commit has more commits behind it than each of its ancestors
      echo "$(git rev-list --count "$c") $p $n $c" >> "$tmpd/landed"
    elif [ "$st" = MERGED ]; then echo "left the group: PR #$p (issue #$n): MERGED as ${c:-no merge commit}, not on origin/$db"
    else echo "left the group: PR #$p (issue #$n): $st"; fi
  done
  [ -s "$tmpd/landed" ] || die "no PR in the group landed on origin/$db; nothing to record"
  gp=() gn=() gc=() grp=
  while read -r _ p n c; do gp+=("$p") gn+=("$n") gc+=("$c"); done < <(sort -n "$tmpd/landed")
  last=${gc[${#gc[@]}-1]}
  for i in "${!gc[@]}"; do
    echo "landed: PR #${gp[i]} (issue #${gn[i]}) as ${gc[i]}"
    grp+="${grp:+, }PR #${gp[i]} (issue #${gn[i]}) ${gc[i]}"
  done
  if [ ${#gc[@]} -gt 1 ]; then grp="group from ${gc[0]} through $last, in order: $grp"; echo "group: $grp"; else grp=; fi
}

# generated_paths <commit>: the paths the commit's CLAUDE.md or AGENTS.md marks *generated files*,
# one per line: the first backticked token of each ;-separated entry, trailing slashes dropped
generated_paths() {
  local f line
  for f in CLAUDE.md AGENTS.md; do
    line=$(git show "$1:$f" 2>/dev/null | grep -m1 '^- \*\*Generated files:\*\*')
    [ -z "$line" ] || break
  done
  [ -n "$line" ] || return 0
  awk '{
    n = split($0, part, ";")
    for (i = 1; i <= n; i++)
      if (match(part[i], /`[^`]+`/)) {
        p = substr(part[i], RSTART + 1, RLENGTH - 2)
        sub(/\/+$/, "", p)
        if (p != "") print p
      }
  }' <<<"$line"
}
# setting_text <commit> <label>: the text of the *<label>* setting's bullet in the commit's
# CLAUDE.md or AGENTS.md, its continuation lines joined into one line, without the label; empty
# when neither file has it
setting_text() {
  local f text
  for f in CLAUDE.md AGENTS.md; do
    text=$(git show "$1:$f" 2>/dev/null | awk -v name="$2" '
      index($0, "- **" name) == 1 &&
        (substr($0, length("- **" name) + 1, 1) == ":" || substr($0, length("- **" name) + 2, 1) == ":") {
        on = 1; sub(/^- \*\*[^*]+:?\*\*:?[ \t]*/, ""); printf "%s", $0; next }
      on && /^[ \t]/ { sub(/^[ \t]+/, ""); printf " %s", $0; next }
      on { exit }')
    [ -z "$text" ] || { printf '%s\n' "$text"; return 0; }
  done
}
# is_generated <path>: is it one of the generated paths, or under one?
is_generated() {
  local g
  while IFS= read -r g; do
    [ -n "$g" ] || continue
    [ "$1" = "$g" ] && return 0
    case $1 in "$g"/*) return 0;; esac
  done < "$tmpd/generated"
  return 1
}
# mask <file>: hide credentials in place: the password in a URL such as https://user:pass@host,
# and tokens with a known prefix (GitHub, GitLab, Slack, AWS, npm, Stripe live, Anthropic and
# OpenAI keys), keeping the prefix so the reader still knows what it was
mask() {
  sed -E \
    -e 's#([[:alpha:]][[:alnum:]+.-]*://)[^/@[:space:]]+@#\1***@#g' \
    -e 's#(github_pat_|gh[pousr]_)[A-Za-z0-9_]{20,}#\1***#g' \
    -e 's#(glpat-)[A-Za-z0-9_-]{20,}#\1***#g' \
    -e 's#(xox[abprs]-)[A-Za-z0-9-]{10,}#\1***#g' \
    -e 's#(AKIA)[A-Z0-9]{16}#\1***#g' \
    -e 's#(npm_)[A-Za-z0-9]{36}#\1***#g' \
    -e 's#((sk|rk)_live_)[A-Za-z0-9]{20,}#\1***#g' \
    -e 's#(^|[^A-Za-z0-9])(sk-(ant-|proj-)?)[A-Za-z0-9_-]{20,}#\1\2***#g' \
    "$1" > "$1.masked" &&
    mv "$1.masked" "$1" || die "could not mask credentials in $1"
}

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
  if [ "$E" = docs-only ]; then E="check not run (docs-only)"; else shorten words "$E"; E="check green $clean"; fi
  post "$N" "build-issue: ready in PR #$P at $H; $E"
  undo=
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
  echo "$m"
  ;;
merged)
  [ $# -eq 1 ] || [ $# -eq 2 ] || usage "merged needs a PR number, and its issue to record the merge on"
  confirm_merged "$1"
  [ $# -eq 2 ] && comment "$2" "build-issue: merged in PR #$1 as $m"
  echo "$m"
  ;;
approve)
  [ $# -eq 4 ] || [ $# -eq 5 ] || usage "approve needs N <label> <date> <owner's words> [merge-on-ready | merge-on-ready-full-tier]"
  N=$1 L=$2 D=$3 W=$4 mor=
  [ $# -eq 5 ] && merge_word "$5" "$W"
  fingerprint "$N"
  # making a label that exists fails, harmlessly; adding a missing one is what fails
  bounded "$GH" label create "$L" >/dev/null && echo "created the label $L"
  bounded "$GH" issue edit "$N" --add-label "$L" >/dev/null || die "could not add the label $L to issue $N: $(why)"
  echo "added the label $L to issue $N"
  comment "$N" "build-issue: approved by the owner on $D (\"$W\"); body $fp$mor"
  ;;
approval)
  [ $# -eq 1 ] || usage "approval needs an issue number"
  N=$1
  a=$(latest "$N" 'startswith("build-issue: approved")') || die "could not read issue $N's comments: $(why)"
  [ -n "$a" ] || die "issue $N has no approval comment; ask the owner to approve it as it reads now"
  re='; body ([0-9a-f]{12})(; merge on ready(, full tier too)?)?[[:space:]]*$'
  [[ $a =~ $re ]] || die "issue $N's latest approval comment names no body fingerprint; ask the owner to approve it as it reads now"
  afp=${BASH_REMATCH[1]} mor=${BASH_REMATCH[2]}
  fingerprint "$N"
  [ "$afp" = "$fp" ] ||
    die "issue $N's body changed since its approval (approved body $afp, now $fp), which voids it${mor:+ and its${mor#;}}; ask the owner to approve it as it reads now"
  echo "approval holds: issue $N's body is as approved (body $fp)$mor"
  ;;
claim)
  [ $# -eq 3 ] || usage "claim needs N <branch> <worktree>"
  shorten path "$3"; where=$clean
  bounded "$GH" issue edit "$1" --add-assignee @me >/dev/null || die "could not assign issue $1: $(why)"
  echo "assigned issue $1 to @me"
  comment "$1" "build-issue: building on $2 in $where"
  ;;
started)
  [ $# -eq 2 ] || [ $# -eq 3 ] || usage "started needs N <run> [<where>]"
  N=$1 R=$2
  [ $# -eq 3 ] || [[ $R =~ ^[A-Za-z0-9._-]+$ ]] ||
    usage "a command run's name becomes its log file name: letters, digits, '.', '_' and '-' only, not '$R'"
  sha=$(git rev-parse --verify -q HEAD 2>"$errf") || die "no HEAD here; run started from the build's git worktree: $(why)"
  default_branch
  [ "$(git rev-parse --abbrev-ref HEAD)" = "$db" ] && die "this worktree is on $db, the default branch; run started from the build's worktree"
  if [ $# -eq 3 ]; then where=$3
  else
    gd=$(git rev-parse --absolute-git-dir) && mkdir -p "$gd/relay" 2>"$errf" || die "could not make the log directory: $(why)"
    where="$gd/relay/$R-$(git rev-parse --short HEAD).log"
  fi
  shorten words "$where"
  post "$N" "build-issue: $R on $sha; output $clean"
  [ $# -eq 3 ] || echo "$where"
  ;;
decide)
  case $# in
    3|5) ;;
    4) [ "$4" = no-merge-on-ready ] ||
         usage "decide's fourth word is no-merge-on-ready, or give <owner's words> then a merge word, not '$4'";;
    *) usage "decide needs P <date> <answers> [<owner's words> merge-on-ready | merge-on-ready-full-tier | no-merge-on-ready]";;
  esac
  P=$1 D=$2 A=$3 mor= line=
  case $# in
    5) W=$4; merge_word "$5" "$W"
       spec_fp "$P"
       line="build-issue: approved by the owner on $D (\"$W\"); spec $sfp$mor";;
    4) line="build-issue: no merge on ready, by the owner on $D";;
    3) [ -n "$A" ] || usage "decide has nothing to record: no answers and no merge on ready"
       # an earlier merge on ready stands until the owner cancels it: its line is carried over as
       # it is, so its words, tier and spec fingerprint are the ones the owner gave
       d=$(latest "$P" "$is_decisions") || die "could not read PR $P's comments: $(why)"
       line=$(grep '^build-issue: approved by the owner on ' <<<"$d" | tail -1)
       if [ -n "$line" ]; then
         # say so when the line no longer holds; decisions refuses it either way
         old=$(sed -n 's/.*; spec \([0-9a-f]\{12\}\);.*/\1/p' <<<"$line") note=
         if latest "$P" "$is_spec" > "$tmpd/spec" && [ -n "$(tr -d '[:space:]' < "$tmpd/spec")" ]; then
           [ "$(shasum -a 256 < "$tmpd/spec" | cut -c1-12)" = "$old" ] || note=" (no longer holds: the Spec changed)"
         else note=" (no longer holds: no Spec comment)"; fi
         echo "carried over from the latest Decisions comment: $line$note"
       fi;;
  esac
  body=Decisions
  [ -n "$A" ] && body+=$'\n\n'"$A"
  [ -n "$line" ] && body+=$'\n\n'"$line"
  post "$P" "$body"
  ;;
decisions)
  [ $# -eq 1 ] || usage "decisions needs a PR number"
  P=$1
  d=$(latest "$P" "$is_decisions") || die "could not read PR $P's comments: $(why)"
  [ -n "$d" ] || die "PR $P has no Decisions comment from the owner; it waits for \"merge\""
  m=$(grep '^build-issue: approved by the owner on ' <<<"$d" | tail -1)
  re='\("(.*)"\); spec ([0-9a-f]{12}); merge on ready(, full tier too)?[[:space:]]*$'
  [[ $m =~ $re ]] || die "PR $P's latest Decisions comment records no merge on ready; it waits for \"merge\""
  W=${BASH_REMATCH[1]} dfp=${BASH_REMATCH[2]} ft=${BASH_REMATCH[3]}
  [ -z "$ft" ] || full_tier "$W" ||
    die "PR $P's Decisions comment records merge on ready, full tier too, but the owner's words ('$W') do not say \"full tier\"; it waits for \"merge\""
  spec_fp "$P"
  [ "$dfp" = "$sfp" ] ||
    die "PR $P's Spec changed since its Decisions comment (decided spec $dfp, now $sfp), which cancels its merge on ready; ask the owner again"
  echo "merge on ready holds: PR $P's Spec is as decided (spec $sfp); merge on ready$ft"
  ;;
pack)
  [ $# -ge 1 ] && [ $# -le 2 ] || usage "pack needs a PR number and, at most, the last reviewed head"
  P=$1 last= rebased=
  default_branch
  fetch
  base=$(git merge-base HEAD "origin/$db") || die "HEAD and origin/$db share no commit; nothing written"
  head=$(git rev-parse HEAD 2>"$errf") || die "could not read HEAD: $(why)"
  if [ $# -eq 2 ]; then
    last=$(git rev-parse --verify -q --end-of-options "$2^{commit}") ||
      die "the last head '$2' does not resolve to a commit; nothing written"
  fi
  git diff --numstat --no-ext-diff --no-renames "$base" "$head" > "$tmpd/numstat" 2>"$errf" ||
    die "could not diff $base..$head: $(why)"
  generated_paths "$head" > "$tmpd/generated"
  check=$(setting_text "$head" Check)
  lf=0 la=0 ld=0 gf=0 ga=0 gd=0 list=
  while IFS=$'\t' read -r a d p; do
    [ "$a" != - ] || { a=0; d=0; }
    if is_generated "$p"; then
      gf=$((gf + 1)) ga=$((ga + a)) gd=$((gd + d)); mark=" (generated)"
    else
      lf=$((lf + 1)) la=$((la + a)) ld=$((ld + d)); mark=
    fi
    list+="+$a -$d $p$mark"$'\n'
  done < "$tmpd/numstat"
  if [ $((la + ld)) -le 300 ]; then tier=light; else tier=full; fi
  rules=
  for f in CLAUDE.md AGENTS.md CODING_STANDARDS.md CONTRIBUTING.md GLOSSARY.md; do
    git cat-file -e "$head:$f" 2>/dev/null && rules+="${rules:+, }$f"
  done
  dirty=$(git status --porcelain)
  mkdir "$tmpd/pack"
  git diff --function-context --no-ext-diff "$base" "$head" > "$tmpd/pack/diff.patch" 2>"$errf" ||
    die "could not write the diff $base..$head: $(why)"
  mask "$tmpd/pack/diff.patch"
  if [ -n "$last" ]; then
    git diff --function-context --no-ext-diff "$last" "$head" > "$tmpd/pack/delta.patch" 2>"$errf" ||
      die "could not write the delta $last..$head: $(why)"
    mask "$tmpd/pack/delta.patch"
    git merge-base --is-ancestor "$last" "$head" || rebased=1
  fi
  {
    echo "# Review pack: PR #$P"
    echo
    echo "Pinned commits: read these files instead of the worktree's history."
    echo "base: $base"
    echo "head: $head"
    [ -z "$last" ] || echo "last reviewed: $last"
    echo
    echo "hand-written: $lf files, +$la -$ld"
    echo "generated: $gf files, +$ga -$gd"
    echo "tier by size: $tier (about 300 lines or fewer is light; the project's review tiers setting decides)"
    [ -z "$check" ] || printf 'check: %s\n' "$check"
    echo
    echo "files changed:"
    printf '%s' "$list"
    [ -z "$rules" ] || echo "rule files: $rules"
    echo "diff.patch: $base..$head, function context"
    [ -z "$last" ] || echo "delta.patch: $last..$head, function context"
    [ -z "$rebased" ] || echo "note: the branch was rebased since the last review, so delta.patch also shows the new base's changes"
    [ -z "$dirty" ] || echo "note: the worktree has uncommitted changes, which are not in this pack"
  } > "$tmpd/pack/README.md"
  mask "$tmpd/pack/README.md"
  packd=$(mktemp -d "${TMPDIR:-/tmp}/relay-pack.XXXXXX") || die "cannot make a temporary directory"
  mv "$tmpd/pack"/* "$packd"/ || { rm -rf "$packd"; die "could not move the pack into place"; }
  echo "$packd"
  ;;
landed)
  group "$@"
  echo "$last"
  ;;
record)
  [ $# -ge 2 ] || usage "record needs <form> <last commit> [<form args>] <P>:<N> ..."
  F=$1 L=$2; shift 2
  case $F in
    green) na=2 want="<record> <log>";;
    already-checked) na=3 want="<record> <log> <checked head>";;
    red) na=3 want="<what> <log> <first red, or ->";;
    superseding) na=4 want="<green commit> <record> <log> <red commit>";;
    not-run) na=1 want="<why>";;
    docs-only) na=0 want=;;
    *) usage "record's form is green, already-checked, red, superseding, not-run or docs-only, not '$F'";;
  esac
  full_sha "$L" "<last commit>"
  [ $# -gt "$na" ] || usage "record $F needs <last commit>${want:+ $want}, then the group's <P>:<N> ..."
  case $F in
    green) shorten path "$1"; rec=$clean; shorten path "$2"; log=$clean
      res="main at $L checks ok (record $rec, log $log)";;
    already-checked)
      full_sha "$3" "<checked head>"
      shorten path "$1"; rec=$clean; shorten path "$2"; log=$clean
      res="main at $L checks ok (record $rec, log $log), tree already checked"
      [ "$3" = "$L" ] || res+=" (same tree as $3)";;
    red)
      shorten path "$2"; log=$clean
      if [ "$3" = - ]; then res="main at $L checks fails — $1 (log $log)"
      else full_sha "$3" "<first red>"; res="main at $L checks fails at $3 — $1 (log $log)"; fi;;
    superseding)
      full_sha "$1" "<green commit>"; full_sha "$4" "<red commit>"
      green=$1 red=$4; shorten path "$2"; rec=$clean; shorten path "$3"; log=$clean
      res="main at $1 checks ok (record $rec, log $log), superseding the red at $4";;
    not-run) res="main check at $L not run ($1); group unchecked";;
    docs-only) res="docs-only group at $L, no main check";;
  esac
  shift "$na"
  group "$@"
  [ "$last" = "$L" ] || die "the group's last landed merge is $last, not $L; nothing recorded"
  if [ "$F" = superseding ]; then
    git merge-base --is-ancestor "$red" "$green" 2>/dev/null ||
      die "the green commit $green does not contain the red $red; nothing recorded"
  fi
  posted=
  for i in "${!gc[@]}"; do
    c="build-issue: merged in PR #${gp[i]} as ${gc[i]}; $res"
    [ -n "$grp" ] && c+="; $grp; ${gc[i]} is this issue's merge"
    shorten text "$c" "${posted:+; already recorded on $posted}"; c=$clean
    if recorded "${gn[i]}" "$c" "${posted:+; already recorded on $posted}"; then echo "already recorded on issue ${gn[i]}: $c"
    else post "${gn[i]}" "$c" "${posted:+; already recorded on $posted}"; fi
    posted+="${posted:+, }issue ${gn[i]}"
  done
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
