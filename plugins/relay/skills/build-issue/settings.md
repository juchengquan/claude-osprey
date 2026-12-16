# The `## Building issues` section

Every project-specific value the `relay` skills (`file-issue` and `build-issue`) use comes from a `## Building issues` section
in the project's `CLAUDE.md` (or `AGENTS.md`). The owner writes it; the skill only reads it.

## When the section or a setting is missing

Draft the section from what the repository shows: the Makefile, `package.json` scripts,
`pyproject.toml`, CI workflows, lockfiles, generated-file headers, and the project's own docs. Show
the draft to the owner to paste in, mark every value you assumed rather than found, and wait for
their answer before building. An optional setting that is absent and states no default means
"none": build without it and say nothing.

## The settings

Each is one bullet under the heading, its label in bold. Commands are written as they are run from
the repository root.

| Setting | Required | What it holds | How the skill uses it |
| :- | :- | :- | :- |
| **Check** | yes | The one command that must pass: lint, types, tests | Run once after review is clean, on the clean head (the reviewed head plus any fixes made after the clean round), through *Heavy checks* where set: by the builder where the project records its runs, else by the gate once on the pushed head. Run once more on the default branch after each group of at most three merges that landed under one owner instruction (after-merge.md section 2, docs-only and not-run included). The gate confirms a recorded run rather than repeating it, and so does the default-branch run: ask the *Check records* command first — a green record for the group's last merge commit, or for a commit with the same tree, skips the run (after-merge.md section 2) |
| **Check records** | no | The command that answers whether a commit's tree has a green full run, such as `bun run selftest/check-record.ts <full sha>`, and where the records live: exit 0 prints the log path, and stderr names the matched commit when a commit with the same tree answered | Asked before the default-branch check's run: green for the group's last merge commit, or for a commit with the same tree, is the evidence and skips it. The gate still reads a record naming the head (SKILL.md section 5, step 3). `<checked head>` is the matched commit the command names on stderr, or the asked head when its own record answered; the record path is the project's records file for that commit (where the command prints only the log, the log's file name leads with that commit's full sha) |
| **Quick check** | no | A fast command that type-checks and runs only the tests a change can reach | Run by builders before handing over and after each review fix, and by this session after its own review fixes, with the tests of what they change run per file as they work; the *check* stands in where there is none |
| **Heavy checks** | no | A wrapper every *check*, *quick check* and *extra test* run goes through, such as a machine-wide queue: `bun run check:queue "<label>"` | Prefixed to each such run by builders, reviewers and the gate; without one, they run directly |
| **Extra tests** | no | Commands outside the check, each with how many runs in a row must pass (for a suite known to flake) | Run with the check, the stated number of times |
| **Worktree setup** | no | Commands that make a fresh worktree buildable, such as installing dependencies from the lockfile | Run once in each new worktree |
| **Protected paths** | no | Trees something live runs from, and what alone may move them (usually the deploy) | Never built in, pulled or fast-forwarded |
| **Generated files** | no | Each generated file or directory, and the command that regenerates it | The only way they change; on a conflict they are regenerated, never hand-merged |
| **Must change together** | no | Areas that change in lockstep, such as two backends or a schema and its fixtures | A change to one carries the other in the same PR; reaching one makes the build heavy |
| **Heavy areas** | no | Code whose change needs a background agent however small it looks, such as a scheduler or stored samples | A build that reaches one goes to an agent; a light build that reaches one stops and is handed over |
| **Hard rules** | no | Rules quoted verbatim in every brief, such as services and databases a builder may not write to | Pasted word for word into the brief, ahead of the skill's own rules |
| **Branch prefixes** | no | The allowed `<type>` prefixes of branch names | Defaults to `feat`, `fix`, `refactor`, `docs`, `chore` |
| **Review tiers** | no | What makes a build light (one review round) rather than full (up to two rounds, then the owner), and what may never count as a trivial PR that skips review | Set when a build starts; defaults to one area, about 300 lines or fewer, no hard rule, heavy area, stored data or security |
| **Second reviewer** | no | When a full build gets two reviewers | A missing bullet uses this default: more than 400 changed lines (additions plus deletions) or more than 10 files changed, counted on the head as first pushed when review starts with `git diff --numstat origin/<default branch>...HEAD` over paths not under the *Generated files* setting — sum the first two columns for changed lines (a `-` for a binary file counts as 0) and count those paths as files changed (a binary file still counts). While that build is over the threshold, every round uses two reviewers in parallel on the same head with distinct briefs, and both reports together count as one round |
| **Max parallel builds** | no | How many builds may run at once | Defaults to 2; a build holds its slot until its gate check on its own head is green, or until it stops, fails or merges, and a further approved issue waits |
| **Guarded files** | no | Files no build may change, each with the first 16 hex digits of its sha256 | Checked by builders, reviewers and this session before and after their runs, and after each deploy |
| **Review extras** | no | Checks the reviewer runs when a change includes something, such as a migration tried on a copy of real data | Run by the second agent at the gate when the condition holds |
| **CI wait** | no | How long to wait for the PR's CI checks | Waited on before "ready" when the PR has checks; defaults to 30 minutes |
| **Deploy** | no | The tree to deploy from, the deploy command (it does not fetch, pull or reset that tree), and the post-deploy checks to show | Used only on "deploy and check"; without it there is nothing to deploy |
| **Approval label** | no | The label that marks an issue approved for building | Added on approval; defaults to `ready-for-agent` (the name the `triage` skill uses) |
| **Issue template** | no | The headings an issue in this project has, or a path to a template | `file-issue` writes to it; defaults to its own template |
| **Sign-off** | no | Lines that end every commit message and PR body | Appended as given |

A hard rule is only as strong as the agent's attention to it. Where the project wants one enforced
in Claude Code, hooks can block the command outright; the `git-guardrails-claude-code` skill sets
them up for git (pushes, hard resets, forced deletes).

## Template

```markdown
## Building issues

Issues are filed, built, merged and deployed through the `relay` skills (`file-issue`,
`build-issue`; from juchengquan/claude-osprey).

- **Check:** `<command>`
- **Check records:** `<command reading a record for a full sha>`; records at `<path pattern>`
- **Quick check:** `<command>`
- **Heavy checks:** `<wrapper>` (e.g. `bun run check:queue "<label>"`)
- **Extra tests:** `<command>`, <N> runs in a row
- **Worktree setup:** `<command>`; `<command>`
- **Protected paths:** `<path>`: <what runs from it>; only `<deploy command>` moves it
- **Generated files:** `<path>` via `<command>`
- **Must change together:** `<area>` and `<area>`
- **Heavy areas:** `<path>`
- **Hard rules:**
  > <rule, quoted exactly as builders must read it>
- **Branch prefixes:** `feat`, `fix`, `refactor`, `docs`, `chore`
- **Review extras:** when <condition>, <check>
- **Review tiers:** light is <rule>; everything else is full
- **Second reviewer:** when <condition>
- **Max parallel builds:** <N>
- **Guarded files:** `<path>` <sha256, first 16 hex>
- **CI wait:** <minutes> minutes
- **Approval label:** `ready-for-agent`
- **Issue template:** <headings, or a path>
- **Deploy:** from `<tree>`, `<command>`; then show:
  - <check>
- **Sign-off:** <lines>
```

## Example

```markdown
## Building issues

Issues are filed, built, merged and deployed through the `relay` skills (`file-issue`,
`build-issue`; from juchengquan/claude-osprey).

- **Check:** `make check`
- **Check records:** `bin/check-record <full sha>`, records at `.cache/checks/<full sha>.json`; exit 0 prints the log path, and stderr names the matched commit when another commit with the same tree answered
- **Quick check:** `make quick` (types, and the tests of the files changed since `origin/main`)
- **Extra tests:** `npm --prefix web test`, 3 runs in a row (the jsdom suite flakes under load)
- **Worktree setup:** `npm ci`; `uv sync --locked`
- **Protected paths:** `~/srv/shop`: the live site runs from it; only `make deploy` moves it
- **Generated files:** `web/dist` via `make build-ui`; `api/openapi.json` via `make openapi`
- **Must change together:** the API's routes and `web/src/api.ts`
- **Heavy areas:** `api/billing/`
- **Hard rules:**
  > No requests to the live API at localhost:8080 other than GET. Open the live database only
  > read-only (`sqlite3 -readonly`).
- **Review extras:** when the PR adds a migration, run it on a fresh backup of the live database
  and compare every row before and after
- **Deploy:** from `~/srv/shop`, `make deploy`; then show:
  - `/health` answering ok, and the service's start time later than the deploy
  - the page on the real URL with no console errors
- **Sign-off:** `Co-Authored-By: <the agent's attribution line>`
```
