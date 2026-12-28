#!/bin/sh
# Tell WezTerm that Claude Code is blocked on a prompt only you can answer:
# a permission request, a question, a plan to approve, or an MCP form.
#
# Wired to Claude Code's Notification hook by `make claude`. Everything else
# Claude reports (finished a turn, sat idle for a minute, ...) is ignored.
#
# Claude Code runs hooks without a controlling terminal, so we look up the tty
# behind our own WezTerm pane and set the `claude_input` user var there. The
# `user-var-changed` handler in ~/.wezterm.lua turns that into one toast + a tab
# flash. No bell is rung: it is audible in some setups, and carries no identity,
# so it can't be told apart from any other beep in the same pane.

set -u

command -v jq >/dev/null 2>&1 || exit 0
payload=$(cat)

# The hook's matcher filters too; checking here as well keeps sessions that
# still run an older hook configuration quiet.
case "$(printf '%s' "$payload" | jq -r '.notification_type // ""')" in
  permission_prompt | elicitation_dialog | elicitation_url_dialog) ;;
  *) exit 0 ;;
esac
message=$(printf '%s' "$payload" | jq -r '(.message // "") | gsub("\\s+"; " ") | .[0:140]')

# The pane's tty. WEZTERM_PANE is exported into every pane by WezTerm itself.
case "${WEZTERM_PANE:-}" in
  '' | *[!0-9]*) exit 0 ;;
esac
tty_path=$(wezterm cli list --format json 2>/dev/null |
  jq -r --argjson pane "$WEZTERM_PANE" \
    'map(select(.pane_id == $pane)) | .[0].tty_name // ""' 2>/dev/null)
[ -n "$tty_path" ] && [ -w "$tty_path" ] || exit 0

# "<id>|<message>": the id is unique per prompt, so WezTerm can drop duplicates.
encoded=$(printf '%s-%s|%s' "$(date +%s)" "$$" "$message" | base64 | tr -d '\n')
printf '\033]1337;SetUserVar=claude_input=%s\033\\' "$encoded" >"$tty_path" 2>/dev/null || true
exit 0
