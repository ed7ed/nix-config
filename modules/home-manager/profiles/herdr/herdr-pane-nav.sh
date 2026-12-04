#!/usr/bin/env bash

# Focus a neighboring herdr pane or forward the key to a foreground editor (mirrors tmux.conf).

set -euo pipefail

main() {
  local -r direction="$1"
  local -r key="$2"
  local pane_id

  pane_id="${HERDR_ACTIVE_PANE_ID:-$(herdr pane current | jq -r '.result.pane.pane_id // empty')}"
  [[ -n "$pane_id" ]] || return 1

  if herdr-is-editor "$pane_id"; then
    herdr pane send-keys "$pane_id" "$key" >/dev/null
  else
    herdr pane focus --pane "$pane_id" --direction "$direction" >/dev/null
  fi
}

main "$@"
