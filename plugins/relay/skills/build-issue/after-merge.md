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

**Then check the default branch.** Run the *check* setting once on the default branch at the merge
commit, through *Heavy checks* where the setting is present, in a scratch worktree beside the
repository, never a *protected path*:

```sh
git worktree add -q --detach ../<repo>-main-<short> <merge commit>
cd ../<repo>-main-<short>        # then the *worktree setup* setting, then the *check*
```

Record the result on the issue: `build-issue: main at <merge commit> checks ok`, or `fails` with
what failed. A failure goes to the owner at once, before any deploy. Then remove the scratch
worktree (`git worktree remove --force <path>`). Skip this for a docs-only merge (every file the PR
changed is Markdown, `.md`).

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

No pull and no deploy unless the owner asks. Report what was confirmed, the default branch's
check, what was removed, and what each stacked PR's state is now.
