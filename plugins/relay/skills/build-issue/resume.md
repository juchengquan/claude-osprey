# Taking over a build, and the output of long runs

## Approval

A build that starts without the owner's word in this conversation (taking over a build, or "build
the approved ones") rests on the latest approval comment, its `merge on ready` included: its
fingerprint (`body <fp>`, computed as SKILL.md section 1 does) must match the body's now. If the
body changed since, which voids both, or there is no approval, show the owner the issue as it reads
and ask for approval; build nothing until they give it.

## Taking over

When the owner has said to take over a build under way on their claim, carry on in the worktree,
branch and PR its comment names, and comment that this session took it over. Resume from the last
`build-issue:` comment rather than restarting its stage. Where it names a run's output (below):
- a finished green one on the PR's current head is used, not rerun;
- a finished red one is a failed check (SKILL.md section 6);
- an unfinished or missing one is rerun.

Tell the owner which.

## Run output

For a command, the `<where>` in `build-issue: <run> on <head sha>; output <where>` is a log under the
worktree's git directory, which outlives the session and is never committed:
`$(git rev-parse --absolute-git-dir)/relay/<run>-<short sha>.log`, its directory made first
(`mkdir -p`), written as `{ <command>; echo "exit $?"; } > <log> 2>&1`, so a log without a last
`exit` line is unfinished. A builder resumed for the final check is told that path.
