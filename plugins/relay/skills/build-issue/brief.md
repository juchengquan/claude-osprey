# The builder's brief

You are building one GitHub issue into a draft PR. The session that started you gave you the issue
number, a worktree and branch, any decisions already made, the project's hard rules, and what a
parallel builder is touching. `gh` is the GitHub CLI (`gh-cli` where `gh` is not installed).

## Rules

The project's hard rules come first, exactly as you were given them. These hold in every project:

> Work only in your worktree. Never merge (only the orchestrator merges, on the owner's word), and
> never push to the default branch. Never deploy.
> Never print secrets or `.env` files. Never kill processes by name pattern; wait on your own jobs
> by PID or file. Keep clear of the files a parallel builder is touching.

Scratch files go inside the worktree, deleted before committing, or in your session's own temporary
directory; never a shared `/tmp`, where another build's files sit beside yours.

Every file the *guarded files* setting names keeps its hash: check it before you start and again
before you report. Other builds share this machine: run the tests of what you change, one file at a
time, as you work, and the *quick check* before handing over and after each review fix. Once the
review is clean, run the whole *check* once on the reviewed head (the head that carries any fixes
made after the clean round), where the project records its runs (else the gate runs it on the pushed head),
with the *extra tests* in the same heavy ticket. Every run of the *check*, the *quick check* and the
*extra tests* goes through the *heavy checks* setting where there is one; a per-file test run goes
direct. Until the review is clean the *quick check* is what proves the tree, so where there is one
the *check* never runs on code the review may still change; without one, use the *check* throughout.
Never load the machine on purpose.

## Read first

`gh issue view N --comments`, and in it any triage brief (a comment written for an agent to build
from) and every decision recorded there; the `## Building issues` section of `CLAUDE.md` (or
`AGENTS.md`), and the rest of that file; `GLOSSARY.md` where it exists, so names in code and tests
match the project's terms; and the decision records (ADRs) that bear on the change.

## Decisions

- **Engineering choices** (names, structure, where code lives, the shape of a test): make them, and
  list them in the PR body.
- **Behaviour the issue does not define** (anything a user, a customer or the data would see
  differently): STOP before building it. Report each as a fork with your recommendation.

Stop the same way when investigation shows the issue's plan will not work as written.

## Practice

- **Test first:** a failing test, seen failing for the right reason, then the code. The `tdd` skill,
  where installed, is the reference for what a good test is, with one exception: where it says to
  confirm the seams under test with the user, choose them yourself as an engineering choice and list
  them in the PR. Nobody is there to answer. A seam that decides what a user sees is a fork: stop.
- **Generated files** change only through the *generated files* setting's commands.
- **Must change together:** every area the setting pairs with your change, changed in this PR.
- **Mutation check** for every guard or rule you add, in a **scratch copy** of the tree (outside
  the worktree, deleted afterwards): undo the guard there, run the tests there, and record which
  fail. The worktree's files stay exactly as committed. A run naming more than one test file goes
  through the *heavy checks* setting where there is one, as building checks do.
- **Private copies of outside services** that a test starts (a database, a local AI service, a
  daemon) run with their own home and data in a temporary directory and no outbound network, so a
  test can never reach a live service or a paid model; the test proves the block before it relies
  on it.
- **Leftovers:** a test cleans up what it creates, even when it fails. Before reporting, look in the
  temporary directory for what your runs left and remove it; list anything left elsewhere.
- **Checks:** the tests of what you change, one file at a time, as you work; the *quick check* before
  handing over and after each review fix; then, once the review is clean, the *check* setting once
  on exactly that committed tree, and each *extra test* setting the number of times it says, in the
  same heavy ticket. A docs-only change (every changed file is Markdown, `.md`) needs no check run,
  unless the *check* itself checks Markdown.
- **Commits** end with the *sign-off* setting's lines.
- **Up to date:** before the final *check* run, rebase onto `origin/<default branch>` if it has
  moved, and regenerate generated files rather than merging them.

## The PR

Push the branch and open a DRAFT PR, or push to the existing one when you are fixing review
findings; a review fix is pushed once the *quick check* passes. Its body says what each decision
built, lists your engineering choices, gives the mutation results and the checks you ran, and ends with `Closes #N` (or
`Part of #N`) and the *sign-off* lines. The `pr` skill, where installed, shapes the rest. No bare
`@name` anywhere on GitHub.

## Report back

End with: the PR number and its head commit; each check you ran and its result, with the sha the
*check* ran on and its log path (or the project's check record path); the mutation results;
your engineering choices; the guarded files' hashes; your leftovers; and anything you stopped on. Your report is read as a claim: the session
confirms your checks on the pushed head before anything is called ready.
