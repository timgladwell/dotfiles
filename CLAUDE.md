# dotfiles

Personal dotfiles managed via symlinks. `install.sh` is the entry point — it creates symlinks from this repo to their target locations on the filesystem.

## Target environments

There are two distinct environments these dotfiles need to support. Changes must be tested mentally against both:

**MacBook (primary dev machine)**
- macOS, GUI apps, full toolchain
- Intel (x86_64)
- Homebrew for package management, kept until this machine is replaced.
  Homebrew dropped Intel to Tier 3 in September 2026: no bottles, so every
  formula builds from source, and an upgrade that touches `llvm` or `rust` can
  take about a day. Never run `brew upgrade` or `brew bundle install`
  unprompted; flag when a change needs one. The `Brewfile` is
  architecture-neutral, so it carries over unchanged to an Apple Silicon
  replacement.
- 1Password desktop app manages SSH agent and key storage
- Git commit signing via SSH (key: `id_ed25519_sk`) — only here, not on servers
- Karabiner-Elements config is archived in `karabiner/` for possible future use — not installed or in use, so keep it out of install and setup docs
- kubectl, flux CLI installed locally for inspecting and verifying remote cluster workloads
- GitHub SSH keys live here only

**Servers (Debian / Raspberry Pi OS Lite)**
- Headless, no GUI
- apt for package management
- zsh + Oh My Zsh installed (same shell setup as MacBook)
- SSH auth via 1Password agent forwarding from the MacBook — no SSH keys stored on servers
- Runs K3s with Flux CD for GitOps workloads
- Only a deployed copy, so no committing or signing here
- No Karabiner, no Homebrew

## Deployment model

`~/.dotfiles` is the deployed copy: every managed file is a symlink into it, so
whatever it has checked out is live for every running shell and process. Keep
it on a clean `main` and author changes in a separate working copy, so in-flight
work never leaks into the machine's live config. Every copy other than the
working copy is a deployed copy and read-only: only the working copy authors or
pushes commits, and `install.sh` disables pushes from `~/.dotfiles`.

Changes are merged to `main` via pull request, and each machine's
`zsh/deployed-copy.zsh` (sourced by `.zshrc`) fast-forwards `~/.dotfiles` to `origin/main` in the background within the hour.
A merge therefore reaches every machine without anyone running anything.
Anything a fast-forward can't fix (deployed copy off `main`, dirty, or with
commits of its own) prints a warning in every new shell instead.

A GitHub ruleset on `main` requires a pull request (merge commits only), signed
commits, and blocks force-pushes and deletion, with no bypass. Never commit
directly on `main` — work on a feature branch and open a PR.

Work is committed unsigned (see the YubiKey policy in the global CLAUDE.md),
then re-signed in one session with `resign` — a shell function in
`zsh/resign.zsh`, no arguments. Run from any checkout of a repo,
it lists the branches in its worktrees (the main checkout included) that have
unsigned commits, then re-signs the chosen one in its own worktree and
force-pushes it. The re-signing itself is `resign-here`, which works on the
current branch only: it rewrites the branch from its oldest unsigned commit up,
including commits already pushed, and leaves the push to you.

**Prefer changes that deploy via `git pull` alone, when it costs nothing
else.** Maintainable code, good practice and the repo's conventions come first.
Between approaches roughly equal on those, prefer the one that doesn't need
something run on each machine, such as `install.sh` again (the usual cause is a
new symlinked file) or `source ~/.zshrc` by hand. A new file doesn't always mean
a new symlink: `.zshrc` can source it from `~/.dotfiles`, as it does
`zsh/deployed-copy.zsh`. When the approach that avoids re-installing would
compromise something, say what, and let the user decide whether to take it on
as debt.

## Aliases — long-term goal

`oh-my-zsh-custom/aliases.zsh` is intentionally meant to grow over time into a useful library of shortcuts for common maintenance and debugging tasks. When adding aliases, think about the workflows that come up repeatedly on both the MacBook and servers: cluster inspection, service debugging, log tailing, file ops, etc.

Aliases in this file should:
- Work cross-platform unless clearly named or commented as platform-specific
- Be discoverable — group related aliases and add a one-line comment for non-obvious ones
- Prefer short names for high-frequency commands, longer descriptive names for infrequent but complex ones

## Non-negotiables

These two things must work correctly on every machine, including a fresh Debian server with no extras installed:

1. **Custom shell prompt** — the timestamp + user + host + path prompt in `.zshrc`. The out-of-the-box prompt is not acceptable.
2. **`ls` defaults** — `ls -lah --color=auto`. Must work on both macOS `ls` and GNU `ls`.

When making changes that affect either of these, verify the change works on both platforms before closing the issue.

## What's managed

| Path in repo | Symlinks to | Platform |
|---|---|---|
| `zsh/.zshrc` | `~/.zshrc` | Both |
| `zsh/.zprofile` | `~/.zprofile` | Both |
| `git/.gitconfig` | `~/.gitconfig` | Both |
| `git/.gitignore_global` | `~/.gitignore_global` | Both |
| `oh-my-zsh-custom/aliases.zsh` | `~/.oh-my-zsh/custom/aliases.zsh` | Both |
| `tmux/.tmux.conf` | `~/.tmux.conf` | Both |
| `claude/settings.json` | `~/.claude/settings.json` | Both |
| `claude/statusline-command.sh` | `~/.claude/statusline-command.sh` | Both |
| `claude/CLAUDE.md` | `~/.claude/CLAUDE.md` | Both |
| `claude/mcp-grafana.sh` | `~/.claude/mcp-grafana.sh` | macOS only |

The list itself lives in `links.zsh`, sourced by both `install.sh` (which
creates the links) and `.zshrc` (which prints a yellow warning at startup when a
target no longer resolves to the repo). Apps that save config by writing a new
file replace the symlink, and the file then silently stops tracking the repo —
iTerm2's Claude integration did this to `~/.claude/settings.json`. Add new
links to `links.zsh`, not `install.sh`.

## Machine-local config (untracked)

`~/.gitconfig_local` holds machine-specific git config (signing keys on the MacBook). It is not symlinked by `install.sh` — it must be created manually on each machine. The base `.gitconfig` pulls it in via `[include]`; git silently ignores a missing file, so servers work without it. Setup instructions are in README.

Default to the tracked global config over `~/.gitconfig_local`, even when a
setting is slightly noisy on servers (e.g. servers printing "No signature") —
flag the platform downside once. The exception: never put a setting in global
config that changes output other programs parse. `log.showSignature = true`
injects lines into `git log --oneline`, which scripts and Claude read, so it
lives as an interactive alias in `oh-my-zsh-custom/aliases.zsh` instead.
Signing keys and credential helpers stay machine-local.

## Platform guards

Use OS detection rather than hardcoding platform assumptions. Prefer file/command existence checks over OS checks where possible (more portable):

```zsh
# Prefer this (works on both platforms naturally):
[ -f /etc/rancher/k3s/k3s.yaml ] && export KUBECONFIG=/etc/rancher/k3s/k3s.yaml

# Use this when something is genuinely OS-specific:
[[ "$OSTYPE" == darwin* ]] && ...
```

`install.sh` has `IS_MAC` / `IS_LINUX` boolean vars for guarding platform-specific setup steps. Platform-specific symlinks are guarded in `links.zsh`.

## Security rules

- Never commit SSH private keys — only config files and `allowed_signers`
- `~/.ssh/config` symlink target must be `chmod 600` after creation
- Review any new file added to `ssh/` before committing to ensure it contains no embedded secrets

## README vs CLAUDE.md

- **README.md**: manual steps a human follows on a machine — e.g. creating
  `~/.gitconfig_local`, installing plugins.
- **CLAUDE.md**: architecture, patterns, and the decisions behind them — what
  informs future changes, e.g. why `~/.gitconfig_local` exists.

A change that adds a manual step goes in README; one that sets a pattern goes here.

Project tracking — the backlog, open issues, what's next — lives in
[GitHub Issues](https://github.com/timgladwell/dotfiles/issues), not here.
CLAUDE.md holds what's needed to work in the repo, and goes stale if it
tracks issue state.
