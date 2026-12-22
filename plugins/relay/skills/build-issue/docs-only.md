# Docs-only changes

A change is **docs-only** when every file it changes is Markdown (`.md`) and the project's *check*
does not itself check Markdown (a lint, a link check). Where the *check* does, nothing is docs-only:
the check runs as usual.

- **A docs-only PR** (SKILL.md section 5): item 3 needs no run; say so. It is still reviewed by its
  tier. At item 5, `<where>` is `docs-only`, and the ready comment says `check not run (docs-only)`.
- **A docs-only group** (no *deploy* setting; [after-merge.md](after-merge.md) section 2): when
  every file changed from the pre-group head (`<first merge>^1`) through the group's last landing is
  docs-only (compare with `git diff --name-only --no-renames <first merge>^1 <last commit>`), skip
  the group check.
- **A docs-only commit** in the search after a red ([main-check.md](main-check.md) section 3) is
  skipped.
- **A docs-only tip** ([deploy.md](deploy.md) step 1): a tip that differs from the nearest checked
  commit below it only in docs-only changes (compare with
  `git diff --name-only --no-renames <checked commit> <tip>`) is exempt from the check.
