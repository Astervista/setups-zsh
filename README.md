# astervista-shell

A zsh + Neovim setup that installs with one command:

```sh
curl -fsSL https://setups.astervista.com/zsh/install.sh | sh
```

Options go after `sh -s --`, for example `curl -fsSL …/install.sh | sh -s -- --yes --no-nvim`.
Run `… | sh -s -- --help` for the full list.

## What it sets up

**zsh** (works with or without oh-my-zsh):

| Piece | What it does |
|---|---|
| zsh-mouse-select | Click to move the cursor, drag / double-click / triple-click to select, Shift+click to extend |
| zsh-shift-select | Shift + arrows (and Shift + Option/Ctrl + arrows) select text |
| atuin-fzf | Ctrl+R: history from atuin in fzf. Ctrl+R inside cycles all / folder / session / host, Ctrl+S shows only successful commands |
| fzf | Ctrl+T picks files, Alt+C jumps into a folder |
| fzf-tab | Tab completion in an fzf menu |
| zsh-status-bar | Bar on the last row while at the prompt, in coloured blocks (stronger colours for what matters more): user@host (or a name set with `shellkit name`), folder, git status, jobs, exit code, duration, end time |
| prompt | Optional: the robbyrussell look (`➜ folder`, red arrow after a failed command) without git, which the status bar shows, with a symbol of your choice before the arrow (`shellkit symbol`). Asked at install; defaults to keeping any other prompt you have |
| zsh-autosuggestions, zsh-syntax-highlighting | Grey suggestions while typing, coloured command line |
| man pages | Coloured through bat |
| vi / vim | Open Neovim |

**Neovim**: LazyVim, with a darker theme whose background and status-bar label colour change with the mode, a key panel on the right (wide windows, toggle with `Space u k`), and plain-text icons for fonts without Nerd Font glyphs.

Programs it installs when missing or too old: zsh, git, fzf (≥ 0.60), atuin (≥ 18), bat, fd, ripgrep, Neovim (≥ 0.12), tree-sitter (≥ 0.26.1), a C compiler. It uses Homebrew, apt, dnf, pacman, zypper or apk; when the package manager has no recent enough version, it downloads the official release into `~/.local/share/<name>/opt` and links it into `~/.local/bin`.

## Where things go

| Path | What |
|---|---|
| `~/.local/share/astervista-shell/` | The kit: `init.zsh`, its plugins, third-party plugins (`vendor/`), release downloads (`opt/`), the manifest of files it placed |
| `~/.zshrc` | One block at the end, between `# >>> astervista-shell (shell kit) >>>` and `# <<< … <<<` |
| `~/.config/astervista-shell/config.zsh` | Your settings (never overwritten): turn pieces off with `shellkit_disable=(mouse status-bar …)` |
| `~/.config/nvim/` | LazyVim configuration (only if you have none, or with your consent if you already use LazyVim) |
| `~/.config/atuin/config.toml` | Only if you don't have one |

With oh-my-zsh: if its `custom/plugins` folder already has copies of the kit's plugins, they are replaced by links to the kit's copies (originals saved in `~/.local/share/astervista-shell/backup/`), so updates reach them. Anything oh-my-zsh or your `.zshrc` already loads is not loaded twice.

## Updating and removing

Run `shellkit update` (it checks `BASE_URL/VERSION` and runs the published installer), or the same `curl … | sh` again. It installs only what is missing or too old and updates the kit's files. A file you have changed is never overwritten: the new version is saved next to it as `FILE.astervista-shell-new`.

Remove with `curl -fsSL …/install.sh | sh -s -- --uninstall`. Programs, your settings and atuin history are kept.

## Building and publishing (for the maintainer)

```
src/readme.md              user readme (Markdown; @VERSION@ and @BASE_URL@ are filled in)
src/zsh/init.zsh           loader sourced from .zshrc, and the shellkit command (@BASE_URL@ is filled in)
src/zsh/config.zsh         settings template
src/zsh/plugins/           the kit's zsh plugins
src/atuin/config.toml      default atuin settings
src/nvim/                  LazyVim starter + the kit's plugin files
install.sh.in              installer template
VERSION                    current version (semantic: MAJOR.MINOR.PATCH)
bump.sh                    raises VERSION
build.sh                   builds a version into dist/ (or --out DIR)
publish.sh                 builds and publishes into the served folder
```

**Versions** are semantic versions in the `VERSION` file (starts at `1.0.0`). Raise it for every change, then commit:

```sh
./bump.sh patch     # 1.4.2 -> 1.4.3  fixes
./bump.sh minor     # 1.4.2 -> 1.5.0  new features
./bump.sh major     # 1.4.2 -> 2.0.0  changes that break existing installs
./bump.sh 2.0.0-rc.1                # or set it explicitly
```

Builds refuse uncommitted changes (`--allow-dirty` makes a `-dirty` test build), and `publish.sh` refuses a version that is already published (`--force` replaces it).

**Publishing** on the server:

```sh
git pull
./publish.sh /path/served/at/zsh        # optional: --url https://setups.astervista.com/zsh
```

Run it as your normal user. If the publish folder isn't writable (for example root-owned because a container serves it), it builds as you and uses `sudo` only for the changes in that folder; files there end up owned by root and readable by everyone. `sudo ./publish.sh …` works too, as long as `glow` is in sudo's PATH (`/usr/bin` or `/usr/local/bin`).

`publish.sh` builds the current commit, then in the publish folder:

1. archives the version in `versions/VERSION/` (`install.sh`, `readme`, `readme.md`, the bundle). The archived `install.sh` downloads its bundle from `BASE_URL/versions/VERSION/`, so `curl -fsSL BASE_URL/versions/VERSION/install.sh | sh` keeps installing exactly that version
2. replaces the files at the top (`index.html`, `install.sh`, `readme`, `readme.md`, `VERSION`, `bundle-VERSION.tar.gz`) and removes the previous ones; `versions/` is never touched otherwise

It also keeps three kinds of small HTML pages (your web server should serve `index.html` for folder URLs):

| Page | Made by | Shows |
|---|---|---|
| `index.html` | build, replaced on each publish | current version, install and readme commands, links |
| `versions/index.html` | `publish.sh`, regenerated on each publish | every published version, newest first, with its publish date; the current one is marked |
| `versions/VERSION/index.html` | build, archived with the version | install command for that exact version, commit and date, its files and the bundle's SHA-256 |

Every `install.sh` contains its bundle's file name and SHA-256 and refuses a bundle that doesn't match.

The build needs git, tar, gzip, sed, awk, sha256sum (or shasum) and [glow](https://github.com/charmbracelet/glow), which compiles `src/readme.md` into the coloured terminal `readme` (`curl -fsSL https://setups.astervista.com/zsh/readme`).

To test without publishing: `./build.sh --allow-dirty && sh dist/install.sh --from dist/bundle-*.tar.gz`.
