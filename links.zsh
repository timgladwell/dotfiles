# Managed symlinks, as "source_in_repo:target". install.sh creates them; .zshrc
# warns at startup when one no longer resolves to the repo.
dotfile_links=(
    "zsh/.zshrc:$HOME/.zshrc"
    "zsh/.zprofile:$HOME/.zprofile"
    "git/.gitconfig:$HOME/.gitconfig"
    "git/.gitignore_global:$HOME/.gitignore_global"
    "oh-my-zsh-custom/aliases.zsh:$HOME/.oh-my-zsh/custom/aliases.zsh"
    "tmux/.tmux.conf:$HOME/.tmux.conf"
    "claude/settings.json:$HOME/.claude/settings.json"
    "claude/statusline-command.sh:$HOME/.claude/statusline-command.sh"
    "claude/CLAUDE.md:$HOME/.claude/CLAUDE.md"
)

# The Grafana MCP launcher reads its token from 1Password, which servers lack.
if [[ "$OSTYPE" == darwin* ]]; then
    dotfile_links+=("claude/mcp-grafana.sh:$HOME/.claude/mcp-grafana.sh")
fi
