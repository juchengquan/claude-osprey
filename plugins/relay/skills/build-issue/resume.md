# Taking over a build

## Approval

A build that starts without the owner's word in this conversation (taking over a build, or "build
the approved ones") rests on the latest approval comment, its `merge on ready` included:
`<skill dir>/gate.sh approval N` says whether its fingerprint matches the body now, and whether it
says `merge on ready`. If the body changed since, which voids both, or there is no approval, show
the owner the issue as it reads and ask for approval; build nothing until they give it. A PR with
no issue has no approval to check: its `Spec` and `Decisions` comments stand in for it
([spec.md](spec.md)), and `<skill dir>/gate.sh decisions P` says whether its merge on ready holds.

## Taking over

When the owner has said to take over a build under way on their claim, carry on in the worktree,
branch and PR its comment names, and comment that this session took it over. Resume from the last
`build-issue:` comment rather than restarting its stage. Where it names a run's output (SKILL.md
section 1 **Long runs**):
- a finished green one on the PR's current head is used, not rerun;
- a finished red one is a failed check (SKILL.md section 6);
- an unfinished or missing one is rerun.

Tell the owner which.

**Where a comment's path is.** `gate.sh` posts no absolute path. One starting `~` is under home. Any
other, `../` included, is from the main repository's root, which is the same from every worktree:
`cd "$(git rev-parse --git-common-dir)/.." && pwd`. A bare file name is in that root or was
outside both, and then its place is not on record: treat a run whose log you cannot find as missing.
