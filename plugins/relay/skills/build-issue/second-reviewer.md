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

**The round.** The orchestrator confirms each finding has its evidence as each report arrives, and
drops duplicates (where the two mark one finding differently, the stricter mark holds: must fix,
then nit (fails safe), then nit). Fixes start on the first report: the builder is sent the first
report's confirmed must-fix findings at once, told that a second report's follow; the second
report's are sent when it arrives, and the builder pushes once, with both. This session's own fixes from either report wait
for that push and go on top of it, before the next round starts or the clean head is named. Once
both reports are in, the orchestrator posts the confirmed findings on the PR as one round and
handles them as every round does. Both reports together count as one round for the two-round cap.
