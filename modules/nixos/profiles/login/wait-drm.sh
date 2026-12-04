#!/usr/bin/env bash
# Wait for the real drm driver to replace simpledrm before greetd starts.
# Without early kms, hyprland can start on simpledrm's card right before the
# real gpu driver unbinds it.

set -euo pipefail
shopt -s nullglob

readonly SIMPLEFB_DIR=/sys/bus/platform/drivers/simple-framebuffer
readonly DRI_DIR=/dev/dri

for fb in "$SIMPLEFB_DIR"/simple-framebuffer.*; do
  udevadm wait --timeout=5 --removed "$fb" || true
done

cards=("$DRI_DIR"/card[0-9]*)
if ((${#cards[@]} == 0)); then
  exec {drm_events}< <(exec timeout 10 udevadm monitor --udev --subsystem-match=drm)
  monitor_pid=$!
  while IFS= read -r -u "$drm_events" event; do
    [[ $event == UDEV* ]] || continue
    cards=("$DRI_DIR"/card[0-9]*)
    ((${#cards[@]} > 0)) && break
  done
  kill "$monitor_pid" 2>/dev/null || true
  wait "$monitor_pid" 2>/dev/null || true
  exec {drm_events}<&-
fi
if ((${#cards[@]} > 0)); then
  udevadm wait --timeout=10 --initialized=true "${cards[@]}" || true
fi
