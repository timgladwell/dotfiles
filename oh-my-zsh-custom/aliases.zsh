#!/usr/bin/env zsh

alias ls='ls -lah --color=auto'

# --- git ---------------------------------------------------------------------
# Interactive-only: kept out of ~/.gitconfig so scripts parsing `git log --oneline`
# aren't broken by injected signature lines.

# log: signature status + files changed (overrides oh-my-zsh's plain --stat glg)
alias glg='git log --show-signature --stat --topo-order'
alias glgp='git log --show-signature --stat --topo-order --patch'

# --- homebrew ----------------------------------------------------------------
# Intel Macs build every formula from source (no bottles), and a big build can
# take hours: -i blocks idle sleep, -s blocks system sleep while on AC power.
# Core cap is HOMEBREW_MAKE_JOBS in .zprofile.
if (( $+commands[caffeinate] )); then
	# caffeinate execs the brew binary from PATH, so this never recurses.
	brew() { caffeinate -is brew "$@"; }
fi
