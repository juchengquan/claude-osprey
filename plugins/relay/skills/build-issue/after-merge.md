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

Confirm it, chained, before deleting anything; after a squash merge the branch tip is no evidence:

```sh
m=$(gh pr view N --json state,mergeCommit -q '.state+" "+.mergeCommit.oid') && echo $m &&
[ "${m%% *}" = MERGED ] && git fetch -q origin &&
git merge-base --is-ancestor ${m#* } origin/<default branch>
```

Then comment `build-issue: merged in <PR> as <merge commit>` on the issue, and remove what still
exists: the worktree (`git worktree remove <path>`), the local branch (`git branch -D <branch>`), and
the remote branch (`git push -q origin --delete <branch>`). Say which of them were already gone.

**Then check the default branch, once per group of merges.** A *group* is the PRs one instruction
from the owner names ("merge #A and #B", "merge all"), or the PRs one "merged" message reports,
merged back to back in the order given, at most three; PRs from separate instructions start
separate groups, and a later group may merge while an earlier group's check waits or runs. Before
recording anything, read `gh pr view P --json state,mergeCommit` for every PR in the group and keep
only those whose state is `MERGED` and whose merge commit is an ancestor of the default branch; a
group with no landed merge records nothing. A PR that did not merge (a conflict, a moved head, CI)
leaves the group and goes back through the gate for the owner's word again; a PR the owner merged
first stays in the group, with the owner's merge commit. A stacked PR is never merged back to back
(merge.md section 3): it is rebased and re-gated on the rebased head, that check is its evidence,
and it starts a group of its own.

Run the *check* setting once at the group's last landed merge commit, through *Heavy checks* where
the setting is present, in a scratch worktree beside the repository, never a *protected path*:

```sh
git worktree add -q --detach ../<repo>-main-<short> <last merge commit>
cd ../<repo>-main-<short>        # then the *worktree setup* setting, then the *check*
```

A group check that did not run is not red: a run that never started, was stopped, or ran out its
queue wait (exit 3) is recorded on every issue in the group as `main check at <last commit> not
run (<why>); group unchecked`, reported to the owner, and it holds every deploy; the project's
re-run after a failure at load 10 or more is the same single re-run below.

A red group check is reported to the owner at once and re-run once as a whole: a flake is not a
culprit. If it runs red again, stop merging and walk the default branch oldest first, from the
commit `origin/<default branch>` pointed at before the group's first merge through the checked
commit, re-checking every commit that landed, whoever merged it; a docs-only commit is skipped
unless the *check* checks Markdown. A re-check that fails is itself re-run once before it counts
red; one that did not run stops the walk and is recorded as above. The first red commit is the
first red on main: it may be one of the group's merges, a commit someone else landed in between, or
the second of a pair that each pass alone. The failed comment names it and every commit from the
group's first merge through it; never call one PR the culprit when two merges are needed to fail,
and the owner decides what to revert. A later green check at a commit containing an earlier red
supersedes it: record the later green on the earlier group's issues and post no failed group.

Record the result on every issue in the group, in merge order, as that issue's latest
`build-issue:` line, keeping the word `merged`:

`build-issue: merged in PR <p> as <sha_i>; main checked at <last commit> (record <path>, log <path>)
over the group's merges from <first commit> through <last commit> in order: PR <a> (issue <i>)
<shaA>, PR <b> (issue <j>) <shaB>, …; <sha_i> is this issue's merge`

The last issue also gets `build-issue: merged in PR <p> as <last commit>; main at <last commit>
checks ok (<record>, <log>)`, or `checks fails — <what>`. A group whose merges are every one
docs-only runs no check unless the *check* itself checks Markdown, and records `build-issue: merged
in PR <p> as <sha_i>; docs-only group at <last commit>, no main check`, naming no record. Then
remove the scratch worktree (`git worktree remove --force <path>`).

If `state` is `OPEN`, it did not merge. Say so, delete nothing, and look for why: a conflict
(`gh pr view N --json mergeable,mergeStateStatus`), a failing check, or a merge never completed.
Rebase it if a conflict is the cause.

Before deleting a merged branch that other open PRs are stacked on, note its old tip
(`git rev-parse <branch>`): their rebase needs it.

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

No pull and no deploy unless the owner asks; and no deploy unless the head the deploy will leave
in place has a green check, or differs from a green-checked commit only by docs-only merges
(deploy.md). Report what was confirmed, the default branch's check at the group's last merge, what
was removed, and what each stacked PR's state is now.
