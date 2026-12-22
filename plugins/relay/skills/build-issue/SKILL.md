---
name: build-issue
description: "Build an approved GitHub issue into a merge-ready PR, and merge it on the owner's word, given then or with the approval — who builds it (this session or a background agent), its worktree, the builder's brief, review, the gate before ready, the merge, clean-up, deploy on request. Use when the owner tells you to build an issue or to act on a PR built this way: \"approved\" / \"go ahead with #N\", \"run #N\" / \"build #N\", \"build and merge #N\", \"run #A and #B in parallel\", \"merge #N\", \"#N merged\", \"rebase the stack\", \"deploy and check\", asks for a change as a PR with no issue, or asks where builds stand (\"where is #N?\", \"what's in flight?\"). Questions about an issue itself (triage, \"is it clear?\", \"look at #N\") are answered without it."
---

# Build an issue

The owner approves an issue; it comes back as a PR ready to merge as it stands, and merges when the
owner says so. Three things are the owner's alone: approving what is built, saying "merge" (after
the ready report, or with the approval), and every deploy. One PR starts without that approval: the
fix for a red found at a deploy ([main-check.md](main-check.md) section 4), which still merges only
on their word. This session is the orchestrator: it hands the work to builders and a reviewer,
checks what comes back, reports, and merges on the owner's word; builders and reviewers never merge.
The promise: what reaches the owner as "ready" has passed the whole gate, review included, on
exactly the head commit that will merge.

The files beside this one are part of the skill; `<skill dir>` below is the directory this file was
loaded from.

| The owner says | Do |
| :- | :- |
| "approved", "go ahead with #N", "run #N", "build #N", "run #A and #B in parallel" | Sections 0–6 below |
| "build and merge #N", "run #N and merge when ready", "build and merge #N, full tier too" | Sections 0–6, approving the merge too (section 1); it merges at the gate's end only as [merge.md](merge.md) **Merge on ready** allows |
| A change asked for as a PR, with no issue ("open a PR that …", "do this as a PR") | Section 0, then [spec.md](spec.md) |
| "merge #N", "merge it" | Section 0, then [merge.md](merge.md) |
| "#N merged" (the owner merged it), "rebase the stack", "check the merge conflicts" | Section 0, then [after-merge.md](after-merge.md) |
| "deploy and check" | Section 0, then [deploy.md](deploy.md) |
| "where is #N?", "what's in flight?" | [status.md](status.md) |

In everything the owner reads, name an issue or PR by its title and number ("#23 Format the cart
total"), never by a bare number.

## 0. Before anything

**The GitHub CLI.** `gh` below means the GitHub CLI: `gh`, or where it is not installed, the same
CLI installed as `gh-cli`. If neither runs, or it is not signed in, tell the owner and stop.

**The project's settings.** Read the `## Building issues` section of the project's `CLAUDE.md`, or
of `AGENTS.md` where `CLAUDE.md` has none. If both have one, follow `CLAUDE.md` and tell the owner
they differ. The section supplies every value this skill names as a *setting*. The settings are the
owner's to write; leave the files that hold them untouched. When the section is missing, or a
setting this work needs is missing or unclear, read [settings.md](settings.md) and draft the section
for the owner as it says; build nothing until they answer.

## 1. Approval and claim

The issue is the record of the build; no other state is kept. Before any work, read
`gh issue view N --comments`.

**Approval.** The owner's word to build it, in this conversation, approves the issue as it reads
now. Record it, unless the `file-issue` skill just did, with
`<skill dir>/gate.sh approve N <approval label> <date> "<their words>"` (the *approval label*
setting, default ready-for-agent): it labels the issue and comments the approval, quoting the owner,
with the body's fingerprint. When the owner's word approves the merge too ("build and merge #N"),
add `merge-on-ready`: the owner's "merge" given in advance, for this body only; it never covers a
deploy. It covers a build that ends the gate full only when the owner's words say so ("build and
merge #N, full tier too"): add `merge-on-ready-full-tier` instead. After approval the body is never
edited: decisions taken later go on the issue as comments, and an edited body needs approving again.

**New scope.** More asked for while a PR is in flight is a new request, built as its own PR: stacked
on the PR in flight where it depends on it (its worktree cut from that PR's branch and its PR based
on it; [after-merge.md](after-merge.md) section 3 rebases it when that one merges), else from the
default branch. It goes in the PR in flight only when the owner's words say "this PR" or "same PR";
it is then a decision taken later, recorded as above. Either way, tell the owner which you are doing.

A build that starts without the owner's word in this conversation (taking over a build, or "build
the approved ones") reads [resume.md](resume.md) **Approval** first.

**Claim.** A build is under way when a comment beginning `build-issue:` says so and no later one
says it stopped, was readied or merged.
- Assigned to someone other than the owner: it is theirs. Say so, and stop.
- Under way on the owner's claim: another session may hold it, or one may have died. Tell the owner
  what the comment says and stop; when the owner has said to take it over, follow
  [resume.md](resume.md) **Taking over**.

Otherwise claim it: `<skill dir>/gate.sh claim N <branch> <worktree>` assigns it to you and comments
that it is building there. Comment again, one line beginning `build-issue:`, at each change of
stage: stopped (and what it needs), ready (with the PR and its head commit), failed, merged.

**Long runs.** Before each long run starts (a *check* run, a review round), run
`<skill dir>/gate.sh started N <run> [<where>]` from the worktree: it comments the run, the head and
where its output goes. For a command, leave out `<where>`: `<run>` is one word (`check`), and it
prints the log to write, under the worktree's git directory, which outlives the session and is never
committed. Write it as `{ <command>; echo "exit $?"; } > <log> 2>&1`, so a log without a last `exit`
line is unfinished. A builder resumed for the final check is told that path. For a review round,
`<where>` is the PR's findings comment for that head (`Reviewed at <sha>`, section 5); none yet
means unfinished.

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

**When light turns out heavy** (the fix reaches a migration, the schema, a *heavy area*, or something
the *must change together* setting pairs with it), stop and hand it to an agent, telling the owner
what was found.

**Before building an issue with open forks** (its text says "to decide", or investigation could
change the plan), **one that needs what the hard rules do not allow, or one too big for one PR**,
read [phases.md](phases.md): it is built in two phases, or split.

**Parallel builds.** Two issues can run in parallel when they touch different files: before starting
a second builder, compare the files each will touch, and the files of every open PR
(`gh pr diff P --name-only`). A sweeping rename or move runs alone, or as a pure-rename commit first
so a later rebase stays mechanical. At most the *max parallel builds* setting run at once
(default 2), builders and reviewers counted per build. A build holds its slot until its gate check
on its own head is green, or until it stops, fails or merges; a further approved issue waits its
turn, and the owner is told.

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

Where the builder cannot read files outside its worktree, paste brief.md's text in place of the path,
with review.md's **Look for** list. When this session builds, it follows brief.md itself.

**When a builder or reviewer reports**, match its report against every request sent to it since it
started, the brief and each later message: resend at once each one it does not handle. A message
counts as delivered only once a report handles it.

## 5. The gate, before "ready"

1. **Review, by tier.** Each build is **light** or **full**, set when it starts by the *review tiers*
   setting (default: light is a change in one area of about 300 lines or fewer that reaches no hard
   rule, *heavy area*, stored data or security). Size counts hand-written lines: `git diff --numstat`
   over paths not under the *generated files* setting, as [second-reviewer.md](second-reviewer.md)
   **Counting** does. A generated file changes only through its command, and a large generated
   change is background work (section 2) whatever the tier. It is raised to full when its review
   finds a must-fix finding this session cannot fix itself. **Light:** one focused review round.
   **Full:** up to two rounds, then the owner. A trivial PR (no new file, about 100 lines or fewer,
   no decision the issue had not made) that a builder agent built may skip review, unless the
   *review tiers* setting rules it out.

   The reviewer is a SEPARATE agent, told to read `<skill dir>/review.md` and given the PR number,
   the issue number, the worktree, the *review extras* setting and, on a re-review, the last
   reviewed head; never the builder's account of the work. Where the `code-review` skill is
   installed AND the repository is set up for it (its `## Agent skills` block exists), it can run
   beside review.md.

   Before it starts, write the review pack from the worktree (`<skill dir>/gate.sh pack P [last
   head]`) and give the reviewer the folder it prints: README.md first, then diff.patch, and
   delta.patch on a re-review. A review extra that needs no judgement of the code (settings.md
   **Review extras**) starts as its own agent in the same message as the reviewer, not after it;
   the reviewer is told which extras it runs and leaves them out.

   Record each reviewer's agent id, one `<part> <id>` line (1 for the reviewer, 2 for the second)
   in `$(git rev-parse --git-dir)/relay-reviewers`, so a compacted session still has it. On a
   re-review, resume the reviewer with SendMessage, giving the new head and the new pack folder
   (its delta.patch): it checks its earlier findings first, then reviews the delta. When the
   resume fails, start a fresh reviewer on review.md and the pack instead, and replace its line
   with the new id.

   **Second reviewer.** A full build gets two reviewers when the *second reviewer* setting's
   condition holds; by default, more than 400 changed lines or more than 10 files changed, measured
   once when review starts, on the head as first pushed. Read [second-reviewer.md](second-reviewer.md)
   then: it says how to count, and how each round runs with two reviewers.

   Each round: post the findings on the PR (`gh pr comment P --body-file -`), the comment starting
   `Reviewed at <full sha>`: that commit is the round's reviewed head, and the next round is given
   it. The reviewer marks each finding **must fix**, **nit (fails safe)** or **nit**.
   - A finding that is a decision (behaviour the issue does not define) goes to the owner at once;
     neither this session nor the builder settles it.
   - Nits and *small* must-fix findings (a few lines in one place, no new test) this session fixes
     itself, in either tier; nits never start another round.
   - A **nit (fails safe)** ([review.md](review.md) **Report**) this session fixes itself too,
     whatever its size. A fix in code gets a test seen failing without it, and the *check* on the
     clean head covers both (item 3); the ready report lists each such fix and its test under
     **Checked**, and also under **Decisions to confirm** when it is more than *small* or loosens a
     guard or refusal. Like every nit, it never starts a round, and it never counts toward the
     two-round cap.
   - The rest go to whoever built it; this session commits its own fixes first (in a round with two
     reviewers, on top of the builder's push: [second-reviewer.md](second-reviewer.md)), never while
     the builder is working on the branch. When the next round is already due (a full build's first
     round found a must-fix finding, or the owner said a further round goes on) and runs with one
     reviewer, the builder agent may start it: send it the findings, the round's number and the
     re-review's inputs, and tell it to start that round ([brief.md](brief.md) **Review fix
     rounds**). Its reviewer's report comes back here unchanged; a builder that ends
     `re-review due` instead has this session start the round at once. A round with two reviewers
     ([second-reviewer.md](second-reviewer.md)) always starts here.

   Once the round's fixes pass the *quick check* setting (the *check* where there is none) and are
   pushed:
   - **A full build's round found a must-fix finding:** the reviewer reviews the new head, given
     the last reviewed head: the earlier findings and what changed since, not the whole PR again.
   - **Nothing or only nits were found, or the build is light** (its one round is done): the review
     is clean. The head carrying this session's fixes is the **clean head**: the *check* and the
     merge rest on it, in either tier; the ready report lists those fix commits under **Checked**.

   When a full build's second round finds a must-fix finding, tell the owner before a third round,
   whoever fixes it and whether or not it is fixed yet; they decide whether it goes on (section 6).
2. **Up to date.** A head that passed item 3 merges as it stands, and the green run on it is the
   evidence: a default branch that moved since is no reason to rebase or re-run (two PRs that each
   pass alone but clash together are caught by the default branch's check, at the next deploy or, with
   no *deploy* setting, after the merges: [main-check.md](main-check.md)). GitHub's `CLEAN` means
   only that the texts do not conflict. Rebase only when `<skill dir>/gate.sh uptodate P [seam ...]`,
   run from the worktree, exits 3 and prints why: GitHub reports a conflict, or the default branch's
   new commits touch a file the PR touches or a shared test seam you name (the project's *check*
   runner, its heavy-run queue, shared fixtures, test helpers, config). Exit 0 is no rebase; exit 1
   is a failure to find out, never a reason to rebase: fix what it names and ask again. Rebase onto
   `origin/<default branch>` under after-merge.md section 3's rules and push with
   `--force-with-lease`; item 3 then confirms the check on the new head again. The fix for a red found
   at a deploy is the exception: it is rebased whenever the default branch moved (main-check.md
   section 4).
3. **Confirm the check on the pushed head.** The *check* setting and every *extra test* setting
   must have passed on exactly this head. A builder's "passes" is a claim until you have confirmed
   it; run the tests the diff reaches either way.
   - **The project records one green run per commit, and a record names this head:** read it; green
     is the evidence. A red record is a failed check on the pushed head (section 6); an unreadable
     one is treated as absent.
   - **It records runs, and none names this head:** the builder's final run comes after the
     review, so resume whoever built it for that one run (it is new work only where the review
     changed the tree); when this session built the PR, run it here.
   - **It records nothing:** run the *check* yourself, once.
   - **Every changed file is Markdown (`.md`):** read [docs-only.md](docs-only.md); such a PR may
     need no run.

   When the default branch moves during this run or after it, item 2 decides whether the head is
   rebased and re-checked; when it is not, the green run on this head is the evidence for the merge.
   Carry what you saw into the ready comment (item 5).
4. **CI.** When `gh pr checks N` lists checks, wait on `gh pr checks N --watch` for at most the
   *CI wait* setting (default 30 minutes). A failing check is a failed check (section 6); "no checks
   reported" means there is no CI to wait for.
5. **Ready.** `<skill dir>/gate.sh ready P N <head commit> "<where>"` marks the PR ready only at the
   checked commit and only once it reads `MERGEABLE` and `CLEAN` (else it goes back to draft), and
   comments on the issue that it is ready at that commit: the merge is pinned to it. `<where>` names
   item 3's evidence: a log or record path, `run by this session`, or `docs-only` for a PR
   [docs-only.md](docs-only.md) exempts.
6. **Report** to the owner under these headings, in this order:
   - **What it does**
   - **Checked**: each check, who ran it, and its evidence; the review rounds and what each found
   - **Size:** +A −D lines, N files (from `gh pr view P --json additions,deletions,changedFiles`);
     when a *generated files* path changed, the same figures again without those paths, so the
     hand-written size reads plain;
     when two reviewers ran, also `Review: two reviewers in parallel (light/full, round N)`, N being
     the last round reviewed (or `rounds 1–2` when more than one round ran with two reviewers)
   - **Decisions to confirm**: what the builder chose that the issue did not say, anything a
     reviewer reported it left unchecked, and each fails-safe fix item 1 lists there. The owner answers these before "merge"; an answer that
     changes one sends the PR back to be rebuilt and gated.
   - **Look at yourself**: only when the PR reaches a *heavy area*, a migration, live data, or a
     *must change together* area: the one thing worth the owner's own eyes, and where it is
   - **You'll notice live**
   - **Merge order**: only when two open PRs touch the same files: which first, and why
     (`git merge-tree --write-tree --name-only origin/<a> origin/<b>`)

   End by saying the PR merges when the owner says "merge". When the issue's latest approval
   comment (for a PR with no issue, its `Decisions` comment) says `merge on ready`, read
   [merge.md](merge.md) **Merge on ready** before sending the report: the PR may merge now.

The gate is done when every item above has its evidence, on the head commit that will merge.

## 6. When it goes wrong

The PR stays a draft through all of these, and the worktree is kept.
- **A check fails on the pushed head** (the *check*, an *extra test*, or CI): the builder fixes it.
  After two fix rounds that still fail, stop and report.
- **A flaky suite fails one of its runs:** re-run all of its runs once. If any fails again, it is a
  failure. A flake is never explained away into "ready".
- **The builder stalls, or stops without a PR:** read its report and the worktree. If what is left is
  light, this session finishes it; otherwise report to the owner what it learned.
- **Review not clean after two rounds** (the second round found a must-fix finding, fixed or not):
  report each of the second round's must-fix findings and whether it is fixed, with the reviewer's
  evidence, the answer of whoever fixed it, and what each round tried.

A report of a stop uses the headings **What happened**, **Evidence**, **What it needs from you**,
and **Where it is** (worktree, branch, PR), and goes on the issue as a `build-issue:` comment too.

After a stop or a failure, offer the owner a retro on the session (the `retro` skill, where
installed): each finding becomes a fix to this skill.
