# atuin-fzf: Ctrl+R searches atuin's history database through fzf.
#
#   Ctrl+R (inside the search)   cycle scope: all → dir → session → host
#   Ctrl+S (inside the search)   only commands that succeeded (✓ in the prompt)
#   Enter                        put the command on the line (not run)
#
# The preview line shows when it ran, the exit code, how long it took and where.
# Set ATUIN_FZF_SCOPE (all, dir, session, host) to change where the search starts.

(( $+commands[atuin] && $+commands[fzf] )) || return 0

typeset -g _atuin_fzf_helper=${0:A:h}/atuin-fzf-list

# fzf shell integration: Ctrl+T (files), Alt+C (cd), ** completion.
source <(fzf --zsh)
# atuin records every command with its folder, exit code and duration.
eval "$(atuin init zsh)"

function _atuin_fzf_history() {
	emulate -L zsh
	local scope=${ATUIN_FZF_SCOPE:-all} selected
	selected=$("$_atuin_fzf_helper" list $scope 0 | fzf --read0 --tac --scheme=history \
		--height=${FZF_TMUX_HEIGHT:-40%} --min-height=20+ --bind=ctrl-z:ignore \
		--delimiter=$'\t' --with-nth='5..' --accept-nth='5..' \
		--prompt="$scope> " --query="$LBUFFER" \
		--header='Ctrl+R: scope (all/dir/session/host)  ·  Ctrl+S: only successful' \
		--bind="ctrl-r:transform:${(q)_atuin_fzf_helper} next" \
		--bind="ctrl-s:transform:${(q)_atuin_fzf_helper} toggle-ok" \
		--preview='printf "%s ago  ·  exit %s  ·  took %s  ·  %s" {1} {2} {3} {4}' \
		--preview-window='down,1,border-top')
	if [[ -n $selected ]]; then
		BUFFER=$selected
		CURSOR=${#BUFFER}
	fi
	zle reset-prompt
}
zle -N _atuin_fzf_history
bindkey -M emacs '^R' _atuin_fzf_history
