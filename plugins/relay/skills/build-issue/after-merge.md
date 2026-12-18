# After "merged"

Reached from [merge.md](merge.md) after this session merged, or when the owner merged a PR
themselves and says so.

## 1. Find the work

The session that built the PR may be gone; GitHub and git hold everything needed. From the PR number:

```sh
gh pr view N --json number,state,mergeCommit,headRefName,baseRefName
git worktree list                                         # the worktree whose branch is headRefName
gh pr list --state open --base <headRefName> --json number,headRefName   # PRs stacked on it
```

If the owner gave an issue number instead, find its PR with
`gh pr list --state all --search "<issue number> in:body" --json number,state,headRefName`.

## 2. Confirm it, clean up, check the default branch

**Confirm it** before deleting anything; after a squash merge the branch tip is no evidence.
`<skill dir>/gate.sh merged N` confirms the PR is merged with its merge commit on the default
branch, and prints that commit last; `gate.sh merge` has already done so for a merge it made. If it
says the PR is `OPEN`, it did not merge: say so, delete nothing, and look for why: a conflict
(`gh pr view N --json mergeable,mergeStateStatus`), a failing check, or a merge never completed.
Rebase it if a conflict is the cause.

**Clean up.** Comment `build-issue: merged in <PR> as <merge commit>` on the issue, and from the
main repository run `<skill dir>/gate.sh cleanup <worktree> <branch>`: it removes the worktree, the
local branch and the remote branch, says which were already gone, and prints the local branch's
old tip, which the rebase of any PR stacked on it needs (section 3).

**Groups.** The default branch is checked once per group of merges. A *group* is at most three of
the PRs one instruction from the owner names ("merge #A and #B", "merge all"), or the PRs one
"merged" message reports, taken in the order given and split into consecutive threes by the order
they land. PRs from separate instructions start separate groups; a PR merged on ready
([merge.md](merge.md)) and a stacked PR (section 3) are each a group of their own. Land a group's
merges in order; an early merge only confirms, records its own merge and cleans up, and the group's
check and its result record happen once, after the group's last landed merge. A later group may
merge while an earlier group's check waits or runs.

Before recording anything, read `gh pr view <pr> --json state,mergeCommit` for every PR in the
group and keep only those whose state is `MERGED` and whose merge commit is an ancestor of the
default branch; a group with no landed merge records nothing. A PR that did not merge (a conflict,
a moved head, CI) leaves the group and goes back through the gate for the owner's word again; a PR
the owner merged first stays in the group, with the owner's merge commit.

**Ask the check record first.** Where the project has a *check records* setting (flock:
`bun run selftest/check-record.ts <full sha>`), run it for the group's last landed merge commit by
its full sha. Exit 0 means a green full record names that commit, or a commit with the same tree:
the tree has already been checked. Start neither the *check* nor a scratch worktree; record the
green form below on every issue in the group, citing the log path the command prints and the record
file beside it for the commit that record names, and adding `tree already checked` after them, or
`tree already checked (same tree as <checked head>)` when the record names another commit:
`… main at <last commit> checks ok (record <path>, log <path>), tree already checked; <group>`, with
`<last commit>` still the group's last landed merge commit. `<checked head>` is the matched commit
the command names on stderr, or the asked commit when its own record answered; where the command
prints only the log, the log's file name leads with that commit's full sha. Anything else (no such
setting, a non-zero exit, a quick-only record, a red one, a log that is gone) runs the check as
below. The command's answer decides; never compare trees here.

**Run the check** setting once at the group's last landed merge commit, through the *heavy checks*
setting where there is one, in a scratch worktree beside the repository, never a *protected path*:

```sh
git worktree add -q --detach ../<repo>-main-<short> <last merge commit>
cd ../<repo>-main-<short>        # then the *worktree setup* setting, then the *check*
```

A docs-only group skips it ([docs-only.md](docs-only.md)).

**Not run is not red.** A run that never started, was stopped, or ended at the *heavy checks*
queue's wait-out code (flock: exit 3; a check that ran and failed is red whatever its code) is
recorded as not run, reported to the owner, and holds every deploy until a later green check covers
the head.

**Red.** A red group check is reported to the owner at once and re-run once as a whole: a flake is
not a culprit; the project's re-run after a failure at load 10 or more is this same single re-run.
If it runs red again, stop merging and walk the default branch forward from the pre-group head
through the checked commit, re-checking every commit that landed, whoever merged it (docs-only
commits skipped, [docs-only.md](docs-only.md)). Check the pre-group head too: red there means the
failure predates the group; unchecked there is reported as unknown, not as a group failure. A
re-check that fails is itself re-run once before it counts red; one that did not run stops the walk: the red record stands,
without `at <first red>`, and the stopped re-check is reported as not run. The first red commit is
the first red on main: it may be one of the group's merges, a commit someone else landed in
between, or the second of a pair that each pass alone. Never call one PR the culprit when two
merges are needed to fail; the owner decides what to revert. The red record is posted once the
outcome is known: after the single re-run, and after the walk when it ran, naming the first red
when there is one. A later green check at a commit containing the red supersedes it: record that
green on the issues with the superseding form below, and it becomes their latest word.

**Record** the result on every issue in the group, in merge order, as that issue's latest
`build-issue:` line, exactly one of these. `<group>` stands for the group's commits, given
whenever it has more than one:
`group from <first commit> through <last commit>, in order: PR <a> (issue <i>) <shaA>, PR <b> (issue <j>) <shaB>, …; <sha_i> is this issue's merge`.

- green: `build-issue: merged in PR <p> as <sha_i>; main at <last commit> checks ok (record <path>, log <path>); <group>`
- red: `build-issue: merged in PR <p> as <sha_i>; main at <last commit> checks fails at <first red> — <what> (log <path>); <group>` (without `at <first red>` when the walk named none)
- superseding, only when a later green check at a commit containing the red replaces it: `build-issue: merged in PR <p> as <sha_i>; main at <green commit> checks ok (record <path>, log <path>), superseding the red at <red commit>; <group>`
- not run: `build-issue: merged in PR <p> as <sha_i>; main check at <last commit> not run (<why>); group unchecked; <group>`
- docs-only: `build-issue: merged in PR <p> as <sha_i>; docs-only group at <last commit>, no main check; <group>`

Then remove the scratch worktree, when one was created (`git worktree remove --force <path>`).

## 3. Stacked or conflicting PRs

A stacked PR is never merged back to back: it is rebased and re-gated on the rebased
head, that check is its evidence as a PR, and it starts a group of its own for the main check. It
merges on the owner's word for its base only when the owner said so for it too ("merge the stack"),
its rebase had no conflicts, and its gate passed again with nothing found, nits included; its new
head becomes its ready commit. Otherwise report it ready again and wait.

Rebase each in its own worktree: `git rebase origin/<default branch>`, or
`git rebase --onto origin/<default branch> <old base tip>` when its base was squash-merged (the old
tip `gate.sh cleanup` printed, or `git rev-parse <branch>` before the branch is deleted). Resolve
source conflicts by reading both sides; a generated file is never hand-merged: regenerate it with
the *generated files* setting's command and commit that. Then:

1. the gate's check on the rebased head (SKILL.md section 5, item 3): a record or run that names
   the rebased sha;
2. `git push --force-with-lease`;
3. `gh pr edit P --base <default branch>` when its base branch is gone;
4. a note of the rebase in the PR body.

## 4. Stop

No pull and no deploy unless the owner asks; and no deploy runs until the head it leaves in place
has passed *check* ([deploy.md](deploy.md)). Report what was confirmed, the default branch's check
at the group's last merge, what was removed, and what each stacked PR's state is now.
