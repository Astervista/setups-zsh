# Shell kit loader, sourced from ~/.zshrc (inside the block the installer manages).
#
# Loads, in this order, skipping anything that is missing or already loaded
# (for example by oh-my-zsh or your own .zshrc):
#   fzf-tab, zsh-shift-select, zsh-mouse-select, atuin-fzf, zsh-status-bar,
#   zsh-autosuggestions, zsh-syntax-highlighting
# and sets: the prompt (if chosen at install), coloured man pages through bat,
# vi/vim -> nvim.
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

# Prompt: the robbyrussell look (arrow green or red after the last command's
# exit code, then the folder), without git, which the status bar shows. An
# optional symbol goes before the arrow. On when shellkit_prompt=1 (set by the
# installer or with: shellkit prompt on).
typeset -ga _shellkit_symbols=(✪ ★ ☆ ✦ ✧ ✯ ✰ ✶ ✷ ✿ ❀ ❁ ✾ ❃ ❋ ✽ ⚘ ❦ ◆ ● ♥ ☾ ⚡ λ ❯ ⌘ 🌸 🌼 🌻 ⭐ 🔥 🐚 🍀 🦋)
typeset -g _shellkit_own_prompt=$PROMPT
function _shellkit_prompt() {
	if [[ ${shellkit_prompt:-0} == 1 ]] && _shellkit_enabled prompt; then
		local sym=""
		[[ -n ${shellkit_prompt_symbol:-} ]] &&
			sym="%F{${shellkit_prompt_symbol_color:-yellow}}${shellkit_prompt_symbol//\%/%%}%f "
		PROMPT="${sym}%(?:%B%F{green}%1{➜%} :%B%F{red}%1{➜%} )%b%f %F{cyan}%c%f "
	else
		PROMPT=$_shellkit_own_prompt
	fi
}
setopt prompt_subst
_shellkit_prompt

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

unfunction _shellkit_source

# ------------------------------------------------------------------ shellkit command
#
#   shellkit                         menu
#   shellkit name [LABEL]            status-bar name for this user@host
#   shellkit name -for USER@HOST LABEL | -reset [USER@HOST] | -list
#   shellkit symbol [SYMBOL|none]    symbol before the prompt arrow
#   shellkit prompt on|off           the kit's prompt or your own
#   shellkit update [-f] [OPTIONS]   update to the published version
#                                    (OPTIONS go to the installer, e.g. --yes)
#
# Choices are saved in the settings file (config.zsh) and the status bar's
# names file, and apply at once.

# Set KEY='VALUE' in the settings file, replacing an existing line.
function _shellkit_conf_set() {
	local f=$_shellkit_config v=${2//\'/\'\\\'\'}
	mkdir -p ${f:h}; touch $f
	local -a lines=("${(@f)$(<$f)}")
	local -i i found=0
	for (( i = 1; i <= ${#lines}; i++ )); do
		if [[ ${lines[i]} == $1=* ]]; then lines[i]="$1='$v'"; found=1; fi
	done
	(( found )) || lines+=("$1='$v'")
	print -rl -- "${lines[@]}" >$f
	typeset -g $1=$2
}

function _shellkit_name() {
	if (( ! $+functions[_zsb_load_names] )); then
		print -u2 "shellkit: the status bar isn't loaded"; return 1
	fi
	_zsb_load_names
	local id=$_zsb_id
	case $1 in
		('')
			print -r -- "Status bar name for $id: ${_zsb_names[$id]:-$id}"
			local label
			read -r "label?New name (empty: keep, - : back to $id): "
			[[ -z $label ]] && return 0
			if [[ $label == - ]]; then unset "_zsb_names[$id]"; else _zsb_names[$id]=$label; fi ;;
		(-l|-list|--list)
			(( ${#_zsb_names} )) || { print "No names set."; return 0 }
			local k; for k in ${(ko)_zsb_names}; do print -r -- "$k -> $_zsb_names[$k]"; done
			return 0 ;;
		(-r|-reset|--reset) unset "_zsb_names[${2:-$id}]" ;;
		(-f|-for|--for)
			[[ $2 == *@* && -n $3 ]] || { print -u2 "usage: shellkit name -for USER@HOST LABEL"; return 1 }
			_zsb_names[$2]="${*[3,-1]}"; id=$2 ;;
		(*) _zsb_names[$id]="$*" ;;
	esac
	_zsb_save_names
	print -r -- "$id -> ${_zsb_names[$id]:-$id}"
}

function _shellkit_symbol() {
	local sym=$1
	if [[ -z $sym ]]; then
		local -i i
		print "Symbol before the prompt arrow (now: ${shellkit_prompt_symbol:-none}):"
		for (( i = 1; i <= ${#_shellkit_symbols}; i++ )); do
			printf '%4d %s ' $i ${_shellkit_symbols[i]}
			(( i % 9 == 0 )) && print
		done
		print "\n   0 none   or type any other symbol"
		read -r "sym?Symbol: "
		[[ -z $sym ]] && return 0
	fi
	# A number picks from the list.
	[[ $sym == <1-> ]] && (( sym <= ${#_shellkit_symbols} )) && sym=${_shellkit_symbols[sym]}
	[[ $sym == (0|none) ]] && sym=""
	_shellkit_conf_set shellkit_prompt_symbol "$sym"
	[[ ${shellkit_prompt:-0} == 1 ]] || print "note: the kit's prompt is off (shellkit prompt on)"
	_shellkit_prompt
}

# Where updates come from (filled in by the build).
typeset -g _shellkit_url=${SHELLKIT_URL:-@BASE_URL@}

function _shellkit_get() { # URL
	if (( $+commands[curl] )); then command curl -fsSL --retry 2 $1
	elif (( $+commands[wget] )); then command wget -qO- $1
	else print -u2 "shellkit: need curl or wget"; return 1
	fi
}

function _shellkit_update() {
	local -i force=0
	[[ $1 == (-f|--force) ]] && { force=1; shift }
	local cur=$(<$SHELLKIT_HOME/VERSION 2>/dev/null) new
	new=$(_shellkit_get $_shellkit_url/VERSION) && [[ -n $new ]] || {
		print -u2 "shellkit: can't reach $_shellkit_url"; return 1
	}
	new=${new//[[:space:]]/}
	if [[ $new == $cur ]] && (( ! force )); then
		print "$SHELLKIT_NAME $cur is up to date (shellkit update -f reinstalls it)"
		return 0
	fi
	print "Updating $SHELLKIT_NAME ${cur:-?} -> $new"
	local tmp
	tmp=$(mktemp "${TMPDIR:-/tmp}/shellkit-install.XXXXXX") || return 1
	if ! _shellkit_get $_shellkit_url/install.sh >$tmp || [[ ! -s $tmp ]]; then
		rm -f $tmp; print -u2 "shellkit: download failed: $_shellkit_url/install.sh"; return 1
	fi
	sh $tmp --name $SHELLKIT_NAME "$@"
	local -i st=$?
	rm -f $tmp
	(( st )) && return st
	local yn
	read -q "yn?Reload this shell now? [y/N] " && { print; exec zsh }
	print
	print "Open a new terminal (or run: exec zsh) to use the new version."
}

function shellkit() {
	emulate -L zsh
	case $1 in
		(name) shift; _shellkit_name "$@" ;;
		(symbol) shift; _shellkit_symbol "$@" ;;
		(prompt)
			case $2 in
				(on) _shellkit_conf_set shellkit_prompt 1 ;;
				(off) _shellkit_conf_set shellkit_prompt 0 ;;
				(*) print -u2 "usage: shellkit prompt on|off"; return 1 ;;
			esac
			_shellkit_prompt ;;
		(update) shift; _shellkit_update "$@" ;;
		(help|-h|--help)
			print "usage: shellkit [name [LABEL|-for USER@HOST LABEL|-reset [USER@HOST]|-list]"
			print "                | symbol [SYMBOL|none] | prompt on|off"
			print "                | update [-f] [installer options, e.g. --yes --no-nvim]]"
			print "Settings: $_shellkit_config" ;;
		('')
			local c
			print "shellkit $SHELLKIT_NAME $(<$SHELLKIT_HOME/VERSION 2>/dev/null)"
			local name="(status bar off)" prm="your own"
			(( $+functions[_zsb_load_names] )) && { _zsb_load_names; name=${_zsb_names[$_zsb_id]:-$_zsb_id} }
			[[ ${shellkit_prompt:-0} == 1 ]] && prm="the kit's (➜ folder)"
			print "  1  status bar name    $name"
			print "  2  prompt symbol      ${shellkit_prompt_symbol:-none}"
			print "  3  prompt             $prm"
			print "  4  update             from $_shellkit_url"
			read -r "c?Change [1-4, empty: nothing]: "
			case $c in
				(1) _shellkit_name ;;
				(2) _shellkit_symbol ;;
				(3) if [[ ${shellkit_prompt:-0} == 1 ]]; then shellkit prompt off; else shellkit prompt on; fi ;;
				(4) _shellkit_update ;;
			esac ;;
		(*) print -u2 "shellkit: unknown command '$1' (shellkit help)"; return 1 ;;
	esac
}

# Tab completion for shellkit.
function _shellkit_complete() {
	local -a cmds=(
		'name:status bar name for this user@host'
		'symbol:symbol before the prompt arrow'
		'prompt:use the kit'"'"'s prompt or your own'
		'update:update to the published version'
		'help:show usage'
	)
	if (( CURRENT == 2 )); then
		_describe -t commands 'shellkit command' cmds
		return
	fi
	local -a ids
	case ${words[2]} in
		(name)
			if (( CURRENT == 3 )); then
				local -a opts=('-for:name for another user@host' '-reset:back to user@host' '-list:list the names set')
				_describe -t options 'option or new name' opts
			elif [[ ${words[3]} == -(for|reset) ]] && (( CURRENT == 4 )); then
				(( $+functions[_zsb_load_names] )) && { _zsb_load_names; ids=(${(k)_zsb_names} $_zsb_id) }
				_wanted hosts expl 'user@host' compadd -- ${(u)ids}
			fi ;;
		(symbol)
			(( CURRENT == 3 )) && _wanted symbols expl 'symbol' compadd -- none $_shellkit_symbols ;;
		(prompt)
			(( CURRENT == 3 )) && _wanted values expl 'prompt' compadd on off ;;
		(update)
			_arguments -s \
				'(-f --force)'{-f,--force}'[reinstall even if up to date]' \
				'(-y --yes)'{-y,--yes}'[don'"'"'t ask: accept the defaults]' \
				'--no-packages[don'"'"'t install or upgrade programs]' \
				'--no-nvim[don'"'"'t set up the Neovim configuration]' \
				'(--no-nerd-font)--nerd-font[keep LazyVim'"'"'s Nerd Font icons]' \
				'(--nerd-font)--no-nerd-font[plain-text icons]' \
				'(--no-omz)--omz[install oh-my-zsh if missing]' \
				'(--omz)--no-omz[don'"'"'t install oh-my-zsh]' \
				'(--no-chsh)--chsh[make zsh the login shell]' \
				'(--chsh)--no-chsh[don'"'"'t change the login shell]' \
				'(--no-prompt)--prompt[use the kit'"'"'s prompt]' \
				'(--prompt)--no-prompt[keep your own prompt]' \
				'--symbol[symbol before the prompt arrow]:symbol:(none $_shellkit_symbols)' ;;
	esac
}
(( $+functions[compdef] )) && compdef _shellkit_complete shellkit
