#!/usr/bin/env bash
# Claude Code WorktreeCreate/WorktreeRemove hooks: put worktrees beside the main
# checkout, at <repo>.worktrees/<name> on branch <name>, instead of Claude Code's
# default <repo>/.claude/worktrees/<name>. A worktree nested inside the repo gets
# scanned twice by tools that walk the tree and ignore .gitignore (homelab's
# validation does), and Tim's repos already keep worktrees as siblings (#74).
# Usage (from settings.json hooks): worktree.sh create|remove   (hook JSON on stdin)
#
# Contract (code.claude.com/docs/en/hooks.md#worktreecreate): create prints the
# worktree's absolute, normalized path as the last stdout line, everything else
# goes to stderr, and a non-zero exit fails the creation. Claude Code never
# deletes the branch of a hook-made worktree, so remove does. Neither hook takes
# a matcher: they run for every repo, so nothing here is repo-specific.
# Claude Code skips .worktreeinclude for hook-made worktrees, so create copies
# those files itself. Subagent (isolation: worktree) worktrees are never removed
# by Claude Code.
set -euo pipefail
exec 3>&1 1>&2 # stdout belongs to the returned path only

command -v jq >/dev/null || { echo "worktree.sh: jq is required" ; exit 1; }
input=$(cat)

case ${1:-} in
create)
  name=$(jq -er .name <<<"$input")
  cwd=$(jq -er .cwd <<<"$input")
  # The shared .git dir sits in the main checkout, even when cwd is a worktree.
  common=$(git -C "$cwd" rev-parse --path-format=absolute --git-common-dir)
  main=$(cd "$common/.." && pwd -P)
  parent=$(dirname "$main")
  dir="$parent/$(basename "$main").worktrees/$name"

  # Re-running `claude -w <name>` reuses the worktree, as Claude Code's default does.
  if [ -d "$dir" ] && git -C "$dir" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    echo "$dir" >&3
    exit 0
  fi

  # Branch from the remote's default branch (worktree.baseRef "fresh"), not a
  # hard-coded main. --no-track, or the branch would pull from and push to it.
  base=$(git -C "$main" symbolic-ref --quiet --short refs/remotes/origin/HEAD) || base=origin/main
  git -C "$main" fetch --quiet origin "${base#origin/}" ||
    echo "worktree.sh: fetch failed, branching from the last-fetched $base"
  git -C "$main" rev-parse --verify --quiet "$base^{commit}" >/dev/null || base=HEAD

  mkdir -p "${dir%/*}"
  if git -C "$main" show-ref --verify --quiet "refs/heads/$name"; then
    git -C "$main" worktree add "$dir" "$name"
  else
    git -C "$main" worktree add --no-track -b "$name" "$dir" "$base"
  fi

  # Per-repo local files (.env and the like): copy what matches .worktreeinclude
  # and is also git-ignored, so a tracked file is never overwritten. Copies, not
  # links, as Claude Code does. Only on creation: a reused worktree keeps its own.
  if [ -f "$main/.worktreeinclude" ]; then
    lsi() { git -C "$main" -c core.quotePath=false ls-files --others --ignored "$@" | sort; }
    comm -12 <(lsi --exclude-from=.worktreeinclude) <(lsi --exclude-standard) |
      while IFS= read -r f; do
        mkdir -p "$dir/$(dirname "$f")" && cp -p "$main/$f" "$dir/$f"
        echo "worktree.sh: copied $f"
      done
  fi
  echo "$dir" >&3
  ;;

remove)
  dir=$(jq -er .worktree_path <<<"$input")
  [ -d "$dir" ] || exit 0
  main=$(cd "$(git -C "$dir" rev-parse --path-format=absolute --git-common-dir)/.." && pwd -P)
  # Claude Code removes only after a clean check or after the user chose removal,
  # and its own removal discards work too, so force matches the default.
  git -C "$main" worktree remove --force "$dir"
  # Only the branch this hook created, named after the worktree: if Claude
  # switched branches inside it, the checked-out branch may predate the worktree.
  branch=$(basename "$dir")
  if git -C "$main" show-ref --verify --quiet "refs/heads/$branch"; then
    git -C "$main" branch -D "$branch"
  fi
  rmdir "${dir%/*}" 2>/dev/null || true # the .worktrees folder, once empty
  ;;

*)
  echo "usage: worktree.sh create|remove" ; exit 2 ;;
esac
