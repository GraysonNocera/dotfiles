#!/bin/sh
# Records a Claude Code session's state (working / waiting / done) on its tmux
# window as @claude; tmux.conf turns it into a colored dot in the window list.
# Called from the hooks in ~/.claude/settings.json; no argument clears it.
[ -n "$TMUX_PANE" ] || exit 0

claude_state="$1"

# Finishing in the window you're already looking at needs no "done" marker.
if [ "$claude_state" = done ]; then
  is_window_in_view=$(tmux display -p -t "$TMUX_PANE" '#{&&:#{window_active},#{session_attached}}')
  [ "$is_window_in_view" = 1 ] && claude_state=""
fi

if [ -z "$claude_state" ]; then
  tmux set -uw -t "$TMUX_PANE" @claude
else
  tmux set -w -t "$TMUX_PANE" @claude "$claude_state"
fi
exit 0
