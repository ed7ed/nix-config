#!/usr/bin/env bash

# Switch to or open a new tmux window for the given process.

set -euo pipefail

main() {
  local -r process_dir="${1:?Missing process_dir argument}"
  local -r process_name="${2:?Missing process_name argument}"
  local target_dir="${process_dir%/}"
  local window_id pane_id pane_dir pane_cmd

  target_dir="${target_dir,,}"
  while IFS=$'\t' read -r window_id pane_id pane_dir pane_cmd; do
    [[ -n "$pane_dir" ]] || continue
    pane_dir="${pane_dir%/}"
    if [[ "${pane_dir,,}" == "$target_dir" && "${pane_cmd,,}" == *"${process_name,,}"* ]]; then
      tmux select-window -t "$window_id"
      tmux select-pane -t "$pane_id"
      return 0
    fi
  done < <(tmux list-panes -s -F $'#{window_id}\t#{pane_id}\t#{pane_current_path}\t#{pane_current_command}')

  tmux new-window -c "$process_dir" "$(command -v "$process_name")"
}

main "$@"
