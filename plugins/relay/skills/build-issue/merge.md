# Merging

The owner's "merge" covers the PR as it was reported ready: the commit in the latest
`build-issue: ready in <PR> at <commit>` comment on its issue (which also names the check's
evidence). Nothing else is merged on it.

## Merge on ready

Reached from SKILL.md section 5, item 6, when the issue's latest approval comment says
`merge on ready` (for a PR with no issue, its `Decisions` comment, [spec.md](spec.md)): that is the
owner's "merge" given in advance. It holds only when `<skill dir>/gate.sh approval N` exits 0 (the
approval's fingerprint matches the body now), or for a PR with no issue `gate.sh decisions P` (the
spec is as decided), and the PR merges at the gate's end, without
waiting, only if all of these hold:
- it ended the gate light, or full where the approval says `merge on ready, full tier too`, and it
  was reviewed (a trivial PR that skipped review waits for "merge");
- every gate item has its evidence;
- the report has nothing under **Decisions to confirm** and no **Look at yourself**;
- its head is still the ready comment's commit.

Then check and merge it as sections 1 and 2 do, follow [after-merge.md](after-merge.md) with that
merge on its own (a group of its own, where groups apply), and send the report closing with the line
`Merged on your word with the approval ("<their words>") as <merge commit>` in place of "merges
when you say merge". Otherwise it waits for "merge" as usual, and the report says which condition
failed. No deploy follows either way.

## 1. Before merging

All of these hold, or nothing is merged and the owner hears which one failed:
- the owner said "merge" for this PR in this conversation, or it merges on ready (above);
- the report's **Decisions to confirm** are answered, or it had none;
- the PR's head is the ready commit, it is not a draft, and it reads `MERGEABLE` and `CLEAN`
  (`gate.sh merge`, below, checks these before merging);
- where the PR has CI, `gh pr checks P` passes;
- where the project has a *deploy* setting, no recorded red is waiting to be cleared, looked up as
  [main-check.md](main-check.md) section 5 says; or this PR is its fix, or the owner said to merge it
  knowing of the red.

A head that moved since the ready report means the PR changed after it was checked: it goes back
through the gate and is reported ready again, and the owner says "merge" again. The default branch
moving is not, by itself, a reason to re-check: the head is the same, and the PR is rebased and
re-checked only under the gate's item 2 (SKILL.md section 5). The one exception is the fix for a red
found at a deploy: it merges only from a head that holds the default branch's tip (main-check.md
section 4). Rebased for that, it is a moved head like any other, and waits for "merge" again.

With several PRs named by one owner instruction, merge them back to back, in the order given, rather
than holding each for another check: every merge moves the default branch, and re-checking each PR
for that alone is what makes a queue of small PRs crawl. In a project with no *deploy* setting they
go in the groups [after-merge.md](after-merge.md) section 2 defines.

## 2. Merge

```sh
<skill dir>/gate.sh merge P <ready commit>
```

It squash-merges pinned to the ready commit (GitHub refuses if the branch moved), confirms the merge
commit is on the default branch, and prints it last. The branch stays for the clean-up to delete:
the worktree still has it checked out.

## 3. After

Follow [after-merge.md](after-merge.md): record the merge on the issue, clean up, check the default
branch only where the project has no *deploy* setting, and rebase the PRs stacked on it. When the PR
was the fix for a recorded red, clear that red (main-check.md section 5).
