# A PR with no issue

Reached when the owner asks for a change as a PR directly, with no issue, or for the fix after a red
found at a deploy ([main-check.md](main-check.md) section 4). The draft PR stands in for the issue:
its spec is what is built and reviewed against, and the owner's answers on it are the recorded
decisions. Wherever the rest of the skill names issue N, use the PR's number.

1. **Open the draft PR** before anything is built: make the build's worktree (section 3), commit
   nothing but an empty commit (`git commit --allow-empty -m "<title>"`), push it, and
   `gh pr create --draft`.
2. **Post the spec** on the PR, as a comment that starts `Spec:`: what will
   change, in plain words for the owner; acceptance items, each naming the test or command that
   checks it, as `file-issue`'s section 2 says; and the open questions, found and put as its
   section 1 says (`<skill dir>/../file-issue/SKILL.md`), each with your recommendation.
3. **Ask** the owner the open questions, and record their answers, quoted, with
   `<skill dir>/gate.sh decide P <date> "<answers>"`: it comments `Decisions` on the PR. When their
   words asking for the PR said to merge it when ready ("build and merge"), add
   `"<their words>" merge-on-ready`, or `merge-on-ready-full-tier` only when they also said "full
   tier too": the comment then records merge on ready against the spec's fingerprint. Only then does
   the builder start (section 4), given the PR in place of the issue, with links to the spec and
   the decisions comment. A spec with no open questions is still posted, and the builder starts at
   once, with a `Decisions` comment only when there is a merge on ready to record. After the
   `Decisions` comment the spec is never edited: an edited spec cancels its merge on ready.
   Later answers go on with `decide` too; an earlier merge on ready carries over to them as it was
   recorded, unless the owner says to cancel it: then add `no-merge-on-ready`.

Then follow section 1 from **Claim**, and sections 2, 4, 5 and 6. Decisions that come up later go to
the owner at once (section 5). The `Spec` and `Decisions` comments stand in for the approval: the
PR gets no approval label or approval comment, and taking it over or reporting on it reads them
instead. It waits for "merge" unless `<skill dir>/gate.sh decisions P` holds: the latest
`Decisions` comment from the owner's side records merge on ready, and the spec is as it was then.
[merge.md](merge.md) **Merge on ready** then applies, with that comment in place of the approval.
