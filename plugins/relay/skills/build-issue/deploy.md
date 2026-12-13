# "Deploy and check"

Only when the owner says so, and only where the project has a *deploy* setting; without one, tell
the owner there is nothing to run.

1. **The head is green.** Deploy only a head that has passed *check*: after fetching, read the
   default branch's tip, and accept a green record or a run this session made that names it. Where
   the tip has none, find the nearest commit at or below it that has one; a tip that differs from
   that commit only by Markdown (`.md`) files is exempt — compare with `git diff --name-only
   --no-renames <checked commit> <tip>`, unless the *check* itself checks Markdown. With no passing
   check at or below the tip, run the *check* at the tip first, in a worktree at exactly that
   commit, through *Heavy checks* where set. Deploy exactly the commit that passed: fast-forward
   the deploy tree to it, never to whatever the remote holds by then. Without all this, deploy
   nothing and say which head lacks a check.
2. From the tree the *deploy* setting names, run its deploy command.
3. Show each of its post-deploy checks, with the evidence for each: the command run and what it
   printed, or what was seen; and each *guarded files* hash, unchanged.
4. A check that fails is reported as it is, with its evidence. Rolling back is the owner's call.

A change to live DATA (a row to correct) is the owner's call each time: take a named backup first,
kept for good; change exactly the rows named; and show them after.
