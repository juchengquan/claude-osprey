# "Deploy and check"

Only when the owner says so, and only where the project has a *deploy* setting; without one, tell
the owner there is nothing to run.

1. **The head is green.** Deploy only when the head the deploy will leave in place — the fetched
   `origin/<default branch>`, read before the deploy command pulls — has a passing *check*: a green
   record naming that head, or a run this session made on it. A head that differs from a
   green-checked commit only by Markdown (`.md`) commits is exempt, unless the *check* itself
   checks Markdown. Without that, deploy nothing and say which head lacks a check.
2. From the tree the *deploy* setting names, run its deploy command.
3. Show each of its post-deploy checks, with the evidence for each: the command run and what it
   printed, or what was seen; and each *guarded files* hash, unchanged.
4. A check that fails is reported as it is, with its evidence. Rolling back is the owner's call.

A change to live DATA (a row to correct) is the owner's call each time: take a named backup first,
kept for good; change exactly the rows named; and show them after.
