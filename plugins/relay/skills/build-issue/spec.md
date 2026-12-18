# A PR with no issue

Reached when the owner asks for a change as a PR directly, with no issue. The draft PR stands in
for the issue: its spec is what is built and reviewed against, and the owner's answers on it are
the recorded decisions. Wherever the rest of the skill names issue N, use the PR's number.

1. **Open the draft PR** before anything is built: make the build's worktree (section 3), commit
   nothing but an empty commit (`git commit --allow-empty -m "<title>"`), push it, and
   `gh pr create --draft`.
2. **Post the spec** on the PR, as a comment starting `Spec`: what will change, in plain words for
   the owner; acceptance items, each naming the test or command that checks it, as `file-issue`'s
   section 2 says; and the open questions, found and put as its section 1 says
   (`<skill dir>/../file-issue/SKILL.md`), each with your recommendation.
3. **Ask** the owner the open questions, and record on the PR one comment starting `Decisions`,
   quoting them: their answers, and `merge on ready` when their words asking for the PR said to
   merge it when ready ("build and merge"), `merge on ready, full tier too` only when they also said
   "full tier too". Only then does the builder start (section 4), given the PR in place of the
   issue, with links to the spec and the decisions comment. A spec with no open questions is still
   posted, and the builder starts at once, with a `Decisions` comment only when there is a merge on
   ready to record.

Then follow section 1 from **Claim**, and sections 2, 4, 5 and 6. Decisions that come up later go to
the owner at once (section 5). The `Spec` and `Decisions` comments stand in for the approval: the
PR gets no approval label or approval comment, and taking it over or reporting on it reads them
instead. It waits for "merge" unless its `Decisions` comment says `merge on ready`; then
[merge.md](merge.md) **Merge on ready** applies, with that comment in place of the approval.
