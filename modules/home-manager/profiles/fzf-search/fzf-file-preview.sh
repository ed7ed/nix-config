#!/usr/bin/env bash
set -euo pipefail

main() {
  local -r target="$1"
  local -r width="${FZF_PREVIEW_COLUMNS:-80}"

  if [[ -d "$target" ]]; then
    exec eza --tree --icons --level=2 --color=always --group-directories-first "$target"
  elif [[ "$(file -Lb --mime-encoding -- "$target")" != "binary" ]]; then
    exec nvim-highlight "$target" 200 "$width" 0
  else
    exec file -Lb -- "$target"
  fi
}

main "$@"
