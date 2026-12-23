# "Where is #N?" / "What's in flight?"

Read only; change nothing. The issues, PRs and worktrees are the whole record.

1. **Gather:**
   ```sh
   gh issue view N --comments                    # for one issue; its build-issue: comments are its history
   gh issue list --assignee @me --state open --search "build-issue in:comments" --json number,title
   gh issue list --label <approval label> --state open --json number,title,assignees   # approved
   gh pr list --author @me --state open --json number,title,headRefName,isDraft,mergeable
   git worktree list
   ```
2. **Match** each issue to its PR (`Closes #N` in the body, or the branch its latest `build-issue:`
   comment names) and each PR to its worktree (by branch).
3. **Report** one line per build: the issue by title and number, its stage (the latest
   `build-issue:` comment, and when; where it names a run's output, whether that output is finished
   and green, SKILL.md section 1 **Long runs**; [resume.md](resume.md) says where its path is), whether its approval says `merge on ready`
   (`<skill dir>/gate.sh approval N`, which only reads; for a PR with no issue,
   `gate.sh decisions P`), its PR by title and number with draft/ready and mergeable, and its
   worktree. A PR with no issue ([spec.md](spec.md)) is a build of its own: its `build-issue:`
   comments are on it, and it is reported like an issue, by its own title and number. Then the
   approved issues no build has claimed yet. Then list what does not match up: a worktree with no
   open PR, a claimed issue with no worktree, a PR whose issue was never claimed (a PR with no issue
   is not one). Say what each probably needs; do nothing about it until the owner asks.
