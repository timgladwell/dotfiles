#!/usr/bin/env bash
# Claude Code hook: hold an idle-sleep assertion (display may still sleep) while
# this session or any of its subagents is working; release it when all are idle.
# Usage (from settings.json hooks): keep-awake.sh <event> "$PPID"   (hook JSON on stdin)
# Claude Code's own `caffeinate -i -t 300` drops as soon as the main turn ends,
# even with background subagents still running, which is why this exists.
command -v caffeinate >/dev/null || exit 0 # macOS only; no-op on servers

event=$1 pid=$2
[ -n "$pid" ] || exit 0
dir="${TMPDIR:-/tmp}/claude-keep-awake/$pid"
mkdir -p "$dir"
agent=$(jq -r '.agent_id // empty' 2>/dev/null)

case $event in
  busy) [ -z "$agent" ] && touch "$dir/main" ;; # subagent tool calls don't mark main busy
  stop) rm -f "$dir/main" ;;
  subagent-start) [ -n "$agent" ] && touch "$dir/sub.$agent" ;;
  subagent-stop) [ -n "$agent" ] && rm -f "$dir/sub.$agent" ;;
  end) rm -rf "$dir" ;;
esac

# shortcut: a subagent killed without SubagentStop leaves its file, keeping the
# Mac awake until the session exits (-w); add a staleness check if that bites.
if [ -n "$(ls -A "$dir" 2>/dev/null)" ]; then
  pgrep -qf "caffeinate -i -w $pid\$" || (caffeinate -i -w "$pid" >/dev/null 2>&1 &)
else
  pkill -f "caffeinate -i -w $pid\$"
fi
exit 0
