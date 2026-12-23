---
name: iterate-live
description: "Fast-track mode on a live app: the owner uses it and sends feedback, each fix goes live within minutes on one branch, what still needs testing is logged, and leaving the mode tests, reviews and merges it all as one PR. Use when the owner says \"fast track\", \"fast-track mode\", \"let's iterate on the live app\", or \"exit fast track\"."
---

# Iterate live

The owner is at the live app and wants the next fix in front of them now. This mode **defers** the
tests, the review and the PR's gate; it never drops them. What is deferred goes on the **owed list**
in the draft PR's body, and the branch merges only once each owed item is tested, or left by the
owner as an issue, and `build-issue`'s gate has passed.

`<relay>` is `../build-issue/` from this file's directory: its gate and `gate.sh` are used as they
are. The *settings* named here come from the `## Building issues` section of the project's
`CLAUDE.md` (or `AGENTS.md`), described in [settings.md](../build-issue/settings.md). The project's
*hard rules* and *protected paths* win over everything below: where they let only the deploy touch
the live app, this mode needs the owner to change them first.

- "fast track", "let's iterate on the live app": **Enter**, then **The loop**.
- "exit fast track", "wrap it up": **Exit**.
- A round is already open: **Taking over**. Look before entering; only a PR from this repository
  counts, because anyone can open one from a fork with the same marker:

  ```sh
  gh pr list --state open --limit 200 --json number,title,body,isCrossRepository --jq \
    '.[] | select((.isCrossRepository | not) and (.body | contains("<!-- iterate-live -->")))'
  ```

## Enter

The live app stays untouched until every item here is done.

1. **Settings.** *Go live* and *smoke check* are needed, and *backup* where the app holds data that
   matters. Draft what is missing, mark what you assumed, and wait for the owner's answer: the
   settings are theirs to write. *Go live* must serve the app from somewhere other than the *deploy*
   setting's tree, so that the next ordinary deploy still finds that tree where it left it.
2. **The branch.** Cut it from the commit the live app runs, or from a default-branch commit that
   [deploy.md](../build-issue/deploy.md) step 1 accepts as green: anything else would put other
   people's unchecked merges live with the first fix. Bring the default branch in later only at such
   a commit.
3. **The PR.** Open it as [spec.md](../build-issue/spec.md) step 1 does, on a worktree of its own.
   The body holds the marker `<!-- iterate-live -->`, the commit the live app runs, and two lists,
   `## Changes` and `## Owed`. Claim it with `<relay>/gate.sh claim P <branch> <worktree>`, the
   worktree as a relative path. The PR may be public: no local paths, names of people or live data.
4. **The way back.** On a test copy, reached through the same address forms as the live app (a proxy
   can break a start setting that works on `localhost`), go live, come back, and serve the *deploy*
   tree again, once each.
5. **The owner's word.** Tell them what is deferred, what still runs before each update, and that
   their yes covers every update of the live app from this branch, and going back to the version
   before, in this session until exit. Record their words with `<relay>/gate.sh decide`. "Deploy and
   check" still needs its own word.

## The loop

For each piece of feedback, on this branch (the exception to `build-issue`'s **New scope**):

1. **Fix it**, and commit it by itself. Feedback that comes back a second time gets its root cause
   found before another fix.
2. **Log it before it goes live.** Under `## Changes`, a line quoting the owner's feedback, without
   private details. Under `## Owed`, a `- [ ]` line for each thing deferred: the test to write, a case
   the owner could reach that was not tried, a device or language not looked at. Push the branch,
   then edit the body.
3. **Smoke.** Confirm that the live app still runs the last change marked live (at first, the commit
   the branch was cut from). If a deploy replaced it, stop, tell the owner, and bring the deployed
   commit into the branch first: going live without it would undo that deploy. Then take the
   *backup* and prove the copy whole, build in a folder the live app does not run from, keeping the
   live build for the way back, and run the *smoke check* on the new one.
4. **Look** at the changed thing itself, once, where the owner will meet it. "It works" is said only
   of what was seen working; the rest is reported as built and not looked at.
5. **Go live**, and confirm at the real address. When that fails, take the way back at once, confirm
   the address again, and only then find out why, on the test copy.
6. **Mark** the change live in `## Changes`, and check the *guarded files*. Start the *quick check* in
   the background, where there is one; a red goes to the top of `## Owed`.

A step that fails leaves the live app on the version it had. **The way back restores the code, never
the data**: restoring a backup loses what was entered since, and is the owner's call each time.

Only this session goes live. Helper agents work in worktrees of their own, and this session merges
what they bring.

**Not deferred: money, stored data, security.** A change to how money or stored data is calculated or
written, or to security or permissions, gets its automated tests, and a review by a separate agent
([review.md](../build-issue/review.md)), before it goes live; in doubt, it counts. A change that alters the shape of stored
data (a new column, table, index or type), or needs what the *hard rules* do not allow, leaves the
mode: file it with `file-issue`.

**The limit.** After 20 changes or two days, or the limit the owner gave, say how much is owed and
recommend exiting.

## Exit

The PR goes through `build-issue` as a PR with no issue, always in the **full** tier.

1. **Clear the owed list.** Write each owed test, try each case, and tick it with its evidence. What
   only the owner can check (a real phone) goes to them as one short list. An item they leave becomes
   an issue, linked in its place, and is named under **Decisions to confirm** in the ready report.
   Then compare `git log origin/<default branch>..HEAD` with `## Changes`: every commit belongs to a change.
2. **Post the `Spec:` comment** (spec.md step 2), built from the feedback quoted in `## Changes`, not
   from the code; each acceptance item names the test that step 1 produced. Record the owner's
   answers with `<relay>/gate.sh decide`.
3. **Ask about the merge** when they said "exit and merge": "This ends in the full tier. Merge when
   ready, full tier too?" `gate.sh decide P <date> "<answers>" "<their words>"
   merge-on-ready-full-tier` accepts only words that say "full tier".
4. **Pass the gate** ([SKILL.md](../build-issue/SKILL.md) section 5) on the head that will merge.
   What changed after a review is reviewed too.
5. **Merge** as [merge.md](../build-issue/merge.md) says, and leave its clean-up for step 6: the live
   app still runs from this branch's build, and `gate.sh cleanup` deletes the worktree with it.
6. **Move the live app** to the default branch, on the owner's word: "deploy and check", then serve
   the *deploy* tree again as *go live* says; or *go live* from the default branch where there is no
   *deploy* setting. Confirm at the real address that it runs that commit. Only then clean up
   ([after-merge.md](../build-issue/after-merge.md) section 2), with every build folder the round made.

The mode is over when the live app runs the default branch and the clean-up is done. Tell the owner,
and that changes go through issues again.

**To drop a round** instead, do step 6 first, then close the PR: closed while live, it leaves the app on
a branch nobody finds.

## Taking over

The draft PR is the record: its claim, `## Changes`, `## Owed` and where the live app runs from. A
claim by another session that may still be running stops you: tell the owner what it says. When they
say to take over, comment on the PR that this session has it, check that the live app runs the last
change marked live, and ask for their word before the first update: the earlier one was given to
another session. A compacted session is the same session, and carries on.
