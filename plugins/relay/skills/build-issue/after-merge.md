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

## 2. Confirm it, then clean up

Confirm it before deleting anything; after a squash merge the branch tip is no evidence.
`<skill dir>/gate.sh merged N` confirms the PR is merged and its merge commit is on the default
branch, and prints that commit last; `gate.sh merge` has already done so for a merge it made.

Then comment `build-issue: merged in <PR> as <merge commit>` on the issue, and from the main
repository run `<skill dir>/gate.sh cleanup <worktree> <branch>`: it removes the worktree, the local
branch and the remote branch, prints the local branch's old tip, and says which were already gone.

**Then check the default branch, once per group of merges.** A *group* is at most three of the PRs
one instruction from the owner names ("merge #A and #B", "merge all"), or the PRs one "merged"
message reports, taken in the order given and split into consecutive threes by the order they land;
PRs from separate instructions start separate groups, and a PR merged on ready (SKILL.md section 5) is a group of its own. Land a group's merges in order, and let an
early merge only confirm, record its own merge and clean up: the group's check and its result
record happen once, after the group's last landed merge. A later group may merge while an earlier group's check waits
or runs. Before recording anything, read `gh pr view <pr> --json state,mergeCommit` for every PR in
the group and keep only those whose state is `MERGED` and whose merge commit is an ancestor of the
default branch; a group with no landed merge records nothing. A PR that did not merge (a conflict,
a moved head, CI) leaves the group and goes back through the gate for the owner's word again; a PR
the owner merged first stays in the group, with the owner's merge commit. A stacked PR is never
merged back to back (merge.md section 3): it is rebased and re-gated on the rebased head, that
check is its evidence as a PR, and it starts a group of its own for the main check.

**Ask the check record first.** Where the project's `## Building issues` names a check-record
command (flock: `bun run selftest/check-record.ts <full sha>`, which exits 0 for a green full record
naming that commit or a commit with the same tree, printing the log path), run it for the group's
last landed merge commit by its full sha. Exit 0 means the tree has already been checked: start
neither the *check* nor a scratch worktree, and record the green form on every issue in the group
with that record's log and record paths — the log path the command prints, and the record file
beside it for the commit that record names — saying the tree was already checked. Anything else —
no such command, a non-zero exit, a quick-only record, a red one, a log that is gone — runs the
check as below. The command's answer decides; never compare trees here.

Run the *check* setting once at the group's last landed merge commit, through *Heavy checks* where
the setting is present, in a scratch worktree beside the repository, never a *protected path*:

```sh
git worktree add -q --detach ../<repo>-main-<short> <last merge commit>
cd ../<repo>-main-<short>        # then the *worktree setup* setting, then the *check*
```

Skip the check when every file changed from the pre-group head (the first landed merge's first
parent, `<first merge>^1`) through the group's last landing is Markdown (`.md`) — compare with
`git diff --name-only --no-renames <first merge>^1 <last commit>` — unless the *check* itself
checks Markdown: the group is docs-only.

A group check that did not run is not red: a run that never started, was stopped, or ended at the
*heavy checks* queue's wait-out code (flock: exit 3; a check that ran and failed is red whatever
its code) is recorded as not run, reported to the owner, and holds every deploy until a later green
check covers the head.

A red group check is reported to the owner at once and re-run once as a whole: a flake is not a
culprit; the project's re-run after a failure at load 10 or more is this same single re-run. If it
runs red again, stop merging and walk the default branch forward from the pre-group head through
the checked commit, re-checking every commit that landed, whoever merged it; a docs-only commit is
skipped unless the *check* checks Markdown. Check the pre-group head too: red there means the
failure predates the group; unchecked there is reported as unknown, not as a group failure. A
re-check that fails is itself re-run once before it counts red; one that did not run stops the walk
— the red record stands, without `at <first red>`, and the stopped re-check is reported as not run. The first red commit is the first red on main: it may be one of the
group's merges, a commit someone else landed in between, or the second of a pair that each pass
alone. Never call one PR the culprit when two merges are needed to fail, and the owner decides what
to revert. The red record is posted once the outcome is known — after the single re-run, and after
the walk when it ran — naming the first red when there is one. A later green check at a commit
containing the red supersedes it: record that green on the issues with the superseding form below,
and it becomes their latest word.

Record the result on every issue in the group, in merge order, as that issue's latest
`build-issue:` line — exactly one of these, with the group's commits whenever it has more than one:

- `build-issue: merged in PR <p> as <sha_i>; main at <last commit> checks ok (record <path>, log <path>); group from <first commit> through <last commit>, in order: PR <a> (issue <i>) <shaA>, PR <b> (issue <j>) <shaB>, …; <sha_i> is this issue's merge`
- `build-issue: merged in PR <p> as <sha_i>; main at <last commit> checks fails at <first red> — <what> (log <path>); group from <first commit> through <last commit>, in order: …; <sha_i> is this issue's merge` (without `at <first red>` when the walk named none)
- `build-issue: merged in PR <p> as <sha_i>; main at <green commit> checks ok (record <path>, log <path>), superseding the red at <red commit>; group from <first commit> through <last commit>, in order: …; <sha_i> is this issue's merge` — only when a later green check at a commit containing the red replaces it
- `build-issue: merged in PR <p> as <sha_i>; main check at <last commit> not run (<why>); group unchecked; group from <first commit> through <last commit>, in order: …; <sha_i> is this issue's merge`
- `build-issue: merged in PR <p> as <sha_i>; docs-only group at <last commit>, no main check; group from <first commit> through <last commit>, in order: …; <sha_i> is this issue's merge`

When the check-record command answered instead of a run, the green form cites that record's log
and record paths and adds `tree already checked` after them — `tree already checked (same tree as
<checked head>)` when the record names another commit: `… main at <last commit> checks ok (record
<path>, log <path>), tree already checked; group from …`. `<last commit>` is still the group's last
landed merge commit.

Then remove the scratch worktree, when one was created (`git worktree remove --force <path>`).

If `gate.sh merged` says it is `OPEN`, it did not merge. Say so, delete nothing, and look for why: a conflict
(`gh pr view N --json mergeable,mergeStateStatus`), a failing check, or a merge never completed.
Rebase it if a conflict is the cause.

Before deleting a merged branch that other open PRs are stacked on, note its old tip
(`git rev-parse <branch>`, or the tip `gate.sh cleanup` prints): their rebase needs it.

## 3. Stacked or conflicting PRs

Rebase each in its own worktree: `git rebase origin/<default branch>`, or
`git rebase --onto origin/<default branch> <old base tip>` when its base was squash-merged. Resolve
source conflicts by reading both sides; a generated file is never hand-merged: regenerate it with the
*generated files* setting's command and commit that. Then:

1. the gate's check on the rebased head (SKILL.md section 5, step 3): a record or run that names
   the rebased sha;
2. `git push --force-with-lease`;
3. `gh pr edit P --base <default branch>` when its base branch is gone;
4. a note of the rebase in the PR body.

## 4. Stop

No pull and no deploy unless the owner asks; and no deploy runs until the head it leaves in place
has passed *check* ([deploy.md](deploy.md)). Report what was confirmed, the default branch's check
at the group's last merge, what was removed, and what each stacked PR's state is now.
