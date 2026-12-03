# zsh-mouse-select: mouse support for the zsh command line.
#
#   click          move the cursor there
#   drag           select text
#   double-click   select a word       triple-click   select the line
#   shift-click    extend the selection
#
# Works with zsh-shift-select: a mouse selection behaves like a Shift selection
# (typing replaces it, Backspace/Delete removes it).
#
# Mouse reporting is switched on only while zsh is editing a command, and off
# while commands run. While it is on, the terminal does not select text itself:
# hold Option (iTerm2, macOS Terminal) or Shift (most Linux terminals) to select
# or copy earlier output.

[[ -o interactive ]] || return 0
zmodload zsh/datetime 2>/dev/null

typeset -gi _zms_on=0 _zms_r0=1 _zms_c0=1 _zms_drag=0 _zms_clicks=0
typeset -gF _zms_last_time=0
typeset -g _zms_last_pos=
typeset -ga _zms_rows _zms_cols

# 1000: report clicks, 1002: report motion while a button is held, 1006: SGR encoding.
function _zms_enable() {
	(( _zms_on )) && return
	print -n '\e[?1000h\e[?1002h\e[?1006h' > /dev/tty
	_zms_on=1
}
function _zms_disable() {
	(( _zms_on )) || return
	print -n '\e[?1006l\e[?1002l\e[?1000l' > /dev/tty
	_zms_on=0
	_zms_drag=0
}

# Ask the terminal where the cursor is. Sets reply=(row col).
# Any other input that arrives meanwhile is pushed back for zle to handle.
function _zms_cursor_pos() {
	emulate -L zsh
	setopt extendedglob
	local c buf=
	print -n '\e[6n' > /dev/tty
	while read -s -k 1 -t 0.5 c; do
		buf+=$c
		if [[ $buf == (#b)(*)$'\e['([0-9]##)';'([0-9]##)R ]]; then
			[[ -n $match[1] ]] && zle -U -- "$match[1]"
			reply=($match[2] $match[3])
			return 0
		fi
	done
	[[ -n $buf ]] && zle -U -- "$buf"
	return 1
}

# Screen position (relative row, column) of every cursor offset 0..${#BUFFER},
# given that offset 0 is at column $_zms_c0.
function _zms_layout() {
	emulate -L zsh
	local -i row=0 col=_zms_c0 w i n=${#BUFFER}
	local ch
	_zms_rows=(0) _zms_cols=($col)
	for (( i = 1; i <= n; i++ )); do
		ch=${BUFFER[i]}
		if [[ $ch == $'\n' ]]; then
			(( row++, col = 1 ))
		else
			if [[ $ch == $'\t' ]]; then
				(( w = 8 - (col - 1) % 8 ))
			elif [[ $ch == [[:cntrl:]] ]]; then
				w=2  # shown as ^X
			else
				w=${(m)#ch}
			fi
			if (( w > 0 && col + w - 1 > COLUMNS )); then (( row++, col = 1 )); fi
			(( col += w ))
			if (( col > COLUMNS )); then (( row++, col = 1 )); fi
		fi
		_zms_rows+=($row) _zms_cols+=($col)
	done
}

# Buffer offset under screen cell ($1 = column, $2 = row). REPLY=-1 above the command.
function _zms_offset_at() {
	emulate -L zsh
	local -i x=$1 ry=$(( $2 - _zms_r0 )) n=${#_zms_rows} i best=-1 first=-1
	if (( ry < 0 )); then REPLY=-1; return; fi
	if (( ry > _zms_rows[n] )); then REPLY=$(( n - 1 )); return; fi
	for (( i = 1; i <= n; i++ )); do
		(( _zms_rows[i] == ry )) || continue
		(( first < 0 )) && first=$(( i - 1 ))
		(( _zms_cols[i] <= x )) && best=$(( i - 1 ))
	done
	(( best < 0 )) && best=$first
	(( best < 0 )) && best=$(( n - 1 ))
	REPLY=$best
}

# Set the selection from $1 (mark) to $2 (cursor).
function _zms_select() {
	MARK=$1
	CURSOR=$2
	if (( MARK != CURSOR )); then
		REGION_ACTIVE=1
		(( $+widgets[shift-select::kill-region] )) && [[ $KEYMAP != shift-select ]] && zle -K shift-select
	else
		REGION_ACTIVE=0
		[[ $KEYMAP == shift-select ]] && zle -K main
	fi
}

# Bound to the start of an SGR mouse report: ESC [ < b ; x ; y (M|m)
function _zms_mouse() {
	emulate -L zsh
	setopt extendedglob
	local c seq=
	while read -s -k 1 -t 0.5 c; do
		seq+=$c
		[[ $c == [Mm] ]] && break
	done
	[[ $seq == (#b)([0-9]##)';'([0-9]##)';'([0-9]##)([Mm]) ]] || return 0
	local -i b=$match[1] x=$match[2] y=$match[3]
	local kind=$match[4]
	local -i button=$(( b & 3 )) shift=$(( b & 4 )) motion=$(( b & 32 )) wheel=$(( b & 64 ))

	(( wheel || button != 0 )) && return 0

	if [[ $kind == m ]]; then                       # release
		_zms_drag=0
		return 0
	fi

	if (( motion )); then                           # drag
		(( _zms_drag )) || return 0
		_zms_layout
		_zms_offset_at $x $y
		(( REPLY < 0 )) && REPLY=0
		_zms_select $MARK $REPLY
		return 0
	fi

	# Press: find where the command starts on screen by parking the cursor
	# at offset 0 and asking the terminal for the cursor position.
	local -i saved=$CURSOR
	CURSOR=0
	zle -R
	if ! _zms_cursor_pos; then CURSOR=$saved; return 0; fi
	CURSOR=$saved
	_zms_r0=$reply[1] _zms_c0=$reply[2]
	_zms_layout
	_zms_offset_at $x $y
	local -i off=$REPLY
	if (( off < 0 )); then _zms_drag=0; return 0; fi   # click on earlier output

	if (( EPOCHREALTIME - _zms_last_time < 0.5 )) && [[ $_zms_last_pos == $x,$y ]]; then
		(( _zms_clicks++ ))
	else
		_zms_clicks=1
	fi
	_zms_last_time=$EPOCHREALTIME
	_zms_last_pos=$x,$y

	local -i s=$off e=$off
	if (( shift )); then
		_zms_select $(( REGION_ACTIVE ? MARK : CURSOR )) $off
	elif (( _zms_clicks == 2 )); then              # word
		while (( s > 0 )) && [[ ${BUFFER[s]} != [[:space:]] ]]; do (( s-- )); done
		while (( e < ${#BUFFER} )) && [[ ${BUFFER[e+1]} != [[:space:]] ]]; do (( e++ )); done
		_zms_select $s $e
	elif (( _zms_clicks >= 3 )); then              # line
		while (( s > 0 )) && [[ ${BUFFER[s]} != $'\n' ]]; do (( s-- )); done
		while (( e < ${#BUFFER} )) && [[ ${BUFFER[e+1]} != $'\n' ]]; do (( e++ )); done
		_zms_select $s $e
	else
		_zms_select $off $off
	fi
	_zms_drag=1
}
zle -N _zms_mouse

function _zms_line_init() { _zms_enable }
function _zms_line_finish() { _zms_disable }
# Only report the mouse in our own keymaps (e.g. not inside zaw's search UI).
function _zms_keymap_select() {
	case $KEYMAP in
		(main|emacs|shift-select) _zms_enable ;;
		(*) _zms_disable ;;
	esac
}

# Tools run from a key binding (fzf, fzf-tab, ...) switch mouse reporting off
# when they close, so turn it back on whenever the command line is redrawn.
function _zms_line_pre_redraw() {
	case $KEYMAP in
		(main|emacs|shift-select) _zms_on=0; _zms_enable ;;
	esac
}

autoload -Uz add-zle-hook-widget add-zsh-hook
add-zle-hook-widget line-init _zms_line_init
add-zle-hook-widget line-finish _zms_line_finish
add-zle-hook-widget keymap-select _zms_keymap_select
add-zle-hook-widget line-pre-redraw _zms_line_pre_redraw
add-zsh-hook preexec _zms_disable
add-zsh-hook zshexit _zms_disable

bindkey -M emacs '^[[<' _zms_mouse
bindkey -l shift-select &>/dev/null && bindkey -M shift-select '^[[<' _zms_mouse
