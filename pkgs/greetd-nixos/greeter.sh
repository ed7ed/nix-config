#!/usr/bin/env bash
# Login screen script run by greetd as the greeter user: starts a minimal
# wayland compositor (hyprland with greeter.lua by default, or
# GREETER_COMPOSITOR_COMMAND when overridden) running the quickshell greeter
# (ui/greeter.qml) and exits with it.

set -euo pipefail

user=${1:-}
if [[ -z $user ]] || ! getent passwd "$user" >/dev/null; then
  user=$(getent passwd | awk -F: '$3 >= 1000 && $3 < 60000 && $7 !~ /(nologin|false)$/ { print $1; exit }')
fi
export GREETER_USER=$user

while IFS='=' read -r key value; do
  case $key in
  XKBLAYOUT | XKBVARIANT) export "GREETER_SPLASH_$key=$value" ;;
  esac
done < <(greeter-layouts /etc/vconsole.conf)

# The greeter user has no writable home of its own for caches/state.
export XDG_CACHE_HOME=$XDG_RUNTIME_DIR/cache
export XDG_STATE_HOME=$XDG_RUNTIME_DIR/state
export XDG_DATA_HOME=$XDG_RUNTIME_DIR/data

if [[ -n ${GREETER_COMPOSITOR_COMMAND:-} ]]; then
  exec systemd-cat --identifier=greeter "$BASH" -c "$GREETER_COMPOSITOR_COMMAND"
else
  exec systemd-cat --identifier=greeter Hyprland --config "${GREETER_HYPR_CONFIG:?}"
fi
