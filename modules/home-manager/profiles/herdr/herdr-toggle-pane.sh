#!/usr/bin/env bash

# Switch to or open a new herdr tab for the given process (mirrors tmux-toggle-pane.sh).

set -euo pipefail

active_pane_id() {
  local pane_id="${HERDR_ACTIVE_PANE_ID:-${HERDR_PANE_ID:-}}"
  if [[ -z "$pane_id" ]]; then
    pane_id="$(herdr pane current | jq -r '.result.pane.pane_id // empty')"
  fi
  printf '%s' "$pane_id"
}

resolve_target_cwd() {
  local -r target_path="${1:-}"
  if [[ -n "$target_path" ]]; then
    if [[ -d "$target_path" ]]; then
      printf '%s' "$target_path"
      return 0
    fi
    if [[ -e "$target_path" ]]; then
      dirname -- "$target_path"
      return 0
    fi
  fi
  if [[ -n "${HERDR_PANE_ID:-}" ]]; then
    printf '%s' "$PWD"
  fi
}

main() {
  local -r mode="${1:?Missing mode (toggle|open|open-or-send)}"
  local -r process_name="${2:?Missing process_name}"
  local target_path="" process_bin workspace_id process_dir current_pane panes_json tab_id pane_id pane_dir proc_json created new_pane_id run_cmd
  local -a create_args

  case "$mode" in
  open-or-send)
    shift 2
    if (($# == 0)); then
      echo "Missing key(s) for open-or-send" >&2
      return 1
    fi
    pane_id="$(active_pane_id)"
    if [[ -n "$pane_id" ]] && herdr-is-editor "$pane_id"; then
      herdr pane send-keys "$pane_id" "$@" >/dev/null
      return 0
    fi
    ;;
  open)
    target_path="${3:-}"
    ;;
  toggle)
    ;;
  *)
    echo "Unknown mode: $mode" >&2
    return 1
    ;;
  esac

  process_bin="$(command -v "$process_name")"
  workspace_id="${HERDR_ACTIVE_WORKSPACE_ID:-${HERDR_WORKSPACE_ID:-}}"
  process_dir="${HERDR_ACTIVE_PANE_CWD:-$(resolve_target_cwd "$target_path")}"

  if [[ -z "$workspace_id" || -z "$process_dir" ]]; then
    current_pane="$(herdr pane current)"
    workspace_id="${workspace_id:-$(jq -r '.result.pane.workspace_id // empty' <<<"$current_pane")}"
    process_dir="${process_dir:-$(jq -r '.result.pane.foreground_cwd // .result.pane.cwd // empty' <<<"$current_pane")}"
  fi

  if [[ -z "$workspace_id" ]]; then
    return 1
  fi

  if [[ "$mode" == "toggle" ]]; then
    local target_dir="${process_dir%/}"
    target_dir="${target_dir,,}"
    panes_json="$(herdr pane list --workspace "$workspace_id")"
    while IFS=$'\t' read -r tab_id pane_id pane_dir; do
      [[ -n "$pane_id" ]] || continue
      if [[ -n "$process_dir" ]]; then
        [[ -n "$pane_dir" ]] || continue
        pane_dir="${pane_dir%/}"
        [[ "${pane_dir,,}" == "$target_dir" ]] || continue
      fi
      proc_json="$(herdr pane process-info --pane "$pane_id" 2>/dev/null || true)"
      if jq -e --arg name "${process_name,,}" \
        '(.result.process_info.foreground_processes // []) | any((.name // "" | ascii_downcase) | contains($name))' \
        <<<"$proc_json" >/dev/null 2>&1; then
        herdr tab focus "$tab_id" >/dev/null
        return 0
      fi
    done < <(jq -r '.result.panes[] | [.tab_id, .pane_id, (.foreground_cwd // .cwd // "")] | @tsv' <<<"$panes_json")
  fi

  create_args=(tab create --workspace "$workspace_id" --focus)
  if [[ -n "$process_dir" ]]; then
    create_args+=(--cwd "$process_dir")
  fi

  created="$(herdr "${create_args[@]}")"
  new_pane_id="$(jq -r '.result.root_pane.pane_id // empty' <<<"$created")"

  if [[ -n "$new_pane_id" ]]; then
    run_cmd="exec $(printf '%q' "$process_bin")"
    if [[ -n "$target_path" ]]; then
      run_cmd+=" $(printf '%q' "$target_path")"
    fi
    herdr pane run "$new_pane_id" "$run_cmd" >/dev/null
  fi
}

main "$@"
