#!/usr/bin/env bash
set -euo pipefail

# Exported by lf and the nix wrapper at runtime.
readonly LF_ID="${id:-}"
readonly LF_FILE="${f:-}"
readonly LF_FX="${fx:-}"
readonly LF_HEIGHT="${lf_height:-0}"
readonly LF_WIDTH="${lf_width:-0}"
readonly LF_PREVIEW="${lf_preview:-false}"
readonly LF_OFFSET="${lf_user_preview_offset:-0}"

lf_send_quoted() {
  local verb="$1" value="$2"
  value="${value//\\/\\\\}"
  value="${value//\"/\\\"}"
  lf -remote "send $LF_ID $verb \"$value\""
}

cmd_sync_preview() {
  if ((LF_WIDTH >= 150)); then
    if [[ "$LF_PREVIEW" != "true" ]]; then
      lf -remote "send $LF_ID set ratios 1:1" >/dev/null 2>&1 || true
      lf -remote "send $LF_ID set preview true" >/dev/null 2>&1 || true
    fi
  elif [[ "$LF_PREVIEW" != "false" ]]; then
    lf -remote "send $LF_ID set preview false" >/dev/null 2>&1 || true
    lf -remote "send $LF_ID set ratios 1" >/dev/null 2>&1 || true
  fi
}

cmd_on_select() {
  if ((LF_OFFSET != 0)); then
    lf -remote "send $LF_ID :set user_preview_offset 0; reload" >/dev/null 2>&1 || true
  fi
}

scroll_preview() {
  local -r direction="$1"
  local page step total max next

  [[ "$LF_PREVIEW" == "true" ]] || return 0
  page=$((LF_HEIGHT > 2 ? LF_HEIGHT - 2 : 1))
  step=$((page > 1 ? page / 2 : 1))

  if [[ "$direction" == "down" ]]; then
    [[ -f "$LF_FILE" && "$(file -Lb --mime-encoding -- "$LF_FILE")" != "binary" ]] || return 0
    total="$(wc -l <"$LF_FILE" 2>/dev/null || echo 0)"
    max=$((total > page ? total - page : 0))
    next=$((LF_OFFSET + step))
    ((next > max)) && next="$max"
  else
    next=$((LF_OFFSET > step ? LF_OFFSET - step : 0))
  fi

  if ((next != LF_OFFSET)); then
    lf -remote "send $LF_ID :set user_preview_offset $next; reload" >/dev/null 2>&1 || true
  fi
}

cmd_copy_clipboard() {
  local -a files copy_cmd
  local target

  [[ -n "$LF_FX" ]] || return 0
  readarray -t files <<<"$LF_FX"
  if (($# == 1)) && [[ "$1" == "--full-path" ]]; then
    target="$LF_FX"
  else
    target="$(basename -a -- "${files[@]}")"
  fi

  read -r -a copy_cmd <<<"${CLIPBOARD_COPY_COMMAND:-wl-copy}"
  printf '%s' "$target" | "${copy_cmd[@]}"
}

cmd_open() {
  local -a files
  local file_path

  case "$(file --mime-type -Lb -- "$LF_FILE")" in
  text/* | application/javascript | application/x-ndjson | application/json | inode/x-empty)
    lf -remote "send $LF_ID \$$EDITOR \$fx"
    ;;
  *)
    [[ -n "$LF_FX" ]] || return 0
    readarray -t files <<<"$LF_FX"
    for file_path in "${files[@]}"; do
      [[ -n "$file_path" ]] || continue
      xdg-open "$file_path" >/dev/null 2>&1 &
    done
    ;;
  esac
}

cmd_drag_out() {
  local -a files
  [[ -n "$LF_FX" ]] || return 0
  readarray -t files <<<"$LF_FX"
  if ((${#files[@]} > 1)); then
    ripdrag -a -x -n -b "${files[@]}" >/dev/null 2>&1 &
  else
    ripdrag -x -n -b "${files[@]}" >/dev/null 2>&1 &
  fi
}

cmd_share() {
  local -a files
  [[ -n "$LF_FX" ]] || return 0
  readarray -t files <<<"$LF_FX"
  wm-share "${files[@]}" >/dev/null 2>&1 &
}

cmd_drag_in() {
  local -a items
  local item

  readarray -t items < <(ripdrag -t -x 2>/dev/null || true)
  for item in "${items[@]}"; do
    [[ -n "$item" ]] || continue
    case "$item" in
    http://* | https://*)
      curl -fsSLO -- "$item" || true
      ;;
    *)
      if [[ -e "$item" ]]; then
        cp -r -- "$item" .
      fi
      ;;
    esac
  done
  lf -remote "send $LF_ID reload" >/dev/null 2>&1 || true
}

cmd_meld_diff() {
  local -a files
  [[ -n "$LF_FX" ]] || return 0
  readarray -t files <<<"$LF_FX"
  meld "${files[@]}" &>/dev/null &
}

cmd_fzf_projects() {
  "${LF_CLEANER:?Missing LF_CLEANER}"

  local result
  result="$(
    FZF_DEFAULT_OPTS="${FZF_DEFAULT_OPTS:-} --height=100% --margin=0 --padding=0" \
      FZF_PROJECTS_HEIGHT="100%" \
      zsh -c '
        source "$1"
        _fzf_projects --print
      ' _ "${LF_FZF_PROJECT_ZSH:?Missing LF_FZF_PROJECT_ZSH}"
  )" || true

  if [[ -n "$result" ]]; then
    lf_send_quoted cd "${FZF_PROJECTS_ROOT_DIRECTORY:-$HOME}/$result"
  fi
}

cmd_fzf_select() {
  "${LF_CLEANER:?Missing LF_CLEANER}"

  local -a env_args=(
    FZF_DEFAULT_OPTS="${FZF_DEFAULT_OPTS:-} ${FZF_CTRL_T_OPTS:-} --height=100% --margin=0 --padding=0"
  )
  if [[ -n "${FZF_CTRL_T_COMMAND:-}" ]]; then
    env_args+=(FZF_DEFAULT_COMMAND="$FZF_CTRL_T_COMMAND")
  fi

  local result lf_cmd
  result="$(
    env "${env_args[@]}" \
      fzf +m \
      --reverse \
      --walker=file,dir,follow,hidden \
      --scheme=path \
      --prompt='Files> ' \
      --preview="LF_PREVIEW_NO_IMAGE=1 lf_user_preview_offset=0 ${LF_PREVIEWER:?Missing LF_PREVIEWER} {} \"\$FZF_PREVIEW_COLUMNS\" 200" \
      --preview-window='right,50%,<100(down,50%)' \
      --height=100% \
      --margin=0 \
      --padding=0
  )" || true

  if [[ -n "$result" ]]; then
    [[ -d "$result" ]] && lf_cmd="cd" || lf_cmd="select"
    lf_send_quoted "$lf_cmd" "$result"
  fi
}

main() {
  local subcommand="${1:?Missing lf subcommand}"
  shift

  case "$subcommand" in
  sync-preview) cmd_sync_preview ;;
  on-select) cmd_on_select ;;
  preview-scroll-down) scroll_preview down ;;
  preview-scroll-up) scroll_preview up ;;
  copy-clipboard) cmd_copy_clipboard "$@" ;;
  open) cmd_open ;;
  drag-out) cmd_drag_out ;;
  drag-in) cmd_drag_in ;;
  share) cmd_share ;;
  meld-diff) cmd_meld_diff ;;
  fzf-projects) cmd_fzf_projects ;;
  fzf-select) cmd_fzf_select ;;
  *)
    echo "Unknown lf subcommand: $subcommand" >&2
    return 2
    ;;
  esac
}

main "$@"
