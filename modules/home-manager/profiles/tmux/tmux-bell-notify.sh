#!/usr/bin/env bash

# Send a desktop notification when a tmux pane rings a bell while unfocused or
# in the background.

set -euo pipefail

main() {
  local -r session="${1:-}"
  local -r window_index="${2:-}"
  local -r window_name="${3:-}"
  local -r window_active="${4:-0}"
  local -r pane_active="${5:-0}"
  local -r pane_cmd="${6:-tmux}"

  # Skip notifications when the user is already focused on this pane.
  if [[ "$window_active" == "1" && "$pane_active" == "1" ]]; then
    local flags
    flags="$(tmux list-clients -t "$session" -F '#{client_flags}' 2>/dev/null || true)"
    if [[ "$flags" =~ (^|[,[:space:]])focused($|[,[:space:]]) ]]; then
      return 0
    fi
  fi

  notify-send -a "$pane_cmd" -u normal "$pane_cmd needs attention" "$session:$window_index $window_name" >/dev/null 2>&1 || true
}

main "$@"
