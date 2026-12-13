# "Deploy and check"

Only when the owner says so, and only where the project has a *deploy* setting; without one, tell
the owner there is nothing to run.

1. **The head is green.** Deploy only a head that has passed *check*: after fetching, read the
   default branch's tip and accept a green record or a run this session made that names it. Where
   the tip has none, find the nearest commit at or below it that has one; a tip that differs from
   that commit only by Markdown (`.md`) files is exempt — compare with `git diff --name-only
   --no-renames <checked commit> <tip>`, unless the *check* itself checks Markdown. When no passing
   check covers the tip — none at the tip, and the delta from the nearest green below it is not all
   Markdown — run the *check* at the tip first, in a scratch worktree at exactly that commit (the
   *worktree setup* setting there, never a *protected path*), through *Heavy checks* where set.
   Without all this, deploy nothing and say which head lacks a check.
2. **Deploy the head read above, exactly.** Fast-forward the deploy tree to that commit — green,
   docs-exempt, or just checked — never to whatever the remote holds by then. The deploy command
   deploys the tree as it stands: it does not fetch, pull or reset it; where it must update the
   tree itself, it fast-forwards to that same commit.
3. Show each of its post-deploy checks, with the evidence for each: the command run and what it
   printed, or what was seen; and each *guarded files* hash, unchanged.
4. A check that fails is reported as it is, with its evidence. Rolling back is the owner's call.

A change to live DATA (a row to correct) is the owner's call each time: take a named backup first,
kept for good; change exactly the rows named; and show them after.
