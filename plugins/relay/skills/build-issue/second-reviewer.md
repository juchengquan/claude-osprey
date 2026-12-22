# The second reviewer

**Counting.** Count with `git diff --numstat origin/<default branch>...HEAD` over paths not under
the *generated files* setting: changed lines are the sum of the first two columns (additions plus
deletions; a `-` for a binary file counts as 0), and files changed are those paths (a binary file
still counts). While the build is over the threshold, every round, re-reviews included, uses two
reviewers on the same head.

**How.** The orchestrator starts the two reviewer agents in parallel. Both are told to read
`review.md` (or a copy of it) and given the same inputs as one reviewer would be (SKILL.md section 5,
item 1), never the builder's account. Reviewer A reads `review.md` as it is. Reviewer B is also
told: "A second reviewer is reading this diff in parallel for correctness against the issue. Check
what it is not briefed to: the tests against the acceptance criteria, the data flow from source to
what is shown, hard rules and documented standards, and anything fragile under review (error paths,
state). Report each finding with evidence as review.md asks; do not report style or naming."
Neither sees the other's report.

The orchestrator records both agent ids in the worktree's `$(git rev-parse --git-dir)/relay-reviewers`
(one `<part> <id>` line each, so a compacted session still has them). On a re-review it resumes both
with SendMessage, each given the new head and the new pack folder (its delta.patch; check your
earlier findings first, then review the delta); a resume that fails starts a fresh reviewer for that
part instead, and its line is replaced.

**The round.** The orchestrator confirms each finding has its evidence as each report arrives, and
drops duplicates (where the two mark one finding differently, the stricter mark holds: must fix,
then nit (fails safe), then nit). Fixes start on the first report. The builder's findings are those
review-rounds.md gives it (not a decision, not this session's own). When the first report
has any, they are sent at once, told that a second part follows, and the second part (the second
report's, or "none") is always sent when that report arrives; when only the second report has any,
they are sent alone. The builder pushes once, with both. This session's own fixes from either report
wait for that push and go on top of it, before the next round starts or the clean head is named;
when neither report gave the builder anything, this session commits them at once. Once both reports
are in, the orchestrator posts the confirmed findings on the PR as one round and handles them as
every round does. Both reports together count as one round for the two-round cap.

**The report.** Beside the size, the ready report says `Review: two reviewers in parallel (light/full,
round N)`, N being the last round reviewed (or `rounds 1–2` when more than one round ran with two
reviewers).
