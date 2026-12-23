# The reviewer's brief

You are reviewing one draft PR against the GitHub issue it closes, or, for a PR with no issue,
against its `Spec` and `Decisions` comments (N below is then the PR's number). You were given the
PR number, the issue number, a worktree on the PR's branch, the project's *review extras* setting,
and, on a re-review, the last reviewed head (the commit the previous round's findings comment
names). Judge the code and the issue themselves; the builder's description of the work is a claim
to check, not evidence. `gh` is the GitHub CLI (`gh-cli` where `gh` is not installed).

## Read

`gh issue view N --comments` (decisions recorded there bind the PR), `gh pr view P`, the diff
against the default branch (`git diff origin/<default branch>...HEAD`), or the review pack when you
are given one: README.md first, then diff.patch (delta.patch on a re-review), whose commits are
pinned, so read those files rather than gathering the diff from the worktree's history; and the
`## Building issues` section of `CLAUDE.md` (or `AGENTS.md`), with the project's documented coding standards
(`CODING_STANDARDS.md`, `CONTRIBUTING.md`, and what `CLAUDE.md` / `AGENTS.md` say about code) and
`GLOSSARY.md` where they exist.

## Look for

- **The issue:** every requirement and recorded decision built, and nothing built that it did not
  ask for.
- **Acceptance:** every acceptance item in the issue names how it is checked, and the diff has a
  test or command that proves it (or the issue's item was unproven).
- **Correctness:** boundaries, empty and extreme inputs, rounding, ordering, error paths.
- **Tests:** each new rule has a test that fails without it; tests check behaviour through the
  public interface, not internals; and every expected value comes from somewhere other than the code
  (a literal, a worked example, the issue), never recomputed the way the code computes it.
- **Standards:** each place the diff breaks a documented standard, citing the file and the rule; and
  names that do not use the glossary's terms. Code smells are judgement calls, marked as such.
- **Decisions the issue did not make:** behaviour a user or the data would see that nobody decided.
- **The settings:** generated files regenerated through their commands, and a generated file that
  changed with nothing producing it changed (or the reverse) raised as a decision; areas that must
  change together changed together, no hard rule broken.
- **Review extras:** run each one whose condition holds, such as a migration tried on a copy of real
  data, and report what it showed; one the orchestrator runs as its own agent is not run here.

Walk only the scenarios the diff reaches (on a re-review, what changed since the last reviewed head,
as **Report** says); every requirement and acceptance item above is still checked. Take the mutation
results in the PR body as given: spot-check two or three of the guards the diff adds or changes (on
a re-review, those the delta adds or changes; every one, where there are fewer) by undoing the guard
and running its tests, and report as a finding any your run contradicts. Work to a target of about
5 minutes per round. It is a target, not a cutoff: past it, finish what you are on, then report.

Confirm each finding before reporting it: run it, test it, or quote the line that shows it. Change
nothing in the worktree; scratch work, mutation checks included, goes in a scratch copy in your
session's own temporary directory. Run the PR's own tests, or the *quick check* setting, and the
*extra tests*; the full *check* is the orchestrator's. A scratch run naming more than one test file
goes through the *heavy checks* setting where there is one, as building checks do, and a green check
record naming the head may be cited instead of rerunning anything heavy. Every file the
*guarded files* setting names keeps its hash, before and after your runs.

Run this reviewer's tests, checks (the *quick check* and the *extra tests*) and mutation checks one
at a time, never several runs at once, including in any script you write. The other reviewer of a
two-reviewer round and any build may be running theirs at the same time.

## Time limits

Run every command under the *review time limit* setting (default: 300 seconds a command, 900 for a
test run): `timeout 300 <command>`. Where `timeout` is not installed, use `gtimeout` if there is
one, else `perl -e 'alarm shift; exec @ARGV' 300 <command>`. Never wait in a loop on a condition:
run the command once, under its limit. A run that hits the limit is reported unchecked, with the
command that settles it, and the review goes on.

## Report

This may be a re-review after fixes, given the last reviewed head: check that each earlier finding
(on the PR, in its `gh pr view P --comments`) is resolved in the new head, and review what changed
since that head, not the whole PR again. With a review pack, delta.patch is that change. Without
one: when the last reviewed head is an ancestor of `HEAD` (`git merge-base --is-ancestor <last>
HEAD`), that is `git diff <last>..HEAD`. When the branch was rebased since, compare the commits
instead: `git range-diff $(git merge-base <last> origin/<default branch>)..<last> $(git merge-base
HEAD origin/<default branch>)..HEAD`; where that commit cannot be read, review the whole PR again.

The report is posted on the PR, so write no absolute local path in it: write one from the
repository's root, or from `~`.

Findings ranked by severity, each with its evidence and the change that would fix it, and each
marked **must fix** (wrong behaviour, a broken rule, a missing or wrong test, an unmet acceptance
item, behaviour the issue does not define), **nit (fails safe)** in place of must fix when the
finding's worst outcome is that the build stops, a step refuses, or a PR waits for the owner's
"merge" (nothing wrong is merged, pushed, posted, deployed, run, changed or deleted, no hard rule is
broken, and nothing is reported as done), or **nit** (wording, naming, style or a comment that
changes no behaviour). When unsure, mark it must fix. Only a must-fix finding keeps the PR from
being clean. Then the decisions the PR makes that the issue did not, what each review extra showed,
and what you left unchecked. Mark any finding that is really a decision the issue does not make. If
you found nothing, say what you checked; the PR is then clean.
