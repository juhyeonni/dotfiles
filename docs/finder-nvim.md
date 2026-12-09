# Open files from Finder in nvim

Double-clicking a text file in Finder opens it in nvim inside Ghostty, in a tab of a dedicated
herdr session called `edit`. The `main` session is never touched and no workspace is added; every
file is one tab of the single `edit` workspace, and the tab closes when nvim exits.

## Pieces

| File | Role |
|------|------|
| `home/dot_local/share/open-in-nvim/OpenInNvim.applescript` | Source of the applet. Its `on open` handler passes the files to the script. |
| `home/dot_local/bin/executable_open-in-nvim` | Attaches or creates the `edit` session, then opens one tab per file. |
| `home/dot_config/herdr/edit.toml.tmpl` | `config.toml` plus a hidden sidebar and a quit binding, for the `edit` session only. The script points herdr at it with `HERDR_CONFIG_PATH`. |
| `home/dot_config/herdr/scripts/executable_edit-quit.sh` | Asks, then stops the session it runs in. |
| `home/run_onchange_after_open-in-nvim.sh.tmpl` | Builds `~/Applications/OpenInNvim.app` and assigns it to the extensions with `duti`. |

## How the script works

- No client attached to `edit`: it opens a Ghostty window through Ghostty's AppleScript interface
  with the window command `herdr --session edit`. A window command skips `.zshrc`, whose
  auto-attach would otherwise connect the new window to `main`. `open -na Ghostty --args -e` did
  not start herdr at all.
- The window command is `env HERDR_CONFIG_PATH=~/.config/herdr/edit.toml herdr --session edit`, so
  the `edit` session has no sidebar (`prefix+b` still toggles it). The setting only applies when
  the session's client starts; an already open `edit` window keeps its sidebar until it is closed.
- Ghostty's `cmd+w` sends `prefix+shift+d` (close workspace). In `edit.toml` that key opens a
  popup instead (`edit-quit.sh`): `y` stops the session and the Ghostty window closes. Without
  this herdr answers closing the only workspace with a fresh blank one. The popup calls herdr
  through `$HERDR_BIN_PATH`, because the window command starts herdr with a bare `PATH`. The
  stopped session's saved layout is dropped the next time `open-in-nvim` runs.
- Each file reuses a pane that sits at a bare shell prompt (a fresh session's first tab, the blank
  tab herdr opens after the last tab closes, tabs restored after a restart). Otherwise it creates a
  tab. The pane runs `cd <dir> && nvim <file>; exit`, so quitting nvim closes the tab. The command
  is sent with `pane send-text` once the shell has set its pane title (its first prompt). Sending
  earlier reached a shell that was still starting and typed a literal `ESC[200~` paste marker
  (`zsh: bad pattern: [200~cd`).

## Extensions

Text, config, markup, schema and source files, 60 in all. The lists are `known` and `unknown` in
the build script. Start there to add or remove one.

`.sh`, `.zsh` and `.command` stay with Ghostty, which runs them. `.ts` is assigned too, although
macOS maps it to MPEG-TS video; TypeScript is the likelier file here. Files whose whole name starts
with a dot (`.gitignore`, `.envrc`, `.editorconfig`) and files without an extension (`Makefile`)
have no extension for `duti` to target, so they are not covered.

macOS has no UTI for `jsonc conf env lua vim`, and `duti` cannot target a dynamic UTI (error -50).
The applet therefore exports its own types (`local.open-in-nvim.<ext>`) for those (the `unknown` list), and `duti`
assigns them. A change in `known` or `unknown` in the build script reruns it on the next
`chezmoi apply`. LaunchServices can take a few seconds to show a new assignment in `duti -x <ext>`.

## Setup

`brew install duti` (it is in the Brewfile), then `chezmoi apply`. The first double-click may ask
for permission to control Ghostty.
