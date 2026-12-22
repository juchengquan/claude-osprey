# A round's findings, and the next round

Read before anything a review round found is fixed, and before a re-review starts. A finding that is
a decision goes to the owner first (SKILL.md section 5, item 1).

## Who fixes what

- Nits and *small* must-fix findings (a few lines in one place, no new test) this session fixes
  itself, in either tier; nits never start another round.
- A **nit (fails safe)** ([review.md](review.md) **Report**) this session fixes itself too, whatever
  its size. A fix in code gets a test seen failing without it, and the *check* on the clean head
  covers both (SKILL.md section 5, item 3); the ready report lists each such fix and its test under
  **Checked**, and also under **Decisions to confirm** when it is more than *small* or loosens a
  guard or refusal. Like every nit, it never starts a round, and it never counts toward the
  two-round cap.
- The rest go to whoever built it; this session commits its own fixes first (in a round with two
  reviewers, on top of the builder's push: [second-reviewer.md](second-reviewer.md)), never while the
  builder is working on the branch.

A generated file changes only through the *generated files* setting's command, in this session's
fixes too.

What happens once the fixes are pushed, and when the review is clean, is in SKILL.md section 5,
item 1.

## The next round

**Who starts it.** When the next round is already due (a full build's first round found a must-fix
finding, or the owner said a further round goes on) and runs with one reviewer, the builder agent may
start it: send it the findings, the round's number and the re-review's inputs, and tell it to start
that round ([brief.md](brief.md) **Review fix rounds**). Its reviewer's report comes back here
unchanged; a builder that ends `re-review due` instead has this session start the round at once. A
round with two reviewers ([second-reviewer.md](second-reviewer.md)) always starts here.

**How it starts.** Resume the reviewer with SendMessage, giving the new head and the new pack folder
(its delta.patch): it checks its earlier findings first, then reviews the delta. When the resume
fails, start a fresh reviewer on review.md and the pack instead, and replace its line in
`relay-reviewers` with the new id.
