# The `## Building issues` section

Every project-specific value the `relay` skills (`file-issue`, `build-issue` and `fast-track`) use comes from a
`## Building issues` section in the project's `CLAUDE.md` (or `AGENTS.md`).

## When the section or a setting is missing

Draft the section from what the repository shows: the Makefile, `package.json` scripts,
`pyproject.toml`, CI workflows, lockfiles, generated-file headers, and the project's own docs. Show
the draft to the owner to paste in, mark every value you assumed rather than found, and wait for
their answer before building. An optional setting that is absent and states no default means
"none": build without it and say nothing.

## The settings

Each is one bullet under the heading, its label in bold. Commands are written as they are run from
the repository root.

| Setting | Required | What it holds | Who uses it, default |
| :- | :- | :- | :- |
| **Check** | yes | The one command that must pass: lint, types, tests | On the PR's clean head (brief.md, SKILL.md section 5), and on the default branch: once before a deploy (deploy.md step 1), or, with no *deploy* setting, after each group of merges (after-merge.md section 2) |
| **Check records** | no | The command that answers whether a commit's tree has a green full run, such as `bun run selftest/check-record.ts <full sha>`, and where the records live: exit 0 prints the log path, and stderr names the matched commit when a commit with the same tree answered | The gate reads a record naming the head; the default-branch check asks it first (main-check.md section 1) |
| **Quick check** | no | A fast command that type-checks and runs only the tests a change can reach | Builders, and this session after its own review fixes; the *check* stands in where there is none |
| **Heavy checks** | no | A wrapper every *check*, *quick check* and *extra test* run goes through, such as a machine-wide queue: `bun run check:queue "<label>"` | Prefixed to each such run by builders, reviewers and the gate; without one, they run directly |
| **Extra tests** | no | Commands outside the check, each with how many runs in a row must pass (for a suite known to flake) | Run with the check, the stated number of times |
| **Worktree setup** | no | Commands that make a fresh worktree buildable, such as installing dependencies from the lockfile | Run once in each new worktree |
| **Protected paths** | no | Trees something live runs from, and what alone may move them (usually the deploy) | Never built in, pulled or fast-forwarded |
| **Generated files** | no | Each generated file or directory, and the command that regenerates it | The only way they change; regenerated on a conflict; counted apart from the hand-written size |
| **Must change together** | no | Areas that change in lockstep, such as two backends or a schema and its fixtures | Changed together in one PR; reaching one makes the build heavy |
| **Heavy areas** | no | Code whose change needs a background agent however small it looks, such as a scheduler or stored samples | Reaching one makes the build heavy |
| **Hard rules** | no | Rules quoted verbatim in every brief, such as services and databases a builder may not write to | Pasted word for word into the brief, ahead of the skill's own rules |
| **Branch prefixes** | no | The allowed `<type>` prefixes of branch names | Default `feat`, `fix`, `refactor`, `docs`, `chore` |
| **Review tiers** | no | What makes a build light (one review round) rather than full (up to two rounds, then the owner), and what may never count as a trivial PR that skips review | Default: light is one area, about 300 lines or fewer, no hard rule, heavy area, stored data or security |
| **Second reviewer** | no | When a full build gets two reviewers | Default in second-reviewer.md: more than 400 changed lines or more than 10 files |
| **Max parallel builds** | no | How many builds may run at once | Default 2 |
| **Mutation time limit** | no | How long a builder spends on one review fix round's mutation checks (the first build checks every guard, unlimited) | Builders (brief.md); default 20 minutes |
| **Review time limit** | no | How long one reviewer command may run | Reviewers (review.md); default 300 seconds a command, 900 for a test run |
| **Guarded files** | no | Files no build may change, each with the first 16 hex digits of its sha256 | Checked by builders, reviewers and this session before and after their runs, and after each deploy |
| **Review extras** | no | Checks the reviewer runs when a change includes something, such as a migration tried on a copy of real data | Run when the condition holds: one that needs no judgement of the code starts as its own agent beside the reviewer, the rest by the reviewer |
| **CI wait** | no | How long to wait for the PR's CI checks | Default 30 minutes |
| **Deploy** | no | The tree to deploy from, the deploy command (it does not fetch, pull or reset that tree), and the post-deploy checks to show | Only on "deploy and check"; without it there is nothing to deploy, and the default branch is checked after each group of merges instead of before a deploy |
| **Backup** | no | How to copy the data the live app holds, and how to tell that the copy is whole, such as `scripts/backup.sh` and the same number of rows | `fast-track`, before each update of the live app |
| **Smoke check** | no | What shows in a minute or two that a build is not broken, on test data: the pages or endpoints it opens, and how | `fast-track`, before each update; needed there |
| **Go live** | no | For `fast-track`: how a build outside the live tree becomes the live one, the address to check, and the way back | `fast-track`; needed there. "Deploy and check" uses *deploy* |
| **Test at once** | no | Changes that get their tests before they go live, fast track or not | `fast-track`; default: how stored data or money is written or calculated, security, permissions |
| **Fast-track limit** | no | When `fast-track` recommends wrapping up | Default 20 changes or two days |
| **Approval label** | no | The label that marks an issue approved for building | Default `ready-for-agent` (the name the `triage` skill uses) |
| **Issue template** | no | The headings an issue in this project has, or a path to a template | `file-issue` writes to it; default its own template |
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
- **Mutation time limit:** <minutes> minutes
- **Review time limit:** <seconds> a command, <seconds> a test run
- **Guarded files:** `<path>` <sha256, first 16 hex>
- **CI wait:** <minutes> minutes
- **Backup:** `<command>`; whole when <condition>
- **Smoke check:** `<command>` on <test data>: <pages or endpoints>
- **Go live:** build in `<tree>`, `<command>`; check `<address>`; back with `<command>`
- **Test at once:** <areas>
- **Fast-track limit:** <N> changes or <N> days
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
