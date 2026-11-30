# pi

[pi](https://pi.dev) is a minimal coding agent. Its config lives in `~/.pi/agent/`, next to
credentials (`auth.json`) and sessions, so only these files are managed:

| File | Source |
|------|--------|
| `settings.json` | `home/dot_pi/agent/modify_settings.json` |
| `AGENTS.md` | `home/dot_pi/agent/AGENTS.md` |

`auth.json`, `sessions/`, `models-store.json` and `npm/` stay out; pi installs `packages` into
`npm/` on its own. The herdr files below are generated, so they stay out too.

## Settings

`settings.json` is a `modify_` script, not a plain file. pi writes bookkeeping keys
(`lastChangelogVersion`, `extensionChangelogVersions`) into it, so the script merges only the managed
keys with `jq` and leaves the rest. Change a setting in the script, not in `~/.pi/agent/settings.json`;
`chezmoi re-add` does not work on `modify_` files. A key removed from the script stays in the
deployed file until deleted by hand.

pi enables only `read`, `bash`, `edit` and `write` by default. `defaultTools` turns on the built-in
`grep`, `find` and `ls` too. Check with `pi -p "list your tools"`.

- An unauthenticated `defaultProvider` / `defaultModel` falls back silently. Check with
  `pi auth check --provider <name>`.
- Global rules go in `~/.pi/agent/AGENTS.md`; a pi package cannot carry one.

## herdr

```bash
herdr integration install pi                        # ~/.pi/agent/extensions/herdr-agent-state.ts
herdr --skill > ~/.pi/agent/skills/herdr/SKILL.md   # lets pi drive herdr
```

Both files are generated; regenerate them after a herdr update (`herdr integration status` shows
the versions). With the skill, pi can open panes and start agents through the herdr CLI, but only
when the request mentions herdr.

herdr shows pi as working, done or idle. It never shows `blocked`, because pi has no approval
prompt for herdr to detect.
