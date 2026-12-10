# Re-sign commits that were made unsigned, sourced by .zshrc from the repo path
# (like deployed-copy.zsh), so it needs no symlink of its own.
#
# Commits are signed by YubiKey touch, which can't happen unattended, so Claude
# commits unsigned and the signing is done afterwards in one sitting (see the
# YubiKey policy in claude/CLAUDE.md). Claude works in its own worktrees, so
# `resign` lists every branch of the current repo that needs signing, wherever
# it's checked out, and signs and pushes the chosen one there (#73).
#
# Used in every repo commits are signed in, not just this one.

# The remote base branch both functions compare against.
_resign_base() {
	local base
	base=$(git symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null)
	# origin/HEAD isn't always set locally; fall back to the usual names.
	[ -z "$base" ] && for b in origin/main origin/master; do
		git rev-parse --verify --quiet "$b" >/dev/null && base=$b && break
	done
	echo "$base"
}

# resign-here: re-sign the unsigned commits at the tip of the current branch.
# Same call on main or a feature branch.
# On a feature branch it scans the whole branch (back to the base branch), so it
# also re-signs commits an agent already pushed — those need a force-push
# afterwards. On the base branch itself it only touches unpushed commits.
# One YubiKey touch per commit, and no prompt is shown for it.
# The base-branch path stays even though this repo's main is PR-only.
resign-here() {
	local base branch max
	base=$(_resign_base)
	branch=$(git rev-parse --abbrev-ref HEAD)

	if [ -n "$base" ] && [ "$branch" != "${base#origin/}" ]; then
		# Feature branch: everything since it forked off the base branch is fair game.
		max=$(git rev-list --count "$base..HEAD")
	elif git rev-parse --abbrev-ref @{u} >/dev/null 2>&1; then
		max=$(git rev-list --count @{u}..HEAD)   # on the base branch: unpushed only
	else
		max=50
	fi

	# Depth of the OLDEST unsigned commit: they aren't always contiguous at the tip
	# (amending the tip leaves older unsigned commits stranded underneath).
	local n=0 depth=0
	while [ "$n" -lt "$max" ]; do
		[ "$(git log -1 --format='%G?' "HEAD~$n" 2>/dev/null)" = "N" ] && depth=$((n + 1))
		n=$((n + 1))
	done

	if [ "$depth" -eq 0 ]; then
		echo "Nothing to re-sign."
		return 0
	fi
	echo "Re-signing $depth commit(s) — all of these are rewritten with new hashes:"
	git --no-pager log --oneline --no-show-signature "HEAD~$depth..HEAD"
	echo "Touch the YubiKey once per commit — no prompt is shown, and it times out."
	echo "If a touch is missed, the rebase stops: run 'git rebase --abort' and retry."
	# -f forces replay, -S signs each replayed commit: one touch per commit, not two.
	git rebase -f -S "HEAD~$depth" || return

	# Already-pushed commits were rewritten, so the remote branch needs replacing.
	if [ "$(git rev-list --count HEAD..@{u} 2>/dev/null || echo 0)" -gt 0 ]; then
		echo "Remote has the old commits — push with: git push --force-with-lease --force-if-includes"
	fi
}

# resign: pick a branch with unsigned commits from any worktree of the current
# repo (the main checkout included),
# then resign-here and push it there, leaving your own directory alone.
# Only branches checked out somewhere are listed: resign-here needs a working tree.
resign() {
	local base wt="" b line
	local -a paths labels
	base=$(_resign_base)
	[ -z "$base" ] && { echo "No origin/main or origin/master to compare against."; return 1; }
	while IFS= read -r line; do
		case $line in
			"worktree "*) wt=${line#worktree } ;;
			"branch refs/heads/"*)
				b=${line#branch refs/heads/}
				# base..b on the base branch itself is just its unpushed commits.
				if git log --format='%G?' "$base..$b" | grep -q N; then
					paths+=("$wt")
					labels+=("$b  ($wt)")
				fi ;;
		esac
	done < <(git worktree list --porcelain)

	if (( ${#paths} == 0 )); then
		echo "Nothing to re-sign."
		return 0
	fi
	local PS3="Resign and push which? (Ctrl-D to cancel) "; b=""
	select b in "${labels[@]}"; do
		[ -n "$b" ] && break
	done
	[ -z "$b" ] && return 1   # Ctrl-D
	# --force-if-includes: a background fetch (an editor, a GUI client) can make
	# the lease pass anyway; this also checks the remote tip is in our history.
	(cd "${paths[REPLY]}" && resign-here && git push --force-with-lease --force-if-includes -u origin HEAD)
}

