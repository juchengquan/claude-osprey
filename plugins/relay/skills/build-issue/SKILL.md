---
name: build-issue
description: "Build an approved GitHub issue into a merge-ready PR, and merge it on the owner's word, given then or with the approval — who builds it (this session or a background agent), its worktree, the builder's brief, review, the gate before ready, the merge, clean-up, deploy on request. Use when the owner tells you to build an issue or to act on a PR built this way: \"approved\" / \"go ahead with #N\", \"run #N\" / \"build #N\", \"build and merge #N\", \"run #A and #B in parallel\", \"merge #N\", \"#N merged\", \"rebase the stack\", \"deploy and check\", or asks where builds stand (\"where is #N?\", \"what's in flight?\"). Questions about an issue itself (triage, \"is it clear?\", \"look at #N\") are answered without it."
---

# Build an issue

The owner approves an issue; it comes back as a PR that is ready to merge as it stands, and it is
merged when the owner says so. Three things are the owner's alone: approving what is built, saying
"merge" (after the ready report, or with the approval), and every deploy. This session is the
orchestrator: it hands the work to builders and a reviewer, checks what comes back, reports, and
merges on the owner's word. Builders and reviewers never merge. Everything here serves one promise: what reaches the owner as "ready" has passed the
whole gate, review included, on exactly the head commit that will merge.

The files beside this one are part of the skill; `<skill dir>` below is the directory this file was
loaded from.

| The owner says | Do |
| :- | :- |
| "approved", "go ahead with #N", "run #N", "build #N", "run #A and #B in parallel" | Sections 0–6 below |
| "build and merge #N", "run #N and merge when ready" | Sections 0–6, approving the merge too (section 1); it merges at the gate's end only as section 5, item 6 allows |
| "merge #N", "merge it" | Section 0, then [merge.md](merge.md) |
| "#N merged" (the owner merged it), "rebase the stack", "check the merge conflicts" | Section 0, then [after-merge.md](after-merge.md) |
| "deploy and check" | Section 0, then [deploy.md](deploy.md) |
| "where is #N?", "what's in flight?" | [status.md](status.md) |

In everything the owner reads, name an issue or PR by its title and number ("#23 Format the cart
total"), never by a bare number.

## 0. Before anything

**The GitHub CLI.** `gh` below means the GitHub CLI: run `gh`, and where it is not installed, the
same CLI installed as `gh-cli`. If neither runs, or it is not signed in, tell the owner and stop.

**The project's settings.** Read the `## Building issues` section of the project's `CLAUDE.md`, or
of `AGENTS.md` where `CLAUDE.md` has none. If both have one, follow `CLAUDE.md` and tell the owner
they differ. The section supplies every project-specific value this skill names as a *setting*.
Read [settings.md](settings.md) when the section is missing, or a setting this work needs is missing
or unclear: draft the section from what the repository shows, show it to the owner to paste in,
name each value you assumed, and wait for their answer before building. The settings are the
owner's to write; leave the files that hold them untouched.

## 1. Approval and claim

The issue is the record of the build; no other state is kept. Before any work, read
`gh issue view N --comments`.

**Approval.** The owner's word to build it, in this conversation, approves the issue as it reads
now. Record it, unless the `file-issue` skill just did:

```sh
fp=$(gh issue view N --json body -q .body | shasum -a 256 | cut -c1-12)
gh label create <approval label> 2>/dev/null     # once per repository; the *approval label* setting,
gh issue edit N --add-label <approval label>     # default ready-for-agent
gh issue comment N --body "build-issue: approved by the owner on <date> (\"<their words>\"); body $fp"
```

When the owner's word approves the merge too ("build and merge #N"), the comment ends
`; merge on ready`. That is the owner's "merge" given in advance, for this body only; it never
covers a deploy.

A build that starts without the owner's word in this conversation (taking over a build, or "build
the approved ones") rests on the latest approval comment, its `merge on ready` included: its
fingerprint must match the body's now. If the body changed since (which voids both), or there is no
approval, show the owner the issue as it reads and ask for approval; build nothing until they give
it. After approval the body is never edited; decisions
taken later go on the issue as comments.

**Claim.** A build is under way when a comment beginning `build-issue:` says so
and no later one says it stopped, was readied or merged.
- Assigned to someone other than the owner: it is theirs. Say so, and stop.
- Under way on the owner's claim: another session may hold it, or one may have died. Tell the owner
  what the comment says and stop, unless the owner has said to take it over; then carry on in the
  worktree, branch and PR it names, and comment that this session took it over. Resume from the
  last `build-issue:` comment rather than restarting its stage: where it names a run's output
  (below), a finished green one on the PR's current head is used, not rerun; a finished red one is a
  failed check (section 6); an unfinished or missing one is rerun. Tell the owner which.

Otherwise claim it: `gh issue edit N --add-assignee @me`, and a comment
`build-issue: building on <branch> in <worktree>`. Comment again, one line beginning `build-issue:`,
at each change of stage: stopped (and what it needs), ready (with the PR and its head commit),
failed, merged. A decision the
owner makes on open forks goes on the issue too.

**Long runs.** Before each long run starts (a *check* run, a review round), comment where its
output will be: `build-issue: <run> on <head sha>; output <where>`. For a command, `<where>` is a log under the worktree's git directory, which outlives the session and
is never committed: `$(git rev-parse --absolute-git-dir)/relay/<run>-<short sha>.log`, its
directory made first (`mkdir -p`), and written as `{ <command>; echo "exit $?"; } > <log> 2>&1`, so
a log without a last `exit` line is unfinished.
A builder resumed for the final check is told that path. For a review round, `<where>` is the PR's
findings comment for that head (`Reviewed at <sha>`, section 5); none yet means unfinished.

## 2. Who builds it

Which agent builds is the orchestrator's call. **This session** may build it when it is light:
- one area, a handful of files, no migration, nothing in the *must change together* or
  *heavy areas* settings;
- anything the owner is waiting on in the conversation.

**A background agent** builds it when:
- the owner asks for parallel work ("run #A and #B in parallel": one agent each);
- it spans a *must change together* setting, a *heavy area*, a migration, or a large
  generated-file change;
- it will run long and the owner wants the conversation free meanwhile.

Start it in the background and hand the conversation back to the owner, saying what it is building
and where. Where this agent cannot start background agents, this session builds each issue in turn
and says so.

**An issue with open forks** (its text says "to decide", or investigation could change the plan) is
built in two phases: the builder investigates and STOPS with a report and the forks, each with a
recommendation; the owner decides (ask at most four questions at once); the decisions are recorded
as a comment on the issue; then the build goes on.

**An issue that needs what the hard rules do not allow** (a new call to a live service, a new
command against live state) is built rules first, in two phases: the builder investigates against a
private copy, never the live one, and STOPS with the exact calls it needs; this session opens a
docs-only PR amending the *hard rules* setting with them; the owner merges it; then the build goes
on under the amended rules.

**When light turns out heavy** (the fix reaches a migration, the schema, a *heavy area*, or something
the *must change together* setting pairs with it), stop and hand it to an agent, telling the owner
what was found.

Two issues can run in parallel when they touch different files: before starting a second builder,
compare the files each will touch, and the files of every open PR (`gh pr diff P --name-only`). A
sweeping rename or move runs alone, or as a pure-rename commit first so a later rebase stays
mechanical. At most the *max parallel builds* setting run at once (default 2), builders and
reviewers counted per build. A build holds its slot until its gate check on its own head is green,
or until it stops, fails or merges; a further approved issue waits its turn, and the owner is told.

**An issue too big for one PR** is not split on the fly: propose breaking it into tickets (the
`to-tickets` skill, then `implement-spec` to build them, where installed), or else put the split to
the owner as a fork.

## 3. The worktree

Build outside every *protected path* setting: those are trees something live runs from, moved only
by the deploy, never pulled or fast-forwarded by hand. Each build gets a worktree BESIDE the
repository:

```sh
git fetch -q origin
git worktree add -q -b <type>/<slug> ../<repo>-<short> origin/<default branch>
cd ../<repo>-<short>
```

then run the *worktree setup* setting there. `<type>` comes from the *branch prefixes* setting
(default: `feat`, `fix`, `refactor`, `docs`, `chore`).

## 4. The brief

[brief.md](brief.md) is the builder's whole practice. A background builder is told to read
`<skill dir>/brief.md` by its absolute path, and given only what is particular to this build:
- the issue number, the worktree path and the branch;
- decisions already made, with a link to the issue comment that records them;
- the *hard rules* setting, verbatim, and the *guarded files* setting;
- what a parallel builder is touching, so it keeps clear.

Where the builder cannot read files outside its worktree, paste brief.md's text in place of the path.
When this session builds, it follows brief.md itself.

## 5. The gate, before "ready"

1. **Review, by tier.** Each build is **light** or **full**, set when it starts and raised to full
   when its review finds a must-fix finding this session cannot fix itself (a *small* one is a few
   lines in one place with no new test; see below). The *review tiers* setting says what is light; by default, a
   change in one area of about 300 lines or fewer that reaches no hard rule, *heavy area*, stored
   data or security. **Light:** one focused review round; this session fixes its nits and small
   must-fix findings itself and checks them with the *quick check*, without another round. **Full:** up to two rounds, then the owner. A trivial PR (no new file, about 100 lines or fewer, no decision the issue had not made)
   that a builder agent built may skip review, unless the *review tiers* setting rules it out. The reviewer is a SEPARATE agent, told to read `<skill dir>/review.md` and given the
   PR number, the issue number, the worktree, and the *review extras* setting, and on a re-review the last
   reviewed head (below); never the builder's account of the work. Where the `code-review` skill is installed AND the repository is set up for
   it (its `## Agent skills` block exists), it can run beside review.md.

   **Second reviewer.** A full build gets two reviewers when the *second reviewer* setting's
   condition holds; by default, more than 400 changed lines (additions plus deletions) or more
   than 10 files changed. Count the threshold with `git diff --numstat origin/<default branch>...HEAD`
   over paths not under the *generated files* setting: sum the first two columns for changed lines
   (a `-` for a binary file counts as 0) and count those paths as files changed (a binary file still
   counts). The threshold is measured once when review starts, on the head as
   first pushed; while that build is over the threshold, every round uses two reviewers on the
   same head. The orchestrator starts the two reviewer agents in parallel. Both are told to read
   `review.md` (or a copy of it) and given the same inputs — the PR, the issue, the worktree, the
   *review extras* setting and, on a re-review, the last reviewed head — never the builder's account.
   Reviewer A reads `review.md` as it is. Reviewer B is also told: "A second reviewer is reading
   this diff in parallel for correctness against the issue. Check what it is not briefed to: the
   tests against the acceptance criteria, the data flow from source to what is shown, hard rules
   and documented standards, and anything fragile under review (error paths, state). Report each
   finding with evidence as review.md asks; do not report style or naming." Neither sees the
   other's report. The orchestrator reads both reports, confirms each finding has its evidence,
   drops duplicates (where the two mark one finding differently, it is must fix), posts the
   confirmed findings on the PR as one round, and handles them as every round does (below). Both reviewers' reports together count as one round for the two-round cap.

   Each round: post the findings on the PR (`gh pr comment P --body-file -`), the comment starting
   `Reviewed at <full sha>`: that commit is the round's reviewed head, and the next round is given
   it. The reviewer marks each finding **must fix** or **nit** (review.md). A finding that is a
   decision (behaviour the issue does not define) goes to the owner at once; neither this session
   nor the builder settles it. Nits, and *small* must-fix findings (a few lines in one place, no new
   test), this session fixes itself in either tier; nits never start another round. The rest go to
   whoever built it, and this session commits its own fixes first, never while the builder is
   working on the branch. Once the round's fixes pass the *quick check* setting (the *check* where
   there is none) and are pushed:
   - **A full build's round found a must-fix finding:** the reviewer — or both reviewers in parallel, where the
     second reviewer applies — reviews the new head, given the last reviewed head: the earlier
     findings and what changed since, not the whole PR again.
   - **Nothing or only nits were found, or the build is light** (its one round is done): the
     review is clean. The head carrying this session's fixes is the **clean head**: the *check*
     and the merge rest on it, in either tier; the ready report lists those fix
     commits under **Checked**.

   When a full build's second round finds a must-fix finding, tell the owner before a third round,
   whoever fixes it and whether or not it is fixed yet; they decide whether it goes on (section 6).
2. **Up to date.** A head that passed item 3 merges as it stands; a default branch that has moved
   since is not a reason to rebase or re-run — two PRs that each pass alone but clash together are
   caught by the *check* on the default branch after each group of merges
   ([after-merge.md](after-merge.md) section 2). Rebase onto `origin/<default branch>`, under after-merge.md section 3's rules, and
   push with `--force-with-lease`, only when GitHub reports a conflict (`mergeable` reads
   `CONFLICTING`, or `mergeStateStatus` reads `DIRTY`, or `BEHIND` where the base must be up to date;
   `BLOCKED`, `UNSTABLE` or `DRAFT` is no conflict, and a rebase does not clear it), or when its new
   commits touch a file the PR touches or a shared test seam (the project's *check* runner, its
   heavy-run queue, shared fixtures, test helpers, config). From the worktree, `<skill dir>/gate.sh uptodate P [seam ...]`, naming the
   seams, answers it: exit 3 prints why to rebase; exit 0 is no rebase; exit 1 is a failure to
   find out (GitHub or git did not answer, or the worktree is not the PR's head), never a reason to
   rebase: fix what it names and ask again.

   After either rebase, item 3 confirms the check on the new head again.
3. **Confirm the check on the pushed head.** The *check* setting and every *extra test* setting
   must have passed on exactly this head. A builder's "passes" is a claim until you have
   confirmed it; run the tests the diff reaches either way.

   - **The project records one green run per commit, and a record names this head:** read it; green
     is the evidence. A red record is a failed check on the pushed head (section 6); an unreadable
     one is treated as absent.
   - **It records runs, and none names this head:** the builder's final run comes after the
     review, so resume whoever built it for that one run (it is new work only where the review
     changed the tree); when this session built the PR, run it here.
   - **It records nothing:** run the *check* yourself, once.
   - **The PR is docs-only** (the exemption below): no run is needed; say so.

   Carry what you saw into the ready comment (item 5).

   When the default branch moves during this run or after it, item 2 decides whether the head is
   rebased and re-checked; when it is not, the green run on this head is the evidence for the merge.
   GitHub's `CLEAN` means only that the texts do not conflict.

   **A docs-only PR** (every changed file is Markdown, `.md`) needs no check run, unless the
   project's *check* itself checks Markdown (a lint, a link check); then it runs as usual. It is
   still reviewed by its tier.
4. **CI.** When `gh pr checks N` lists checks, wait on `gh pr checks N --watch` for at most the
   *CI wait* setting (default 30 minutes). A failing check is a failed check (section 6); "no checks
   reported" means there is no CI to wait for.
5. `<skill dir>/gate.sh ready P N <head commit> "<where>"` confirms the PR's head is the commit
   checked, marks it ready, waits until it reads `MERGEABLE` and `CLEAN` (putting it back to draft
   when it does not), and comments `build-issue: ready in PR #P at <head commit>; check green <where>`
   on the issue: the merge is pinned to that commit, and `<where>` names the evidence from item 3
   (a log or record path, or `run by this session`). For a docs-only PR, which item 3 exempts from a
   run, `<where>` is `docs-only`, and the comment says `check not run (docs-only)`.
6. **Report** to the owner under these headings, in this order:
   - **What it does**
   - **Checked**: each check, who ran it, and its evidence; the review rounds and what each found
   - **Size:** +A −D lines, N files (from `gh pr view P --json additions,deletions,changedFiles`);
     when two reviewers ran, also `Review: two reviewers in parallel (light/full, round N)`, N being
     the last round reviewed (or `rounds 1–2` when more than one round ran with two reviewers)
   - **Decisions to confirm**: what the builder chose that the issue did not say. The owner answers
     these before "merge"; an answer that changes one sends the PR back to be rebuilt and gated.
   - **Look at yourself**: only when the PR reaches a *heavy area*, a migration, live data, or a
     *must change together* area: the one thing worth the owner's own eyes, and where it is
   - **You'll notice live**
   - **Merge order**: only when two open PRs touch the same files: which first, and why
     (`git merge-tree --write-tree --name-only origin/<a> origin/<b>`)

   End by saying the PR merges when the owner says "merge", unless it merged on ready (below).

   **Merge on ready.** When the issue's latest approval comment ends `merge on ready` and its
   fingerprint matches the body now, the PR merges without waiting if all of these hold: it ended
   the gate light, and was reviewed (a trivial PR that skipped review waits for "merge"); every item
   above has its evidence; it has nothing under **Decisions to confirm**
   and no **Look at yourself**; and its head is still the ready comment's commit. Merge it as
   [merge.md](merge.md) section 2 does, follow [after-merge.md](after-merge.md) with that merge as a
   group of its own, then send the
   report with the line `Merged on your word with the approval ("<their words>") as <merge commit>`.
   Otherwise it waits for "merge" as usual, and the report says which condition failed. No deploy
   follows either way.

The gate is done when every item above has its evidence, on the head commit that will merge.

## 6. When it goes wrong

The PR stays a draft through all of these, and the worktree is kept.
- **A check fails on the pushed head** (the *check*, an *extra test*, or CI): the builder fixes it.
  After two fix rounds that still fail, stop and report.
- **A flaky suite fails one of its runs:** re-run all of its runs once. If any fails again, it is a
  failure. A flake is never explained away into "ready".
- **The builder stalls, or stops without a PR:** read its report and the worktree. If what is left is
  light, this session finishes it; otherwise report to the owner what it learned.
- **Review not clean after two rounds** (the second round found a must-fix finding, fixed or not): report each of the second round's must-fix findings and whether it is fixed, with the reviewer's evidence, the
  answer of whoever fixed it, and what each round tried.

A report of a stop uses the headings **What happened**, **Evidence**, **What it needs from you**,
and **Where it is** (worktree, branch, PR), and goes on the issue as a `build-issue:` comment too.

After a stop or a failure, offer the owner a retro on the session (the `retro` skill, where
installed): each finding becomes a fix to this skill.
