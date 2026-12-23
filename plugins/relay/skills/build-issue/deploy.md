# "Deploy and check"

Only when the owner says so, and only where the project has a *deploy* setting; without one, tell
the owner there is nothing to run.

**An `iterate-live` round may be on.** Before the check, look for one with the command at the top of
[iterate-live](../iterate-live/SKILL.md). If its `## Changes` has anything live, tell the owner that
this deploy replaces it with the default branch, and ask before going on. When they say to, comment on
that PR, after the deploy, which commit was deployed, so that its session brings it in before its next
update.

1. **The head is green.** Deploy only a head that has passed *check*: after fetching, read the
   default branch's tip and accept a green record or a run this session made that names it. Where
   the tip has none, find the nearest commit at or below it that has one; a tip whose difference
   from it is docs-only is exempt ([docs-only.md](docs-only.md)). When no passing check covers the
   tip, check it first, at exactly that commit, as [main-check.md](main-check.md) says. This is the
   one check of what landed together, since merges are not checked as they land.
   - **Green**, on the first run or its one re-run: go on.
   - **Not run:** deploy nothing, and say which head lacks a check.
   - **Red twice:** deploy nothing; find the first red commit and prepare the fix (main-check.md
     sections 3 and 4).

   However the tip was found green, clear any recorded red it contains before going on
   (main-check.md section 5).
2. **Deploy the head read above, exactly.** Fast-forward the deploy tree to that commit — green,
   docs-exempt, or just checked — never to whatever the remote holds by then. The deploy command
   deploys the tree as it stands: it does not fetch, pull or reset it; where it must update the
   tree itself, it fast-forwards to that same commit.
3. Where the project has a *go live* setting, first serve the *deploy* tree again as it says, and
   confirm at the real address that the deployed commit runs: a round that has merged or closed may
   have left its own build live. Then show each of the post-deploy checks, with the evidence for each: the command run and what it
   printed, or what was seen; and each *guarded files* hash, unchanged.
4. A check that fails is reported as it is, with its evidence. Rolling back is the owner's call.

A change to live DATA (a row to correct) is the owner's call each time: take a named backup first,
kept for good; change exactly the rows named; and show them after.
