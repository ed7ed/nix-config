#!/usr/bin/env bash
set -euo pipefail

main() {
  local env_before

  if [[ "$1" == "--require-graphical" ]]; then
    shift
    systemctl --user is-active --quiet graphical-session.target || return 0
    env_before="$(systemctl --user show-environment)"
    systemctl --user import-environment "$@"
    [[ "$env_before" != "$(systemctl --user show-environment)" ]] || return 0
  else
    systemctl --user import-environment "$@"
  fi

  systemctl --user try-restart \
    xdg-desktop-portal-hyprland.service \
    xdg-desktop-portal-gtk.service \
    xdg-desktop-portal.service || true
  systemctl --user try-restart elephant.service || true
}

main "$@"
