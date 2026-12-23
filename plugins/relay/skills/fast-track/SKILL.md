---
name: fast-track
description: "Fast-track mode: the owner uses the live app and sends feedback; each fix goes live within minutes on one long-lived branch, what still needs testing is logged, and leaving the mode tests, reviews and merges it all as one PR. Use when the owner says \"fast track\", \"fast-track mode\", \"let's iterate on the live app\", or \"exit fast track\"."
---

# Fast track

The owner is at the live app and wants the next fix in front of them now. Fast track **defers** the
tests, the review and the PR's gate; it never drops them. What is deferred is on the **owed list**, a
checklist in the draft PR's body, and the branch merges only once nothing is owed and
`build-issue`'s gate has passed.

`<relay>` below is `../build-issue/` from this file's directory: its `gate.sh`, settings and gate are
used as they are. The project's values come from the `## Building issues` section of its `CLAUDE.md`
(or `AGENTS.md`), described in [settings.md](../build-issue/settings.md).

| The owner says | Do |
| :- | :- |
| "fast track", "let's iterate on the live app" | **Enter**, then **The loop** for each piece of feedback |
| "exit fast track", "wrap it up", "exit and merge" | **Exit** |

## Enter

1. Read the settings. **Smoke check** and **Go live** are needed here; **Backup** too where the live
   app holds data that matters. Draft each missing one from what the repository shows, and wait for
   the owner's answer. The settings are the owner's to write.
2. Make one branch and worktree from the default branch, as `build-issue`'s
   [section 3](../build-issue/SKILL.md) says (`fix/fast-track`, or a name the owner gives). Push it
   with an empty commit and open a **draft** PR whose body has two lists: `## Changes` and
   `## Owed`.
3. Rehearse *go live* and its way back once on a test copy, reached through the same address forms
   as the live app. A start setting that works on `localhost` can still fail behind a proxy.
4. Tell the owner, in a few lines: what is deferred, what still runs before each update, that
   entering is their word for every update of the live app from this branch until they exit, and the
   *fast-track limit*.

Entered when the draft PR exists, the way back has been used once, and the owner has been told.

## The loop

For each piece of feedback:

1. **Fix it**, and commit it by itself. Reproduce first when the cause is not plain from the code;
   feedback that comes back a second time gets its root cause found before another fix.
2. **Smoke** the build: *backup* (and prove the copy opens and is whole), build in a worktree the
   live app does not run from, then run the *smoke check* on it.
3. **Look** at the changed thing itself, once, where the owner will: on screen for a screen, by
   calling it for an API. "It works" is said only of what was seen working; anything else is
   reported as built and not looked at.
4. **Go live**, and confirm at the real address. When that fails, take the way back at once, then
   find out why on the test copy.
5. **Log** it: a line under `## Changes`, and under `## Owed` one `- [ ]` line for each thing
   deferred: the test to write, the case not tried, the device or language not looked at. The change
   is done when it is live and the list says what is owed for it.

Any step that fails leaves the live app on the version it had.

Work handed to other agents happens in their own worktrees and is merged into the branch here.

**What is not deferred.** A change that reaches the *test at once* setting (default: how stored data
or money is written or calculated, security, and permissions) gets its automated tests before it
goes live. One that changes the shape of stored data, or needs what the *hard rules* do not allow,
leaves the fast track: file it, and build it with `build-issue`.

**The limit.** At the *fast-track limit* (default: 20 changes or two days, whichever comes first),
tell the owner how much is owed and recommend exiting. A branch that grows past it is
slower to test and review than the time it saved. They decide.

## Exit

The PR now goes through `build-issue` as a PR with no issue, always in the **full** tier.

1. **Clear the owed list.** Write each owed test, try each case, and tick it with its evidence. What
   only the owner can check (a physical device) goes to them as one short list. An item they choose
   to leave becomes an issue, linked in its place.
2. **Post the `Spec:` comment** [spec.md](../build-issue/spec.md) describes: what the owner asked for,
   what was decided and each change, so that the reviewer has something to review against. Record
   the owner's answers with `<relay>/gate.sh decide`. It merges by itself at the end only as
   `merge-on-ready-full-tier`, which their words have to say: when they said "exit and merge", tell
   them that this ends full, and ask once whether to merge when ready, full tier too.
3. **Pass the gate**, [section 5](../build-issue/SKILL.md), on the head that will merge: review until
   clean, the *check*, CI. Changes made after a review are reviewed too.
4. **Merge** as [merge.md](../build-issue/merge.md) says, on the owner's word.
5. **Leave the mode**: say that it is over, move the live app back to the tree it normally runs from
   at the next deploy, and keep the branch's worktree until it has moved.

Exited when the PR is merged, each owed item is ticked or linked, and the owner has been told that
changes again go through issues.

## Taking over

A fresh session finds the mode by its draft PR: the branch, `## Changes` and `## Owed` are the whole
state. Check what the live app runs from before the first update.
