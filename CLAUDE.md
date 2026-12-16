# claude-osprey

Plugins for Claude Code, built and merged through the `relay` skills in `plugins/relay`.

## Building issues

Issues here are filed, built and merged through the relay skills in `plugins/relay`.

- **Check:** `bash tools/validate.sh` (marketplace and every plugin validate; the skills CLI
  lists every skill; every changed plugin has a new version).
- **Extra tests:** none required. `bash plugins/relay/tests/dry-run.sh` (the default set, about
  $3 of real model calls; `--list` names the opt-in scenarios, about $0.50–1 each) runs only on
  the owner's word. A change to relay's behaviour comes with a dry-run scenario that shows it.
- **Worktree setup:** none.
- **Protected paths:** none; the installed copy under `~/.claude/plugins/cache/` is never edited.
- **Hard rules:**
  > A dry run makes real, paid model calls: never more than one at a time, and never without
  > the owner's word in that conversation.
  > No test or dry run reaches GitHub: they use the stand-in `gh` fixture and a scratch
  > repository in a temporary directory.
  > Every change to a plugin bumps its `.claude-plugin/plugin.json` version; `tools/validate.sh`
  > passes before a push.
  > Never edit `~/.claude/settings.json`, the plugin cache under `~/.claude/plugins/cache/`, or
  > an installed plugin; never install plugins.
- **Review tiers:** light is about 300 lines or fewer that change no `SKILL.md` instruction and
  no test expectation (README, comments, examples); everything else is full.
- **Approval label:** ready-for-agent.
- **Max parallel builds:** 2.
- **Sign-off:** `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`
