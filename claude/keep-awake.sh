#!/usr/bin/env bash
# Claude Code hook: hold an idle-sleep assertion (display may still sleep) while
# this session or any of its subagents is working; release it when all are idle.
# Usage (from settings.json hooks): keep-awake.sh <event> "$PPID"   (hook JSON on stdin)
# Claude Code's own `caffeinate -i -t 300` drops as soon as the main turn ends,
# even with background subagents still running, which is why this exists.
command -v caffeinate >/dev/null || exit 0 # macOS only; no-op on servers

event=$1 pid=$2
[ -n "$pid" ] || exit 0
lease_min=30 # a subagent with no hook activity for this long counts as dead
dir="${TMPDIR:-/tmp}/claude-keep-awake/$pid"
# A killed session never sends SessionEnd: drop state for any claude pid that's gone.
for d in "${dir%/*}"/*/; do
  p=${d%/}; p=${p##*/}
  kill -0 "$p" 2>/dev/null || rm -rf "$d"
done
mkdir -p "$dir"
input=$(cat)
agent=$(jq -r '.agent_id // empty' <<<"$input" 2>/dev/null)

case $event in
  # Tool calls renew a subagent's lease, or mark the main turn busy.
  busy) if [ -n "$agent" ]; then touch "$dir/sub.$agent"; else touch "$dir/main"; fi ;;
  stop) rm -f "$dir/main" ;;
  subagent-start) [ -n "$agent" ] && touch "$dir/sub.$agent" ;;
  subagent-stop) [ -n "$agent" ] && rm -f "$dir/sub.$agent" ;;
  end) rm -rf "$dir" ;;
esac

# Background Bash and Monitor watches outlive the turn and have no completion
# hook, so the command holds its own assertion for as long as its shell ($$ at run time) lives.
# Prepending rather than wrapping in `bash -c` keeps the user's shell, its
# functions and aliases, and needs no requoting.
if [ "$event" = busy ]; then
  jq -c 'select(.hook_event_name == "PreToolUse"
                and ((.tool_name == "Bash" and .tool_input.run_in_background == true) or .tool_name == "Monitor")
                and (.tool_input.command | startswith("caffeinate ") | not))
         | {hookSpecificOutput: {hookEventName: "PreToolUse",
            updatedInput: (.tool_input + {command:
              ("caffeinate -i -w $$ >/dev/null 2>&1 &\n" + .tool_input.command)})}}' \
    <<<"$input" 2>/dev/null
fi

# Subagents that died without SubagentStop stop counting once their lease lapses.
find "$dir" -name 'sub.*' -mmin +"$lease_min" -delete 2>/dev/null

# Matches by command line, so it also kills a `caffeinate -i -w <claude pid>` you
# started by hand; anything with other arguments (e.g. -d) is left alone.
pat="caffeinate -i -w $pid( -t [0-9]+)?\$"
if [ -e "$dir/main" ]; then
  # Main turn: no timeout, since Stop reliably ends it (and -w covers a crash).
  pgrep -qf "caffeinate -i -w $pid\$" ||
    { pkill -f "$pat"; (caffeinate -i -w "$pid" >/dev/null 2>&1 &); }
elif [ -n "$(ls -A "$dir" 2>/dev/null)" ]; then
  # Subagents only: a lease each event renews, so it lapses if their hooks go quiet.
  pkill -f "$pat"; (caffeinate -i -w "$pid" -t $((lease_min * 60)) >/dev/null 2>&1 &)
else
  pkill -f "$pat"
fi
exit 0
