#!/bin/sh
# Tell the terminal that Claude Code needs you, or finished its turn.
#
# Wired to Claude Code's Notification and Stop hooks by `make claude`, which
# merges them into ~/.claude/settings.json.
#
# Claude Code runs hooks without a controlling terminal, so `printf > /dev/tty`
# fails here. Instead we look up the tty behind our own WezTerm pane and set the
# `notify` user var there. WezTerm's `user-var-changed` handler (~/.wezterm.lua)
# turns that into a desktop toast + tab flash when you're not already looking
# at that pane. No bell and no sound: the var alone is the signal.

set -u

payload=$(cat)

if command -v jq >/dev/null 2>&1; then
  event=$(printf '%s' "$payload" | jq -r '.hook_event_name // ""')
  message=$(printf '%s' "$payload" | jq -r '(.message // "") | gsub("\\s+"; " ") | .[0:140]')
else
  # Good enough without jq: both fields are plain strings in the hook payload.
  event=$(printf '%s' "$payload" | sed -n 's/.*"hook_event_name" *: *"\([^"]*\)".*/\1/p')
  message=$(printf '%s' "$payload" | sed -n 's/.*"message" *: *"\([^"]*\)".*/\1/p')
fi

case "$event" in
  Stop) kind=claude-done; message= ;;
  *)    kind=claude-waiting ;;
esac

# The pane's tty. WEZTERM_PANE is exported into every pane by WezTerm itself.
tty_path=
case "${WEZTERM_PANE:-}" in
  '' | *[!0-9]*) ;;
  *)
    tty_path=$(wezterm cli list --format json 2>/dev/null |
      jq -r --argjson pane "$WEZTERM_PANE" \
        'map(select(.pane_id == $pane)) | .[0].tty_name // ""' 2>/dev/null)
    ;;
esac

# Fallback for non-WezTerm terminals: the tty of whoever spawned this hook.
if [ -z "$tty_path" ]; then
  parent_tty=$(ps -o tty= -p "${PPID:-0}" 2>/dev/null | tr -d '[:space:]')
  case "$parent_tty" in
    '' | '??') ;;
    /dev/*) tty_path="$parent_tty" ;;
    *) tty_path="/dev/$parent_tty" ;;
  esac
fi

[ -n "$tty_path" ] && [ -w "$tty_path" ] || exit 0

# "<kind>|<message>|<epoch>": the epoch makes every payload differ, so WezTerm
# fires user-var-changed even when the same event happens twice in a row.
encoded=$(printf '%s|%s|%s' "$kind" "$message" "$(date +%s)" | base64 | tr -d '\n')
printf '\033]1337;SetUserVar=notify=%s\033\\' "$encoded" >"$tty_path" 2>/dev/null || true
exit 0
