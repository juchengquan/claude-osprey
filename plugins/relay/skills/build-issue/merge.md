# "Merge #N"

The owner's "merge" covers the PR as it was reported ready: the commit in the latest
`build-issue: ready in <PR> at <commit>` comment on its issue (which also names the check's
evidence). Nothing else is merged on it. A `merge on ready` in the issue's approval is that word
given in advance, under SKILL.md section 5, item 6.

## 1. Before merging

All of these hold, or nothing is merged and the owner hears which one failed:
- the owner said "merge" for this PR in this conversation, or its issue's approval says
  `merge on ready` and the PR meets every condition of SKILL.md section 5, item 6 (a trivial PR
  that skipped review never does);
- the report's **Decisions to confirm** are answered, or it had none;
- the PR's head is the ready commit, it is not a draft, and it reads `MERGEABLE` and `CLEAN`
  (`gate.sh merge`, below, checks these before merging);
- where the PR has CI, `gh pr checks P` passes.

A head that moved since the ready report means the PR changed after it was checked: it goes back
through the gate and is reported ready again, and the owner says "merge" again.

The default branch moving since the ready report is not, by itself, a reason to re-check before
merging: the head is the same. The PR is rebased and re-checked only under the gate's rule
(SKILL.md section 5, step 2): GitHub reports a conflict, or the default branch's new commits touch
a file the PR touches or a shared test seam. The group check on the default branch
([after-merge.md](after-merge.md) section 2) catches two PRs that clash only together.

With several PRs named by one owner instruction, merge them back to back in groups of at most
three rather than holding each for another check: every merge moves the default branch, and
re-checking each PR for that alone is what makes a queue of small PRs crawl. A longer list splits
into consecutive threes by the order they land; an early merge only confirms, records and cleans
up, and each group's check runs after its last landed merge ([after-merge.md](after-merge.md)
section 2). A later group may merge while an earlier group's check waits.

## 2. Merge

```sh
<skill dir>/gate.sh merge P <ready commit>
```

It squash-merges pinned with `--match-head-commit`, so GitHub refuses the merge if the branch moved
in the meantime, then confirms the merge commit is on the default branch and prints it last.
Branches are deleted by the clean-up, not here: the worktree still has the branch checked out.

## 3. After

Follow [after-merge.md](after-merge.md): record the merge on the issue (`gate.sh merge` has
confirmed it), clean up, and rebase the PRs stacked on it.

A stacked PR merges on the same word only when the owner said so for it too ("merge the stack"),
and only when its rebase had no conflicts and its gate passed again with nothing found, nits included; its new head
becomes its ready commit. Otherwise report it ready again and wait.

No deploy follows a merge unless the owner asks, and no deploy runs until the head it leaves in
place has passed *check* ([deploy.md](deploy.md)).
