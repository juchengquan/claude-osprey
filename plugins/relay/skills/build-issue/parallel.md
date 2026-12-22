# Parallel and stacked builds

## Parallel builds

Two issues can run in parallel when they touch different files: before starting a second builder,
compare the files each will touch, and the files of every open PR (`gh pr diff P --name-only`). A
sweeping rename or move runs alone, or as a pure-rename commit first so a later rebase stays
mechanical. At most the *max parallel builds* setting run at once (default 2), builders and
reviewers counted per build. A build holds its slot until its gate check on its own head is green,
or until it stops, fails or merges; a further approved issue waits its turn, and the owner is told.

## Stacked builds

A build that depends on a PR in flight is stacked on it: its worktree is cut from that PR's branch,
and its PR is based on it. [after-merge.md](after-merge.md) section 3 rebases it when that one merges.
