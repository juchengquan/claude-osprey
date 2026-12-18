# claude-osprey

Plugins for Claude Code.

## Building issues

Issues here are filed, built and merged through the relay skills in `plugins/relay`.

- **Check:** `bash tools/validate.sh`: the marketplace and every plugin validate, the skills CLI
  lists every skill, every changed plugin has a new version, and every
  `plugins/*/tests/*.test.sh` passes.
- **Extra tests:** none.
- **Worktree setup:** none.
- **Protected paths:** none.
- **Hard rules:**
  > Every change to a plugin bumps its `.claude-plugin/plugin.json` version; `tools/validate.sh`
  > passes before a push.
  > Never edit `~/.claude/settings.json`, the plugin cache under `~/.claude/plugins/cache/`, or
  > an installed plugin; never install plugins.
- **Review tiers:** light is about 300 lines or fewer that leave every instruction and test
  expectation unchanged in any file, `SKILL.md` included (wording, comments, examples, README,
  added tests): an agent following the old and the new text would act the same. Everything else,
  and anything in doubt, is full. A change to a skill instruction is never a trivial PR.
- **Approval label:** `ready-for-agent`
- **Max parallel builds:** 2
- **Sign-off:** `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`
