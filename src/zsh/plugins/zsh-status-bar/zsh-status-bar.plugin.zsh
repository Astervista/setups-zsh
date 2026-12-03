# zsh-status-bar: a bar on the last row of the window while zsh waits for a command.
#
#   left:   current folder · git branch, ahead/behind, staged/changed/untracked/conflicts
#   right:  background jobs · exit code of the last command · its duration · when it ended
#
# The bar is drawn only while the command line is being edited and is erased
# before a command runs, so programs always get the whole window. When the
# command line itself reaches the last row, the bar steps aside until there is
# room again. Git status is computed in the background.

[[ -o interactive ]] || return 0
zmodload zsh/datetime 2>/dev/null

typeset -gi _zsb_shown=0 _zsb_r0=1 _zsb_c0=1 _zsb_maxrow=0 _zsb_busy=0 _zsb_tick_fd=0
typeset -gi _zsb_need_sync=1 _zsb_running=0 _zsb_git_fd=0 _zsb_exit=-1
typeset -gF _zsb_start=0 _zsb_dur=-1
typeset -g _zsb_end= _zsb_git=

# ---------------------------------------------------------------- data

function _zsb_preexec() {
	_zsb_start=$EPOCHREALTIME
	_zsb_running=1
}

function _zsb_precmd() {
	local -i st=$?
	if (( _zsb_running )); then
		_zsb_exit=$st
		_zsb_dur=$(( EPOCHREALTIME - _zsb_start ))
		_zsb_end=$(strftime %H:%M:%S $EPOCHSECONDS)
		_zsb_running=0
	fi
	# After Ctrl+C the line editor may not have erased the bar.
	(( _zsb_shown )) && _zsb_erase
	# Make sure the prompt is not on the last row, so the bar has room below it.
	# (IND moves down and scrolls if needed, keeping the column; then go back up.)
	print -n '\eD\e[A' > /dev/tty
	_zsb_need_sync=1
	_zsb_git_start
}

function _zsb_git_start() {
	if (( _zsb_git_fd )); then
		zle -F $_zsb_git_fd 2>/dev/null
		exec {_zsb_git_fd}<&-
		_zsb_git_fd=0
	fi
	exec {_zsb_git_fd}< <(GIT_OPTIONAL_LOCKS=0 command git status --porcelain=v2 --branch 2>/dev/null)
	zle -F -w $_zsb_git_fd _zsb_git_done
}

function _zsb_git_done() {
	emulate -L zsh
	local fd=$1 out line head= oid=
	local -i ahead=0 behind=0 staged=0 changed=0 untracked=0 conflicts=0
	(( fd == _zsb_git_fd )) || { zle -F $fd 2>/dev/null; return 0 }
	out=$(command cat <&$fd)
	zle -F $fd 2>/dev/null
	exec {fd}<&- 2>/dev/null
	_zsb_git_fd=0
	for line in ${(f)out}; do
		case $line in
			('# branch.head '*) head=${line#\# branch.head } ;;
			('# branch.oid '*)  oid=${line#\# branch.oid } ;;
			('# branch.ab '*)
				local ab=${line#\# branch.ab }
				ahead=${${ab%% *}#+}; behind=${${ab##* }#-} ;;
			([12]' '*)
				[[ ${line[3]} != . ]] && (( staged++ ))
				[[ ${line[4]} != . ]] && (( changed++ )) ;;
			('u '*) (( conflicts++ )) ;;
			('? '*) (( untracked++ )) ;;
		esac
	done
	if [[ -z $head ]]; then
		_zsb_git=
	else
		[[ $head == '(detached)' ]] && head="@${oid[1,7]}"
		local s="%F{114}⎇ $head%f"
		(( ahead ))     && s+=" %F{117}↑$ahead%f"
		(( behind ))    && s+=" %F{117}↓$behind%f"
		(( conflicts )) && s+=" %F{203}!$conflicts%f"
		(( staged ))    && s+=" %F{114}+$staged%f"
		(( changed ))   && s+=" %F{179}~$changed%f"
		(( untracked )) && s+=" %F{245}?$untracked%f"
		(( !conflicts && !staged && !changed && !untracked )) && s+=" %F{114}✓%f"
		_zsb_git=$s
	fi
	_zsb_busy=1
	_zsb_update 0
	_zsb_busy=0
}
zle -N _zsb_git_done

function _zsb_fmt_dur() {
	local -F d=$1
	local -i s=$d ms=$(( d * 1000 ))
	if (( d < 1 )); then REPLY="${ms}ms"
	elif (( s < 60 )); then REPLY=$(printf '%.1fs' $d)
	elif (( s < 3600 )); then REPLY=$(printf '%dm%02ds' $(( s / 60 )) $(( s % 60 )))
	else REPLY=$(printf '%dh%02dm' $(( s / 3600 )) $(( s % 3600 / 60 )))
	fi
}

# Build the bar for the current width. REPLY = escape sequence string.
function _zsb_render() {
	emulate -L zsh
	local -i width=$(( COLUMNS - 1 ))
	local dir git=$_zsb_git
	local -a right
	local -i njobs=${#jobstates}
	(( njobs )) && right+=("%F{141}⚙ $njobs job$( (( njobs > 1 )) && print s)%f")
	if (( _zsb_exit >= 0 )); then
		if (( _zsb_exit == 0 )); then
			right+=("%F{114}✔ 0%f")
		else
			local sig=
			(( _zsb_exit > 128 && _zsb_exit - 127 <= ${#signals} )) && sig=" ${signals[_zsb_exit - 127]}"
			right+=("%F{203}✘ $_zsb_exit$sig%f")
		fi
		_zsb_fmt_dur $_zsb_dur
		if (( _zsb_dur >= 5 )); then right+=("%F{179}$REPLY%f"); else right+=("$REPLY"); fi
		right+=("ended $_zsb_end")
	fi

	# Measure without colour codes.
	local sep=' │ ' rtext lw rw
	rtext=${(pj: │ :)right}
	local plain_r=${(S)rtext//\%F\{<->\}} ; plain_r=${plain_r//\%f}
	local plain_g=${(S)git//\%F\{<->\}} ; plain_g=${plain_g//\%f}
	dir=${(%):-%~}
	rw=${(m)#plain_r}
	local ident=${_zsb_names[$_zsb_id]:-$_zsb_id}
	local -i iw=$(( ${(m)#ident} + 3 ))
	# Fit: shorten the folder from the left, then drop the git part, the right side, the name.
	local -i avail=$(( width - 2 - iw - rw - (rw ? 3 : 0) - (${#plain_g} ? ${(m)#plain_g} + 3 : 0) ))
	if (( avail < 8 && ${#plain_g} )); then
		git= plain_g=
		avail=$(( width - 2 - iw - rw - (rw ? 3 : 0) ))
	fi
	if (( avail < 8 && rw )); then
		rtext= plain_r= rw=0
		avail=$(( width - 2 - iw ))
	fi
	if (( avail < 8 )); then
		ident= iw=0
		avail=$(( width - 2 ))
	fi
	if (( ${(m)#dir} > avail )); then
		dir="…${dir[-$(( avail > 1 ? avail - 1 : 1 )),-1]}"
	fi
	local left="%F{75}%B${dir//\%/%%}%b%f"
	[[ -n $git ]] && left+=" %F{240}│%f $git"
	local plain_l="$dir${plain_g:+ │ $plain_g}"
	if [[ -n $ident ]]; then
		local icol=180
		(( EUID == 0 )) && icol=203   # root in red
		left="%F{$icol}${ident//\%/%%}%f %F{240}│%f $left"
		plain_l="$ident │ $plain_l"
	fi
	local -i pad=$(( width - 2 - ${(m)#plain_l} - rw ))
	(( pad < 1 )) && pad=1
	REPLY=$'\e[0m\e[48;5;236m\e[38;5;250m\e[2K '"${(%)left}"$'\e[48;5;236m\e[38;5;250m'"${(l:pad:: :)}${(%)rtext}"$'\e[0m'
}

# ---------------------------------------------------------------- user@host name

typeset -g _zsb_names_file=${XDG_CONFIG_HOME:-$HOME/.config}/zsh-status-bar/names
typeset -gA _zsb_names

function _zsb_load_names() {
	_zsb_names=()
	[[ -r $_zsb_names_file ]] || return
	local key val
	while IFS=$'\t' read -r key val; do
		[[ -n $key && $key != \#* ]] && _zsb_names[$key]=$val
	done < $_zsb_names_file
}

function _zsb_save_names() {
	mkdir -p ${_zsb_names_file:h}
	local key
	{
		print -r -- "# user@host<TAB>label, managed by: statusbar-name"
		for key in ${(ko)_zsb_names}; do
			print -r -- "$key"$'\t'"$_zsb_names[$key]"
		done
	} > $_zsb_names_file
}

typeset -g _zsb_id="${USER:-$(id -un)}@${HOST%%.*}"

# statusbar-name                     show the current name
# statusbar-name LABEL               set a label for this user@host
# statusbar-name -for USER@HOST LABEL  set a label for another user@host
# statusbar-name -reset [USER@HOST]  go back to showing user@host
# statusbar-name -list               list all labels
function statusbar-name() {
	emulate -L zsh
	_zsb_load_names
	local id=$_zsb_id
	case $1 in
		('')
			print -r -- "$id -> ${_zsb_names[$id]:-$id}" ;;
		(-l|-list|--list)
			local key
			(( ${#_zsb_names} )) || { print "No labels set."; return }
			for key in ${(ko)_zsb_names}; do print -r -- "$key -> $_zsb_names[$key]"; done ;;
		(-r|-reset|--reset)
			local target=${2:-$id}
			unset "_zsb_names[$target]"
			_zsb_save_names
			print -r -- "$target -> $target" ;;
		(-f|-for|--for)
			[[ $2 == *@* && -n $3 ]] || { print -u2 "usage: statusbar-name -for USER@HOST LABEL"; return 1 }
			_zsb_names[$2]="${*[3,-1]}"
			_zsb_save_names
			print -r -- "$2 -> ${_zsb_names[$2]}" ;;
		(-h|-help|--help)
			print "usage: statusbar-name [LABEL | -for USER@HOST LABEL | -reset [USER@HOST] | -list]" ;;
		(*)
			_zsb_names[$id]="$*"
			_zsb_save_names
			print -r -- "$id -> $*" ;;
	esac
}

_zsb_load_names

# ---------------------------------------------------------------- drawing

function _zsb_erase() {
	print -n "\e7\e[${LINES};1H\e[0m\e[2K\e8" > /dev/tty
	_zsb_shown=0
}

# Rows the command line uses below its first row (prompt end + buffer + suggestion).
function _zsb_layout() {
	emulate -L zsh
	local s=$BUFFER$POSTDISPLAY ch
	local -i row=0 col=_zsb_c0 w i n=${#s}
	for (( i = 1; i <= n; i++ )); do
		ch=${s[i]}
		if [[ $ch == $'\n' ]]; then
			(( row++, col = 1 ))
			continue
		elif [[ $ch == $'\t' ]]; then
			(( w = 8 - (col - 1) % 8 ))
		elif [[ $ch == [[:cntrl:]] ]]; then
			w=2
		else
			w=${(m)#ch}
		fi
		if (( w > 0 && col + w - 1 > COLUMNS )); then (( row++, col = 1 )); fi
		(( col += w ))
		if (( col > COLUMNS )); then (( row++, col = 1 )); fi
	done
	_zsb_maxrow=$row
}

# Find where the command line starts: park the cursor at offset 0 and ask the terminal.
function _zsb_sync() {
	emulate -L zsh
	setopt extendedglob
	local -i saved=$CURSOR
	local c buf=
	CURSOR=0
	zle -R
	print -n '\e[6n' > /dev/tty
	while read -s -k 1 -t 0.5 c; do
		buf+=$c
		if [[ $buf == (#b)(*)$'\e['([0-9]##)';'([0-9]##)R ]]; then
			[[ -n $match[1] ]] && zle -U -- "$match[1]"
			_zsb_r0=$match[2] _zsb_c0=$match[3]
			CURSOR=$saved
			_zsb_need_sync=0
			return 0
		fi
	done
	[[ -n $buf ]] && zle -U -- "$buf"
	CURSOR=$saved
	return 1
}

# Draw the bar if the command line leaves the last row free. $1 = 1 to resync first.
function _zsb_update() {
	case $KEYMAP in (main|emacs|shift-select) ;; (*) return ;; esac
	if (( $1 || _zsb_need_sync )); then
		_zsb_sync || return
	fi
	_zsb_layout
	if (( _zsb_r0 + _zsb_maxrow < LINES )); then
		_zsb_render
		print -n "\e7\e[${LINES};1H$REPLY\e8" > /dev/tty
		_zsb_shown=1
	fi
}

# Widgets that may draw outside the command line or scroll the screen.
function _zsb_external() {
	[[ $1 == (*complet*|*fzf*|_atuin*|clear-screen|*list*|zaw*|*menu*|*expand*|push-*|get-line|run-help|which-command|redisplay|reset-prompt) ]]
}

# Runs after zle has finished redrawing (scheduled through an always-ready fd).
function _zsb_deferred() {
	local fd=$1
	zle -F $fd 2>/dev/null
	exec {fd}<&- 2>/dev/null
	(( fd == _zsb_tick_fd )) || return 0
	_zsb_tick_fd=0
	_zsb_busy=1
	_zsb_update $(_zsb_external $LASTWIDGET && print 1 || print 0)
	_zsb_busy=0
}
zle -N _zsb_deferred

function _zsb_schedule() {
	(( _zsb_tick_fd )) && return
	exec {_zsb_tick_fd}</dev/null
	zle -F -w $_zsb_tick_fd _zsb_deferred
}

function _zsb_line_pre_redraw() {
	(( _zsb_busy )) && return
	if _zsb_external $LASTWIDGET; then
		# The screen may have scrolled; the bar was probably drawn over. Resync later.
		_zsb_shown=0
		_zsb_need_sync=1
	else
		_zsb_layout
		# If the text would scroll the screen, the command line moved up.
		(( _zsb_r0 + _zsb_maxrow > LINES )) && _zsb_r0=$(( LINES - _zsb_maxrow ))
		# Clear the bar before zle draws text onto the last row.
		(( _zsb_shown && _zsb_r0 + _zsb_maxrow >= LINES )) && _zsb_erase
	fi
	_zsb_schedule
}

function _zsb_line_init() {
	_zsb_need_sync=1
	_zsb_schedule
}

function _zsb_line_finish() {
	(( _zsb_shown )) && _zsb_erase
	if (( _zsb_tick_fd )); then
		zle -F $_zsb_tick_fd
		exec {_zsb_tick_fd}<&-
		_zsb_tick_fd=0
	fi
}

function _zsb_chpwd() { _zsb_git_start }

function TRAPWINCH() {
	_zsb_shown=0
	_zsb_need_sync=1
	zle && { _zsb_schedule; zle -R }
}

autoload -Uz add-zle-hook-widget add-zsh-hook
# Our precmd must run first, to see the exit code of the command.
precmd_functions=(_zsb_precmd ${precmd_functions:#_zsb_precmd})
add-zsh-hook preexec _zsb_preexec
add-zsh-hook chpwd _zsb_chpwd
add-zle-hook-widget line-init _zsb_line_init
add-zle-hook-widget line-pre-redraw _zsb_line_pre_redraw
add-zle-hook-widget line-finish _zsb_line_finish
