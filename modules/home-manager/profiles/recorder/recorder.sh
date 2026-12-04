#!/usr/bin/env bash
set -euo pipefail

RUNTIME_DIR="${WM_RECORDER_RUNTIME_DIR:-${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/wm-recorder}"
PID_FILE="$RUNTIME_DIR/pid"
UI_PID_FILE="$RUNTIME_DIR/ui.pid"
STATE_FILE="$RUNTIME_DIR/state"
CURRENT_FILE="$RUNTIME_DIR/current_file"

OUTPUT_DIR="${WM_RECORDER_OUTPUT_DIR:-$HOME/Music/recordings}"
FFMPEG="${WM_RECORDER_FFMPEG:-ffmpeg}"
QUICKSHELL="${WM_RECORDER_QUICKSHELL:-quickshell}"
QML_DIR="${WM_RECORDER_QML_DIR:-}"
WL_COPY="${WM_RECORDER_WL_COPY:-wl-copy}"

mkdir -p "$RUNTIME_DIR"

is_running() {
  local pid_file="$1"
  [[ -f "$pid_file" ]] || return 1
  local pid
  pid=$(<"$pid_file")
  [[ "$pid" =~ ^[1-9][0-9]*$ ]] && kill -0 "$pid" 2>/dev/null
}

start_recording() {
  mkdir -p "$OUTPUT_DIR"

  local output_file
  output_file="$OUTPUT_DIR/recording-$(date '+%Y-%m-%d_%H-%M-%S').mp3"

  # Close any lingering "saved" banner before starting a new recording.
  if is_running "$UI_PID_FILE"; then
    kill "$(<"$UI_PID_FILE")" 2>/dev/null || true
    rm -f -- "$UI_PID_FILE"
  fi

  printf '%s\n' "$output_file" >"$CURRENT_FILE"
  printf 'recording\n' >"$STATE_FILE"

  # Capture default pipewire/pulseaudio microphone directly to mp3.
  nohup "$FFMPEG" -hide_banner -loglevel error -y \
    -f pulse -i default \
    -ac 1 -c:a libmp3lame -q:a 2 \
    "$output_file" </dev/null >/dev/null 2>&1 9>&- &
  printf '%s\n' "$!" >"$PID_FILE"

  # Show the bottom-center quickshell recording banner.
  if [[ -n "$QML_DIR" ]]; then
    WM_RECORDER_STATE_FILE="$STATE_FILE" \
      nohup "$QUICKSHELL" -p "$QML_DIR" </dev/null >/dev/null 2>&1 9>&- &
    printf '%s\n' "$!" >"$UI_PID_FILE"
  fi
}

stop_recording() {
  local pid steps=0
  pid=$(<"$PID_FILE")
  rm -f -- "$PID_FILE"

  # Sigterm lets ffmpeg flush buffers and finalize the mp3 cleanly; fall back to sigkill after 5s.
  kill -TERM "$pid" 2>/dev/null || true
  while kill -0 "$pid" 2>/dev/null && ((steps++ < 120)); do
    if ((steps == 100)); then
      kill -KILL "$pid" 2>/dev/null || true
    fi
    sleep 0.05
  done

  local output_file=""
  [[ -f "$CURRENT_FILE" ]] && output_file=$(<"$CURRENT_FILE")

  if [[ -n "$output_file" && -s "$output_file" ]]; then
    printf '%s' "$output_file" | "$WL_COPY" >/dev/null 2>&1 9>&-
    printf 'saved\n' >"$STATE_FILE"
  else
    [[ -n "$output_file" ]] && rm -f -- "$output_file"
    printf 'error\n' >"$STATE_FILE"
  fi
}

toggle_recording() {
  if is_running "$PID_FILE"; then
    stop_recording
  else
    start_recording
  fi
}

# Serialize rapid keypresses.
exec 9>"$RUNTIME_DIR/lock"
flock 9

case "${1:-toggle}" in
toggle) toggle_recording ;;
start) is_running "$PID_FILE" || start_recording ;;
stop)
  if is_running "$PID_FILE"; then
    stop_recording
  fi
  ;;
status) is_running "$PID_FILE" && echo "recording" || echo "idle" ;;
*)
  echo "Usage: $(basename "$0") [toggle|start|stop|status]" >&2
  exit 2
  ;;
esac
