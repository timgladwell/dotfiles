# Health checks for the deployed copy, ~/.dotfiles, sourced by .zshrc from the
# repo path (like links.zsh), so it needs no symlink of its own.
#
# ~/.dotfiles is the deployed copy: every managed file links into it, so whatever
# it has checked out is live. Every copy other than the working copy is a
# deployed copy and read-only (#77).

# Apps that save their config by writing a new file (iTerm2's Claude integration
# did this to ~/.claude/settings.json) replace the symlink, and the file silently
# stops tracking the repo.
() {
    local -a dotfile_links
    local pair src
    source ~/.dotfiles/links.zsh 2>/dev/null || return
    for pair in $dotfile_links; do
        src=~/.dotfiles/${pair%%:*}
        [[ ! -e $src || $src -ef ${pair#*:} ]] ||
            print -P "%F{yellow}dotfiles: ${pair#*:} is not linked to $src; merge any changes into the repo, then run install.sh%f"
    done
}

# The deployed copy stays on main, clean, and is never committed to. Anything that
# can't be fixed by a fast-forward is printed every shell, so working in the
# wrong copy is noticed. Otherwise it fast-forwards to origin/main in the
# background, at most once an hour, for the next shell to pick up. Offline fails
# silently.
() {
    local repo=~/.dotfiles branch problem
    local -a git=(git -C $repo)
    [[ -d $repo/.git ]] || return
    branch=$($git symbolic-ref -q --short HEAD)
    if [[ $branch != main ]]; then
        problem="is on ${branch:-a detached HEAD}, not main"
    elif [[ -n $($git status --porcelain) ]]; then
        problem="has uncommitted changes"
    elif (( $($git rev-list --count origin/main..HEAD 2>/dev/null) )); then
        problem="has commits that aren't on origin/main"
    fi
    if [[ -n $problem ]]; then
        print -P "%F{yellow}dotfiles: the deployed copy $repo $problem; it won't auto-update. Author changes in a separate clone, and put this copy back on a clean main.%f"
        return
    fi
    [[ -n $($git config remote.origin.pushurl) ]] ||
        print -P "%F{yellow}dotfiles: pushes from the deployed copy aren't disabled; run install.sh, or: git -C $repo remote set-url --push origin DISABLED%f"

    # FETCH_HEAD's mtime is the rate limit. Touching it first also covers failed
    # fetches and a burst of new shells. A clash between two shells just fails.
    local -a fresh=($repo/.git/FETCH_HEAD(Nmh-1))
    (( $#fresh )) && return
    touch $repo/.git/FETCH_HEAD
    {
        # Give up on a stalled transfer rather than hang in the background.
        $git -c http.lowSpeedLimit=1000 -c http.lowSpeedTime=15 fetch -q origin main &&
            $git merge -q --ff-only origin/main
    } &>/dev/null &!
}
