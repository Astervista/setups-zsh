# astervista-shell

zsh + Neovim setup · version @VERSION@

## Install

```sh
curl -fsSL @BASE_URL@/install.sh | sh
```

Options go after `sh -s --`, for example:

```sh
curl -fsSL @BASE_URL@/install.sh | sh -s -- --yes
```

## What you get in zsh

| Key / feature | What it does |
|---|---|
| **Mouse** | Click to move the cursor; drag, double-click or triple-click to select; Shift+click extends. Hold Option (macOS) or Shift (Linux) to select earlier output |
| **Shift + arrows** | Select text on the command line; typing replaces it |
| **Ctrl+R** | History search (atuin + fzf). Ctrl+R again: all → folder → session → host. Ctrl+S: only commands that succeeded |
| **Ctrl+T / Alt+C** | Pick a file / jump into a folder |
| **Tab** | Completion in an fzf menu |
| **Status bar** | Last row while at the prompt, in coloured blocks: user@host (or a name you choose), folder, git status, jobs, exit code, duration, end time |
| **Prompt** | `✪ ➜  folder`: arrow red after a failed command, git status is in the status bar. The symbol is chosen at install or with `shellkit symbol` (stars, flowers, emoji, your own or none) |
| **Extras** | Suggestions while typing, syntax colours, coloured man pages, `vi` / `vim` open Neovim |

Change the status bar name and the prompt symbol, or update, any time with **shellkit** (Tab completes its commands and options):

- `shellkit`: menu
- `shellkit name "My laptop"`: status bar name for this user@host (`-for user@host NAME`, `-reset`, `-list`)
- `shellkit symbol ✿`: symbol before the prompt arrow (`shellkit symbol` shows the choices, `none` removes it)
- `shellkit prompt on` / `off`: the kit's prompt or your own
- `shellkit update`: update to the latest version (`-f` reinstalls the same version; installer options pass through, e.g. `shellkit update --yes`)

## What you get in Neovim (LazyVim)

| Key / feature | What it does |
|---|---|
| **Space** | Menu of every command. `Space Space` files, `Space /` search, `Space e` file tree |
| **Mode colours** | Background and status-bar label change with the mode |
| **Key panel** | Keys for the current mode on the right of wide windows. `Space u k` toggles it |
| **Plain icons** | Works without a Nerd Font (`--nerd-font` keeps the icons) |

## Installer options

| Option | Effect |
|---|---|
| **--yes** | No questions, use the defaults |
| **--name NAME** | Install name (default astervista-shell) |
| **--no-packages** | Don't install programs |
| **--no-nvim** | Leave Neovim alone |
| **--omz**, **--no-omz** | Install oh-my-zsh if missing, or don't (default: ask) |
| **--chsh** | Make zsh the login shell |
| **--prompt**, **--no-prompt** | Use the kit's prompt, or keep yours (default: ask) |
| **--symbol S** | Symbol before the prompt arrow, e.g. `--symbol ✪` (`none` for none) |
| **--uninstall** | Remove the kit |
| **--help** | Everything else |

## Settings

- `~/.config/astervista-shell/config.zsh`: turn pieces off, e.g. `shellkit_disable=(mouse status-bar)`. Pieces: fzf-tab, shift-select, mouse, atuin, status-bar, autosuggestions, syntax-highlighting, highlight-colors, manpager, vim-aliases
- the same file holds what `shellkit` sets (`shellkit_prompt_symbol`, `shellkit_prompt`), plus `shellkit_prompt_symbol_color=yellow`; status bar colours: `ZSB_COLORS[dir]="31 255"` (background, foreground, 256-colour numbers)
- `~/.config/nvim/lua/plugins/colors.lua`: background and accent colour per mode
- `~/.config/nvim/lua/plugins/key-panel.lua`: panel width and colours

## Update and remove

**Update:** run `shellkit update`, or the install command again. Files you changed are kept; the new version is saved next to them as `FILE.astervista-shell-new`.

**Remove:**

```sh
curl -fsSL @BASE_URL@/install.sh | sh -s -- --uninstall
```

Works on macOS (Homebrew) and Linux (apt, dnf, pacman, zypper, apk). Programs that a distribution only has in old versions are downloaded from their official releases into `~/.local/bin`.
