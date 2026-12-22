# Checking the default branch

Each PR passed the *check* alone; this checks what landed together. It runs at one commit, the
*target*:
- **at a deploy** ([deploy.md](deploy.md) step 1): the default branch's tip, once, before it is
  deployed;
- **after a group of merges**, only in a project with no *deploy* setting
  ([after-merge.md](after-merge.md) section 2): the group's last landed merge commit.

## 1. Ask the check record first

Where the project has a *check records* setting (flock:
`bun run selftest/check-record.ts <full sha>`), run it for the target by its full sha. Exit 0 means a
green full record names that commit, or a commit with the same tree: the tree has already been
checked, and the target is green. Start neither the *check* nor a scratch worktree; cite the log
path the command prints and the record file beside it for the commit that record names. That commit,
the *checked head*, is the one the command names on stderr, or the asked commit when its own record
answered; where the command prints only the log, the log's file name leads with that commit's full
sha. Anything else (no such setting, a non-zero exit, a quick-only record, a red one, a log that is
gone) runs the check as below. The command's answer decides; never compare trees here.

## 2. Run the check

Run the *check* setting once at the target, through the *heavy checks* setting where there is one,
in a scratch worktree beside the repository, never a *protected path*:

```sh
git worktree add -q --detach ../<repo>-main-<short> <target>
cd ../<repo>-main-<short>        # then the *worktree setup* setting, then the *check*
```

Once the outcome is known and recorded, remove each scratch worktree this file had you create
(`git worktree remove --force <path>`).

**Not run is not red.** A run that never started, was stopped, or ended at the *heavy checks*
queue's wait-out code (flock: exit 3; a check that ran and failed is red whatever its code) is
reported to the owner as not run. Nothing is deployed on it, and sections 3 and 4 do not follow.

## 3. Red

Report a red to the owner at once and re-run it once as a whole: a flake is not a culprit; the
project's re-run after a failure at load 10 or more is this same single re-run. Green on the re-run
is green. If it runs red again, it is a **confirmed red**: stop merging, and find the first red
commit.

**Where the search starts.**
- At a deploy: the last green commit, the nearest one below the target that a green record names,
  else the commit the deploy tree stands at. Where no passing check of that second one is on record,
  check it too.
- After a group: the pre-group head, checked too; unchecked there is reported as unknown, not as a
  group failure.

Red at the start means the failure predates what landed since: say so, and the search ends with no
first red.

**How it goes.** Take the commits that landed on the default branch from the start through the
target (`git rev-list --first-parent --reverse <start>..<target>`), whoever merged them, leaving out
docs-only ones ([docs-only.md](docs-only.md)). Check each one the search reaches by sections 1 and 2.
- At a deploy, halve the range: check the middle commit; green moves the start up to it, red moves
  the end down to it; stop when a red commit comes straight after a green one.
- After a group, go forward and check every commit.

A commit that fails is itself re-run once before it counts red. One that did not run stops the
search: the confirmed red stands with no first red named, and that commit is reported as not run.

**The first red commit** is the first red on the default branch: it may be a PR's merge, a commit
someone else landed in between, or the second of a pair that each pass alone. Never call one PR the
culprit when two merges are needed to fail; the owner decides what to revert.

## 4. After a confirmed red at a deploy

1. **Deploy nothing**, and report to the owner: what failed, the first red commit and its PR by title
   and number, or why none was named, and each run's log.
2. **Record it** where a first red commit was named and is the merge of a PR with a relay issue
   (`gh api repos/{owner}/{repo}/commits/<sha>/pulls` names the PR; for a PR with no issue, N is the
   PR): `<skill dir>/gate.sh record red <first red> "<what>" <its log> <first red> <P>:<N>`.
   Otherwise the report is the only record.
3. **Prepare the fix** where a first red commit was named and the code or its tests are at fault: a
   PR with no issue ([spec.md](spec.md)), its worktree cut from the default branch's tip, without
   asking the owner first whether to open it. The spec's open questions, the gate and the owner's
   "merge" are as for any such PR. Where the failure is the machine or a flaky test, say so and
   prepare no fix; where no first red was named, ask the owner what to do next.
4. **Hold the other merges.** Until the default branch is green again, merge only the fix, or what
   the owner says to merge knowing of the red. Merge the fix from a head that holds the default
   branch's tip, rebased and re-checked if the branch moved: the merged tree is then the one its
   check passed on, and that is the green that ends the hold. With no fix, a green check at the tip
   ends it.
5. **The fix's merge deploys nothing.** The owner says "deploy" again.

**Clearing the record.** When a later check is green at a commit containing a recorded red, record it
on that issue, with the red merge's own commit, PR and issue:
`<skill dir>/gate.sh record superseding <red merge> <green commit> <record> <log> <red commit> <P>:<N>`.
At a deploy, look for one with
`gh issue list --state all --search '"checks fails at" in:comments' --json number,title` and read
each one's latest `build-issue:` comment: only a latest line that is still red needs it.
