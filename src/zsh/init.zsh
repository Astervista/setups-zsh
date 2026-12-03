# Shell kit loader, sourced from ~/.zshrc (inside the block the installer manages).
#
# Loads, in this order, skipping anything that is missing or already loaded
# (for example by oh-my-zsh or your own .zshrc):
#   fzf-tab, zsh-shift-select, zsh-mouse-select, atuin-fzf, zsh-status-bar,
#   zsh-autosuggestions, zsh-syntax-highlighting
# and sets: coloured man pages through bat, vi/vim -> nvim.
#
# To turn pieces off, edit the config file next to the kit's settings:
#   ${XDG_CONFIG_HOME:-~/.config}/<kit name>/config.zsh

[[ -o interactive ]] || return 0

# Where this file lives (~/.local/share/<kit name>) and the kit's name.
typeset -g SHELLKIT_HOME=${${(%):-%x}:A:h}
typeset -g SHELLKIT_NAME=${SHELLKIT_HOME:t}

# Release binaries installed by the kit go to ~/.local/bin.
[[ :$PATH: == *:$HOME/.local/bin:* ]] || path=($HOME/.local/bin $path)

typeset -ga shellkit_disable=()
typeset -g _shellkit_config=${XDG_CONFIG_HOME:-$HOME/.config}/$SHELLKIT_NAME/config.zsh
[[ -r $_shellkit_config ]] && source $_shellkit_config

function _shellkit_enabled() { (( ! ${shellkit_disable[(Ie)$1]} )) }

# Source the first existing plugin file among the candidates.
function _shellkit_source() {
	local f
	for f in "$@"; do
		if [[ -r $f ]]; then
			source $f
			return 0
		fi
	done
	return 1
}

typeset -g _shellkit_vendor=$SHELLKIT_HOME/vendor
typeset -g _shellkit_plugins=$SHELLKIT_HOME/zsh/plugins

# Completion system (oh-my-zsh already does this).
if (( ! $+functions[compdef] )); then
	autoload -Uz compinit
	compinit -d ${XDG_CACHE_HOME:-$HOME/.cache}/zcompdump-$ZSH_VERSION
fi

# fzf-tab: fzf menu for Tab completion. Must come after compinit.
if _shellkit_enabled fzf-tab && (( $+commands[fzf] )) && (( ! $+functions[fzf-tab-complete] )); then
	_shellkit_source $_shellkit_vendor/fzf-tab/fzf-tab.plugin.zsh
fi

# Shift + arrows to select text on the command line.
if _shellkit_enabled shift-select && (( ! $+functions[shift-select::select-and-invoke] )); then
	_shellkit_source $_shellkit_vendor/zsh-shift-select/zsh-shift-select.plugin.zsh
fi

# Mouse: click to move the cursor, drag to select.
if _shellkit_enabled mouse && (( ! $+functions[_zms_mouse] )); then
	_shellkit_source $_shellkit_plugins/zsh-mouse-select/zsh-mouse-select.plugin.zsh
fi

# Ctrl+R: atuin history in fzf (also enables fzf's Ctrl+T / Alt+C).
if _shellkit_enabled atuin && (( ! $+functions[_atuin_fzf_history] )); then
	_shellkit_source $_shellkit_plugins/atuin-fzf/atuin-fzf.plugin.zsh
fi

# Status bar on the last row while at the prompt.
if _shellkit_enabled status-bar && (( ! $+functions[_zsb_precmd] )); then
	_shellkit_source $_shellkit_plugins/zsh-status-bar/zsh-status-bar.plugin.zsh
fi

# Grey suggestions from history while typing.
if _shellkit_enabled autosuggestions && (( ! $+functions[_zsh_autosuggest_start] )); then
	_shellkit_source $_shellkit_vendor/zsh-autosuggestions/zsh-autosuggestions.plugin.zsh
fi

# Syntax highlighting: must be loaded last.
if _shellkit_enabled syntax-highlighting && (( ! $+functions[_zsh_highlight] )); then
	_shellkit_source $_shellkit_vendor/zsh-syntax-highlighting/zsh-syntax-highlighting.plugin.zsh
fi
if _shellkit_enabled highlight-colors && (( $+ZSH_HIGHLIGHT_STYLES )); then
	ZSH_HIGHLIGHT_STYLES[suffix-alias]=fg=#2effb2,bold
	ZSH_HIGHLIGHT_STYLES[precommand]=fg=#2effb2,bold
	ZSH_HIGHLIGHT_STYLES[command]=fg=#2effb2,bold
	ZSH_HIGHLIGHT_STYLES[arg0]=fg=#2effb2
	ZSH_HIGHLIGHT_STYLES[reserved-word]=fg=#e72
	ZSH_HIGHLIGHT_STYLES[commandseparator]=fg=#bbb
	ZSH_HIGHLIGHT_STYLES[path]=fg=#fdf,underline
	ZSH_HIGHLIGHT_STYLES[path_pathseparator]=fg=#a8a,underline
	ZSH_HIGHLIGHT_STYLES[single-hyphen-option]=fg=#aaa
	ZSH_HIGHLIGHT_STYLES[double-hyphen-option]=fg=#888
	ZSH_HIGHLIGHT_STYLES[single-quoted-argument]=fg=#fff587
	ZSH_HIGHLIGHT_STYLES[double-quoted-argument]=fg=#fff587
	ZSH_HIGHLIGHT_STYLES[single-quoted-argument-unclosed]=fg=#ada974
	ZSH_HIGHLIGHT_STYLES[double-quoted-argument-unclosed]=fg=#ada974
	ZSH_HIGHLIGHT_STYLES[redirection]=fg=#63b9ff,bold
fi

# Coloured man pages through bat (called batcat on Debian/Ubuntu).
if _shellkit_enabled manpager && (( $+commands[col] )); then
	if (( $+commands[bat] )); then
		export MANPAGER="sh -c 'col -bx | bat -l man -p'"
		export MANROFFOPT="-c"
	elif (( $+commands[batcat] )); then
		export MANPAGER="sh -c 'col -bx | batcat -l man -p'"
		export MANROFFOPT="-c"
		alias bat=batcat
	fi
fi

# Neovim as the editor.
if _shellkit_enabled vim-aliases && (( $+commands[nvim] )); then
	alias vi=nvim
	alias vim=nvim
	export EDITOR=nvim
	export VISUAL=nvim
fi

unfunction _shellkit_source _shellkit_enabled
