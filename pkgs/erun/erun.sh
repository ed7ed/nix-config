#!/usr/bin/env bash
set -euo pipefail

if (($# == 0)); then
  echo "Usage: ${0##*/} <script> [args...]" >&2
  exit 2
fi

script_path="${BASH_SOURCE[0]%/*}/../opt/erun/scripts/$1.exs"
shift

exec elixir "$script_path" "$@"
