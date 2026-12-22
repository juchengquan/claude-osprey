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
docs-only ones ([docs-only.md](docs-only.md)).
- At a deploy, halve the range: check the middle commit by sections 1 and 2; green moves the start up
  to it, red moves the end down to it; stop when a red commit comes straight after a green one.
- After a group, go forward and run the check (section 2) on every commit, the pre-group head
  included, whatever records they have.

A commit that fails is itself re-run once before it counts red. One that did not run stops the
search: the confirmed red stands with no first red named, and that commit is reported as not run.

**The first red commit** is the first red on the default branch: it may be a PR's merge, a commit
someone else landed in between, or the second of a pair that each pass alone. Never call one PR the
culprit when two merges are needed to fail; the owner decides what to revert.

## 4. After a confirmed red at a deploy

1. **Deploy nothing**, and report to the owner: what failed, the first red commit and its PR by title
   and number, or why none was named, and each run's log.
2. **Record it**, so that every session sees it. The *red merge* is the first red commit, or the
   target where none was named; P is its PR and N that PR's issue (section 5 says how to find them):
   `<skill dir>/gate.sh record red <red merge> "<what>" <its log> <first red, or -> <P>:<N>`. Where the
   red merge is not a PR's merge, nothing can hold the record: tell the owner that other sessions
   will not see the hold. With no first red named, `<what>` also says `first red not found`: the
   record sits on the PR whose merge was tested, which is not blamed for it.
3. **Prepare the fix** where a first red commit was named and the code or its tests are at fault: a
   PR with no issue ([spec.md](spec.md)), its worktree cut from the default branch's tip, without
   asking the owner first whether to open it. Its `Spec` comment names the red merge's commit, P and
   N: that is what marks a PR as the fix for a recorded red. The spec's open questions, the gate and
   the owner's "merge" are as for any such PR. Where the failure is the machine or a flaky test, say
   so and prepare no fix; where no first red was named, ask the owner what to do next.
4. **Hold the other merges** while the recorded red is not cleared (section 5): merge only the fix,
   or what the owner says to merge knowing of the red.
5. **Merge the fix from a head that holds the default branch's tip**, rebased and re-checked first if
   the branch moved, even where `gate.sh uptodate` asks for no rebase. The merged tree is then the
   one its check passed on: its merge commit is green, and clears the red. The red is cleared only
   when both hold: the *check* passed on the merged head (a green record, or a run that names it),
   and the merge commit's tree is that head's (`git diff --quiet <head> <merge commit>`). Otherwise,
   as when the owner merged it before its check, the red stands until a check is green.
6. **The fix's merge deploys nothing.** The owner says "deploy" again.

## 5. A recorded red: finding and clearing it

Only in a project with a *deploy* setting. The reds that matter are among the commits landed since the
last deploy: a deploy went out only on a green commit, which clears whatever it contains.

**Find it.** After fetching, list those commits, and for each its PR, that PR's issue (the N of its
`Closes #N`; the PR itself where it closes none) and the issue's latest check result:

```sh
git rev-list --first-parent "$(git -C <deploy tree> rev-parse HEAD)..origin/<default branch>"
gh api "repos/{owner}/{repo}/commits/<sha>/pulls" --jq '.[] | "\(.number) \(.merge_commit_sha)"'
gh api --paginate "repos/{owner}/{repo}/issues/<N>/comments" --jq '.[]
  | select(.author_association | IN("OWNER", "MEMBER", "COLLABORATOR")) | .body
  | select(test("^build-issue: merged .*main at [0-9a-f]{40} checks (ok|fails)")) | split("\n")[0]' |
  tail -1
```

The commit's PR is the one whose merge commit it is; a commit with none is passed over. A red is
recorded, and not cleared, where the line printed says `checks fails`. Only check results from the
repository's own side count: a stranger's comment, or a later one about another stage, neither lifts
a hold nor makes one. Do not use GitHub's text search for this: it misses comments.

**Clear it** once a commit that contains it is green: the fix's merge commit (section 4, item 5), or a
tip found green at a deploy, by a record or by a run, before that deploy moves the tree. With P and N
as recorded:
`<skill dir>/gate.sh record superseding <red merge> <green commit> <record> <log> <red merge> <P>:<N>`,
where `<green commit>` is the commit on the default branch, and `<record>` and `<log>` are those of
the check that passed on its tree.
