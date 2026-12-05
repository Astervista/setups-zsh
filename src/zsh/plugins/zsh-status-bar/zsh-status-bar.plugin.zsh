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
typeset -g _zsb_end= _zsb_git_state=
typeset -ga _zsb_git=()

# ---------------------------------------------------------------- data

function _zsb_preexec() {
	_zsb_cpr_lost=0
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
	# Not a widget handler: widgets run in between keystrokes change LASTWIDGET,
	# which breaks history search on Up/Down (up-line-or-beginning-search).
	zle -F $_zsb_git_fd _zsb_git_done
}

function _zsb_git_done() {
	emulate -L zsh
	local fd=$1 out line head= oid=
	local -i ahead=0 behind=0 staged=0 changed=0 untracked=0 conflicts=0
	(( fd == _zsb_git_fd )) || { zle -F $fd 2>/dev/null; return 0 }
	out=$(command cat <&$fd)
	zle -F $fd 2>/dev/null
	{ exec {fd}<&- } 2>/dev/null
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
	_zsb_git=() _zsb_git_state=
	if [[ -n $head ]]; then
		[[ $head == '(detached)' ]] && head="@${oid[1,7]}"
		# Parts as "colour text"; the block's background depends on the state.
		_zsb_git=("255 $head")
		(( ahead ))     && _zsb_git+=("159 ↑$ahead")
		(( behind ))    && _zsb_git+=("159 ↓$behind")
		(( conflicts )) && _zsb_git+=("224 !$conflicts")
		(( staged ))    && _zsb_git+=("157 +$staged")
		(( changed ))   && _zsb_git+=("230 ~$changed")
		(( untracked )) && _zsb_git+=("252 ?$untracked")
		if (( conflicts )); then _zsb_git_state=conflict
		elif (( staged || changed || untracked )); then _zsb_git_state=dirty
		else _zsb_git_state=clean; _zsb_git+=("157 ✓")
		fi
	fi
	_zsb_draw
}

function _zsb_fmt_dur() {
	local -F d=$1
	local -i s=$d ms=$(( d * 1000 ))
	if (( d < 1 )); then REPLY="${ms}ms"
	elif (( s < 60 )); then REPLY=$(printf '%.1fs' $d)
	elif (( s < 3600 )); then REPLY=$(printf '%dm%02ds' $(( s / 60 )) $(( s % 60 )))
	else REPLY=$(printf '%dh%02dm' $(( s / 3600 )) $(( s % 3600 / 60 )))
	fi
}

# ---------------------------------------------------------------- look
#
# The bar is a row of blocks, each with its own background, like Neovim's
# status line. Stronger colours for what matters more: a failed command is
# bright red, the folder is blue, git is green (clean), amber (changes) or red
# (conflicts); identity, duration and end time stay quiet.
# Colours are 256-colour numbers: "background foreground".
typeset -gA ZSB_COLORS
: ${ZSB_COLORS[bar]:="235 250"}          # empty part of the bar
: ${ZSB_COLORS[ident]:="238 252"}        # user@host or its label
: ${ZSB_COLORS[ident_root]:="160 255"}   # ... when root
: ${ZSB_COLORS[dir]:="31 255"}           # current folder
: ${ZSB_COLORS[git_clean]:="22 255"}
: ${ZSB_COLORS[git_dirty]:="94 255"}
: ${ZSB_COLORS[git_conflict]:="124 255"}
: ${ZSB_COLORS[jobs]:="54 255"}          # background jobs
: ${ZSB_COLORS[ok]:="237 114"}           # last command succeeded
: ${ZSB_COLORS[fail]:="160 255"}         # last command failed
: ${ZSB_COLORS[dur]:="237 250"}          # duration
: ${ZSB_COLORS[dur_long]:="136 232"}     # duration of 5 s or more
: ${ZSB_COLORS[ended]:="236 244"}        # when it ended

# Build the bar for the current width. REPLY = the escape sequence string.
# Blocks are drawn with raw colour codes (no zsh prompt expansion: turning bold
# off there resets every attribute, background included).
function _zsb_render() {
	emulate -L zsh
	local -i width=$(( COLUMNS - 1 ))
	local e=$'\e'
	# Blocks: side, priority (lower = dropped first when space runs out), colours,
	# bold, text. Rich text (git) is a list of "fg text" parts.
	local -a side prio col bold text
	function _zsb_block() { side+=($1) prio+=($2) col+=("$ZSB_COLORS[$3]") bold+=($4) text+=("$5") }

	local id=${_zsb_names[$_zsb_id]:-$_zsb_id} idcol=ident
	(( EUID == 0 )) && idcol=ident_root
	_zsb_block L 3 $idcol 0 "$id"
	_zsb_block L 9 dir 1 "${(%):-%~}"
	if [[ -n $_zsb_git_state ]]; then
		_zsb_block L 6 git_$_zsb_git_state 1 $'\x01git'
	fi
	local -i njobs=${#jobstates}
	(( njobs )) && _zsb_block R 7 jobs 1 "$njobs job$( (( njobs > 1 )) && print s)"
	if (( _zsb_exit >= 0 )); then
		if (( _zsb_exit == 0 )); then
			_zsb_block R 5 ok 1 "✔ 0"
		else
			local sig=
			(( _zsb_exit > 128 && _zsb_exit - 127 <= ${#signals} )) && sig=" ${signals[_zsb_exit - 127]}"
			_zsb_block R 8 fail 1 "✘ $_zsb_exit$sig"
		fi
		_zsb_fmt_dur $_zsb_dur
		if (( _zsb_dur >= 5 )); then _zsb_block R 4 dur_long 1 "$REPLY"; else _zsb_block R 2 dur 0 "$REPLY"; fi
		_zsb_block R 1 ended 0 "ended $_zsb_end"
	fi

	# Width of each block: text plus one space each side.
	local -a w
	local -i i n=${#text} total=0
	local gitplain=${(j: :)${_zsb_git[@]#* }}
	for (( i = 1; i <= n; i++ )); do
		if [[ ${text[i]} == $'\x01git' ]]; then w+=($(( ${(m)#gitplain} + 2 ))); else w+=($(( ${(m)#text[i]} + 2 ))); fi
		(( total += w[i] ))
	done
	# Drop the least important blocks until it fits (never the folder).
	local -i p lowest
	while (( total > width )); do
		lowest=0
		for (( i = 1; i <= n; i++ )); do
			(( w[i] == 0 || prio[i] == 9 )) && continue
			(( lowest == 0 || prio[i] < prio[lowest] )) && lowest=$i
		done
		(( lowest == 0 )) && break
		(( total -= w[lowest] )); w[lowest]=0
	done
	# Still too wide: shorten the folder from the left.
	for (( i = 1; i <= n; i++ )); do
		if (( prio[i] == 9 && total > width )); then
			local d=${text[i]}
			local -i keep=$(( ${(m)#d} - (total - width) - 1 ))
			(( keep < 1 )) && keep=1
			text[i]="…${d[-keep,-1]}"
			(( total -= w[i] )); w[i]=$(( ${(m)#text[i]} + 2 )); (( total += w[i] ))
		fi
	done

	local left= right= block b f part
	local -a c
	for (( i = 1; i <= n; i++ )); do
		(( w[i] )) || continue
		c=(${=col[i]}); b=${c[1]} f=${c[2]}
		block="${e}[48;5;${b}m${e}[38;5;${f}m"
		(( bold[i] )) && block+="${e}[1m"
		if [[ ${text[i]} == $'\x01git' ]]; then
			block+=" "
			local -i first=1
			for part in $_zsb_git; do
				(( first )) || block+=" "
				first=0
				block+="${e}[38;5;${part%% *}m${part#* }"
			done
			block+=" "
		else
			block+=" ${text[i]} "
		fi
		block+="${e}[22m"
		if [[ ${side[i]} == L ]]; then left+=$block; else right+=$block; fi
	done
	c=(${=ZSB_COLORS[bar]})
	local -i pad=$(( width - total ))
	(( pad < 0 )) && pad=0
	REPLY="${e}[0m$left${e}[48;5;${c[1]}m${e}[38;5;${c[2]}m${(l:pad:: :)}$right${e}[0m"
	unfunction _zsb_block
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
		print -r -- "# user@host<TAB>label, managed by: shellkit name"
		for key in ${(ko)_zsb_names}; do
			print -r -- "$key"$'\t'"$_zsb_names[$key]"
		done
	} > $_zsb_names_file
}

typeset -g _zsb_id="${USER:-$(id -un)}@${HOST%%.*}"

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

# Find where the command line starts: park the cursor at offset 0 and ask the
# terminal (ESC[6n; it answers ESC[row;colR as if typed). Answers to earlier
# queries that came late are read and dropped here; the latest one counts.
# After 3 unanswered queries it stops asking until a late answer shows up
# (see _zsb_cpr_late), so a slow terminal (e.g. just after the screen wakes)
# isn't flooded with queries.
typeset -gi _zsb_cpr_lost=0
function _zsb_sync() {
	emulate -L zsh
	setopt extendedglob
	(( _zsb_cpr_lost >= 3 )) && return 1
	local -i saved=$CURSOR want=$(( _zsb_cpr_lost + 1 )) got=0
	local c buf= typed=
	CURSOR=0
	zle -R
	print -n '\e[6n' > /dev/tty
	while read -s -k 1 -t 0.5 c; do
		buf+=$c
		if [[ $buf == (#b)(*)$'\e['([0-9]##)';'([0-9]##)R ]]; then
			typed+=$match[1] buf=
			_zsb_r0=$match[2] _zsb_c0=$match[3]
			(( ++got >= want )) && break
		fi
	done
	typed+=$buf
	CURSOR=$saved
	# Keys typed meanwhile: plain characters go straight into the line (zle
	# would read keys pushed back with zle -U only after the next keypress, out
	# of order); anything else is pushed back.
	if [[ -n $typed ]]; then
		local head=${typed%%[^[:print:]]*}
		LBUFFER+=$head
		typed=${typed#$head}
		[[ -n $typed ]] && zle -U -- "$typed"
	fi
	if (( got )); then
		# Answers come in order: the last query was answered, so all were.
		_zsb_cpr_lost=0 _zsb_need_sync=0
		return 0
	fi
	_zsb_cpr_lost=want
	return 1
}

# A position report that arrives after _zsb_sync stopped waiting reaches zle as
# typed keys; without this zle beeps and inserts the tail (e.g. "6R"). Bound to
# ESC [ 1..9, only where that sequence is otherwise unbound, so longer keys
# (ESC[1;2D, ESC[3~, ...) still win.
function _zsb_cpr_late() {
	emulate -L zsh
	setopt extendedglob
	local c buf=${KEYS#$'\e['}
	while [[ $buf == [0-9\;]# ]] && read -s -k 1 -t 0.2 c; do
		buf+=$c
	done
	if [[ $buf == [0-9]##';'[0-9]##R ]]; then
		# The terminal answers again: allow new queries.
		(( _zsb_cpr_lost > 0 )) && (( _zsb_cpr_lost-- ))
		return 0
	fi
	# Not a position report: beep like an unknown key, keep what followed it.
	zle beep
	[[ -n ${buf##[0-9;]#} ]] && zle -U -- "${buf##[0-9;]#}"
	return 0
}
zle -N _zsb_cpr_late
() {
	local km d
	for km in emacs viins shift-select; do
		bindkey -l $km >/dev/null 2>&1 || continue
		for d in {1..9}; do
			[[ $(bindkey -M $km "\e[$d" 2>/dev/null) == *' 'undefined-key ]] &&
				bindkey -M $km "\e[$d" _zsb_cpr_late
		done
	done
}

# Draw the bar if the command line leaves the last row free. Uses only what
# line-pre-redraw stored, so it also works outside widgets.
typeset -gi _zsb_keymap_ok=1
function _zsb_draw() {
	(( _zsb_keymap_ok && ! _zsb_need_sync )) || return 0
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

# After zle has redrawn (an always-ready fd fires once zle waits for input):
#  - _zsb_draw_later: plain handler (not a widget), used after ordinary keys
#  - _zsb_sync_later: widget handler, only when the position must be asked to
#    the terminal (new prompt, completion, fzf, clear screen, resize)
function _zsb_draw_later() {
	local fd=$1
	zle -F $fd 2>/dev/null
	{ exec {fd}<&- } 2>/dev/null
	(( fd == _zsb_tick_fd )) && _zsb_tick_fd=0
	_zsb_draw
}

function _zsb_sync_later() {
	local fd=$1
	zle -F $fd 2>/dev/null
	{ exec {fd}<&- } 2>/dev/null
	(( fd == _zsb_sync_fd )) || return 0
	_zsb_sync_fd=0
	case $KEYMAP in (main|emacs|shift-select) ;; (*) return 0 ;; esac
	_zsb_busy=1
	if _zsb_sync; then
		_zsb_layout
		_zsb_draw
	fi
	_zsb_busy=0
}
zle -N _zsb_sync_later

typeset -gi _zsb_sync_fd=0
function _zsb_schedule() { # draw | sync
	if [[ $1 == sync ]]; then
		(( _zsb_sync_fd )) && return
		exec {_zsb_sync_fd}</dev/null
		zle -F -w $_zsb_sync_fd _zsb_sync_later
	else
		(( _zsb_tick_fd )) && return
		exec {_zsb_tick_fd}</dev/null
		zle -F $_zsb_tick_fd _zsb_draw_later
	fi
}

function _zsb_line_pre_redraw() {
	(( _zsb_busy )) && return
	case $KEYMAP in (main|emacs|shift-select) _zsb_keymap_ok=1 ;; (*) _zsb_keymap_ok=0 ;; esac
	if (( _zsb_need_sync )) || _zsb_external $LASTWIDGET; then
		# The screen may have scrolled; the bar was probably drawn over. Resync.
		_zsb_shown=0
		_zsb_need_sync=1
		_zsb_schedule sync
		return
	fi
	_zsb_layout
	# If the text would scroll the screen, the command line moved up.
	(( _zsb_r0 + _zsb_maxrow > LINES )) && _zsb_r0=$(( LINES - _zsb_maxrow ))
	# Clear the bar before zle draws text onto the last row.
	(( _zsb_shown && _zsb_r0 + _zsb_maxrow >= LINES )) && _zsb_erase
	_zsb_schedule draw
}

function _zsb_line_init() {
	_zsb_need_sync=1
	_zsb_schedule sync
}

function _zsb_line_finish() {
	(( _zsb_shown )) && _zsb_erase
	local fd
	for fd in $_zsb_tick_fd $_zsb_sync_fd; do
		(( fd )) || continue
		zle -F $fd 2>/dev/null
		{ exec {fd}<&- } 2>/dev/null
	done
	_zsb_tick_fd=0 _zsb_sync_fd=0
}

function _zsb_chpwd() { _zsb_git_start }

function TRAPWINCH() {
	_zsb_shown=0
	_zsb_need_sync=1
	zle && { _zsb_schedule sync; zle -R }
}

autoload -Uz add-zle-hook-widget add-zsh-hook
# Our precmd must run first, to see the exit code of the command.
precmd_functions=(_zsb_precmd ${precmd_functions:#_zsb_precmd})
add-zsh-hook preexec _zsb_preexec
add-zsh-hook chpwd _zsb_chpwd
add-zle-hook-widget line-init _zsb_line_init
add-zle-hook-widget line-pre-redraw _zsb_line_pre_redraw
add-zle-hook-widget line-finish _zsb_line_finish
