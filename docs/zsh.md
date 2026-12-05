# zsh

zsh with [Oh My Zsh](https://ohmyz.sh/) and custom plugins. Config: `home/dot_zshrc`,
`home/dot_zprofile`, `home/dot_zshenv` and `home/dot_config/zsh/rc.d/`.

## Install

`chezmoi apply` downloads Oh My Zsh and the five custom plugins (`.chezmoiexternal.toml.tmpl`) and
refreshes them weekly. They track `master`; `.zshrc` turns OMZ's own updater off so the two do not
fight over the directory. Force a refresh with `chezmoi apply --refresh-externals`.

`git` and `fzf` ship with Oh My Zsh. `fzf-tab` loads after `zsh-autosuggestions` and before
`zsh-syntax-highlighting`. `ls` is `eza` when it is installed.

## Layers

| Layer | Location | Loaded |
|-------|----------|--------|
| Core | `.zshrc` | Always |
| Optional | `.config/zsh/rc.d/*.zsh` | In numeric order; each file checks for its own target |
| Machine-local | `~/.zshrc.local` | If it exists; never in the repo |
| Machine-local env | `~/.zshenv.local` (sourced by `.zshenv`) | Secrets every zsh needs, including non-interactive ones; never in the repo |

| `rc.d` file | Does |
|-------------|------|
| `05-herdr.zsh` | Clears tmux variables inherited inside herdr panes |
| `10-langs.zsh` | Language runtimes that are installed |
| `20-cloud.zsh` | Google Cloud SDK, if installed |
| `40-claude.zsh` | `claude @name` runs Claude Code as another account ([accounts](claude-code.md#accounts)) |

On a machine with no runtimes, every `rc.d` file does nothing. Install a runtime when a project
needs it; `.zshrc` does not change.
