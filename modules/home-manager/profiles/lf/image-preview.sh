#!/usr/bin/env bash

# shellcheck source-path=SCRIPTDIR
# Kitty graphics protocol image previewer and cleaner for lf.
#
# Mirrors how snacks.nvim renders images in ghostty (directly and inside tmux):
#   1. Ensures a png is available (direct for pngs; cached conversion under
#      $XDG_CACHE_HOME/lf/image-preview for other images, pdfs, postscript/eps,
#      videos, and audio files with embedded cover art).
#   2. Computes aspect-ratio-preserving cell dimensions from /dev/tty pixel metrics.
#   3. Transmits the png via kitty graphics (`t=f` locally, chunked `t=d` over ssh)
#      and creates a virtual placement (`a=p,U=1`) written to /dev/tty (dcs-wrapped
#      when inside tmux).
#   4. Emits a unicode placeholder grid (`U+10EEEE` + row/col diacritics on col 0,
#      bare `U+10EEEE` on subsequent cols) to stdout so lf's tui owns clipping and
#      clearing natively.
#
# Subcommands:
#   render <file> <width> <height> [mimetype]   Transmit, place, and print placeholder grid.
#   clean                                       Free lf's kitty image slot.

set -euo pipefail

# Ensure utf-8 locale before loading unicode placeholder literals in kitty-graphics.sh.
if [[ "${LC_ALL:-${LC_CTYPE:-${LANG:-}}}" != *[Uu][Tt][Ff]*8* ]]; then
  export LC_ALL=C.UTF-8
fi

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"

# shellcheck source=kitty-graphics.sh
source "${LF_KITTY_GRAPHICS:-${SCRIPT_DIR}/kitty-graphics.sh}"

readonly MAX_RENDER_DIM="1920x1080>"
readonly FFMPEG_SCALE="scale='min(1920,iw)':'min(1080,ih)':force_original_aspect_ratio=decrease"
readonly CONVERT_TIMEOUT=15

# ==============================================================================
# Png header validation
# ==============================================================================

# Validate a file's 24-byte png signature + ihdr chunk and print "<width> <height>".
read_png_size() {
  local path="$1"
  [[ -f "$path" && -r "$path" ]] || return 1

  local hex
  hex="$(od -An -tx1 -N24 -w24 -v -- "$path" 2>/dev/null)" || return 1

  local -a bytes=()
  read -ra bytes <<<"$hex"
  ((${#bytes[@]} == 24)) || return 1

  local IFS=' '
  # Png magic signature (\x89PNG\r\n\x1a\n) and ihdr chunk type ("IHDR").
  [[ "${bytes[*]:0:8}" == "89 50 4e 47 0d 0a 1a 0a" ]] || return 1
  [[ "${bytes[*]:12:4}" == "49 48 44 52" ]] || return 1

  # Big-endian uint32 width (bytes 16..19) and height (bytes 20..23).
  local width=$((16#${bytes[16]}${bytes[17]}${bytes[18]}${bytes[19]}))
  local height=$((16#${bytes[20]}${bytes[21]}${bytes[22]}${bytes[23]}))
  ((width > 0 && height > 0)) || return 1

  printf '%d %d\n' "$width" "$height"
}

# ==============================================================================
# Source classification, tool resolution & png conversion cache
# ==============================================================================

_lowercase_extension() {
  local path="$1"
  local base="${path##*/}"

  if [[ "$base" == ?*.* ]]; then
    local ext=".${base##*.}"
    printf '%s\n' "${ext,,}"
  else
    printf '\n'
  fi
}

classify_source() {
  local src_path="$1"
  local mime="${2,,}"
  local ext
  ext="$(_lowercase_extension "$src_path")"

  if [[ "$mime" == "application/pdf" || "$ext" == ".pdf" ]]; then
    printf 'pdf\n'
    return 0
  fi

  case "$mime" in
  application/postscript | application/eps | image/x-eps)
    printf 'postscript\n'
    return 0
    ;;
  esac
  case "$ext" in
  .ps | .eps | .ai)
    printf 'postscript\n'
    return 0
    ;;
  esac

  case "$mime" in
  video/*)
    printf 'video\n'
    return 0
    ;;
  audio/*)
    printf 'audio\n'
    return 0
    ;;
  image/svg+xml)
    printf 'vector\n'
    return 0
    ;;
  esac

  case "$ext" in
  .svg | .svgz | .mvg)
    printf 'vector\n'
    return 0
    ;;
  esac

  printf 'image\n'
}

cache_path_for() {
  local real_path="$1"

  local stat_out mtime_sec mtime_human size
  stat_out="$(stat -c '%Y|%y|%s' -- "$real_path" 2>/dev/null)" || return 1
  IFS='|' read -r mtime_sec mtime_human size <<<"$stat_out"

  local frac="000000000"
  if [[ "$mtime_human" == *.* ]]; then
    frac="${mtime_human#*.}"
    frac="${frac%% *}"
  fi
  local mtime_ns="${mtime_sec}${frac}"

  local cache_base="${XDG_CACHE_HOME:-${HOME}/.cache}"
  local cache_dir="${cache_base}/lf/image-preview"
  mkdir -p -- "$cache_dir" 2>/dev/null || return 1

  local hash
  hash="$(printf '%s\0%s\0%s' "$real_path" "$mtime_ns" "$size" | sha256sum)"
  printf '%s/%s.png\n' "$cache_dir" "${hash:0:16}"
}

_try_convert() {
  local tmp_path="$1"
  local cache_path="$2"
  shift 2

  if timeout "$CONVERT_TIMEOUT" "$@" >/dev/null 2>&1; then
    local size
    if size="$(read_png_size "$tmp_path")"; then
      mv -f -- "$tmp_path" "$cache_path"
      printf '%s\n' "$size"
      return 0
    fi
  fi

  rm -f -- "$tmp_path"
  return 1
}

_convert_with_ffmpeg() {
  local ffmpeg="$1"
  local src_path="$2"
  local tmp_path="$3"
  local cache_path="$4"
  local seek="${5:-}"

  local -a cmd=("$ffmpeg" -hide_banner -loglevel error -y)
  if [[ -n "$seek" ]]; then
    cmd+=(-ss "$seek")
  fi
  cmd+=(
    -i "$src_path"
    -map 0:v:0
    -frames:v 1
    -vf "$FFMPEG_SCALE"
    -f image2
    -vcodec png
    "$tmp_path"
  )

  _try_convert "$tmp_path" "$cache_path" "${cmd[@]}"
}

_convert_with_magick() {
  local magick="$1"
  local src_path="$2"
  local tmp_path="$3"
  local cache_path="$4"
  local mode="$5"

  local ext src_link
  ext="$(_lowercase_extension "$src_path")"
  # Symlink into the cache dir so filenames containing '[' or ']' don't break imagemagick's [0] selector.
  src_link="${tmp_path%.png}.src${ext}"
  ln -sf -- "$src_path" "$src_link"

  local -a cmd=("$magick")
  if [[ "$mode" == "vector" ]]; then
    cmd+=(-density 192 -background none "${src_link}[0]" -scale "$MAX_RENDER_DIM" "png:${tmp_path}")
  else
    cmd+=("${src_link}[0]" -auto-orient -scale "$MAX_RENDER_DIM" "png:${tmp_path}")
  fi

  local rc=0
  _try_convert "$tmp_path" "$cache_path" "${cmd[@]}" || rc=$?
  rm -f -- "$src_link"
  return "$rc"
}

convert_to_png() {
  local kind="$1"
  local src_path="$2"
  local tmp_path="$3"
  local cache_path="$4"

  case "$kind" in
  pdf)
    local pdftoppm="${LF_PDFTOPPM:-pdftoppm}"
    local prefix="${tmp_path%.png}"
    _try_convert "$tmp_path" "$cache_path" \
      "$pdftoppm" -png -f 1 -l 1 -singlefile -r 150 -scale-to 1920 "$src_path" "$prefix"
    ;;

  postscript)
    local gs="${LF_GS:-gs}"
    _try_convert "$tmp_path" "$cache_path" \
      "$gs" -q -dSAFER -dBATCH -dNOPAUSE -dFirstPage=1 -dLastPage=1 \
      -sDEVICE=png16m -r150 -dTextAlphaBits=4 -dGraphicsAlphaBits=4 -dEPSCrop \
      "-sOutputFile=${tmp_path}" "$src_path"
    ;;

  video)
    local ffmpeg="${LF_FFMPEG:-ffmpeg}"
    _convert_with_ffmpeg "$ffmpeg" "$src_path" "$tmp_path" "$cache_path" "1" ||
      _convert_with_ffmpeg "$ffmpeg" "$src_path" "$tmp_path" "$cache_path"
    ;;

  audio)
    local ffmpeg="${LF_FFMPEG:-ffmpeg}"
    _convert_with_ffmpeg "$ffmpeg" "$src_path" "$tmp_path" "$cache_path"
    ;;

  vector)
    local magick="${LF_MAGICK:-magick}"
    _convert_with_magick "$magick" "$src_path" "$tmp_path" "$cache_path" "vector"
    ;;

  image)
    local magick="${LF_MAGICK:-magick}"
    _convert_with_magick "$magick" "$src_path" "$tmp_path" "$cache_path" "image"
    ;;

  *)
    return 1
    ;;
  esac
}

# Ensure a png preview exists for src_path and print "<width>\t<height>\t<png_path>".
ensure_png() {
  local src_path="$1"
  local mimetype="$2"
  local real_path size target_png

  real_path="$(realpath -- "$src_path" 2>/dev/null)" || return 1
  [[ -f "$real_path" ]] || return 1

  if size="$(read_png_size "$real_path")"; then
    target_png="$real_path"
  else
    target_png="$(cache_path_for "$real_path")" || return 1
    if ! size="$(read_png_size "$target_png")"; then
      size="$(convert_to_png "$(classify_source "$real_path" "$mimetype")" "$real_path" "${target_png}.$$.tmp.png" "$target_png")" || return 1
    fi
  fi

  printf '%s\t%s\n' "${size/ /$'\t'}" "$target_png"
}

# ==============================================================================
# Subcommands
# ==============================================================================

parse_int() {
  local raw="$1"
  [[ "$raw" =~ ^[[:space:]]*([+-]?)([0-9]+)[[:space:]]*$ ]] || return 1

  local sign="${BASH_REMATCH[1]}"
  local digits="${BASH_REMATCH[2]}"
  printf '%d\n' $((${sign}10#${digits}))
}

cmd_render() {
  (($# >= 3)) || return 1

  local src_path="$1"
  local max_cols max_rows
  max_cols="$(parse_int "$2")" || return 1
  max_rows="$(parse_int "$3")" || return 1
  if ((max_cols == 0)); then
    max_cols=80
  fi
  if ((max_rows == 0)); then
    max_rows=40
  fi
  local mimetype="${4:-}"

  is_supported_terminal || return 1

  local tty_fd
  { exec {tty_fd}<>/dev/tty; } 2>/dev/null || return 1

  local png_info img_w img_h png_path
  if ! png_info="$(ensure_png "$src_path" "$mimetype")"; then
    exec {tty_fd}>&-
    return 1
  fi
  IFS=$'\t' read -r img_w img_h png_path <<<"$png_info"

  local cell_w cell_h fit_cols fit_rows
  read -r cell_w cell_h < <(get_cell_size "$tty_fd")
  read -r fit_cols fit_rows < <(fit_cells "$img_w" "$img_h" "$max_cols" "$max_rows" "$cell_w" "$cell_h")

  transmit_png "$tty_fd" "$KITTY_IMAGE_ID" "$png_path"
  place_image "$tty_fd" "$KITTY_IMAGE_ID" "$fit_cols" "$fit_rows"
  exec {tty_fd}>&-

  render_placeholder_grid "$KITTY_IMAGE_SGR" "$fit_cols" "$fit_rows"
}

cmd_clean() {
  is_supported_terminal || return 0

  local tty_fd
  { exec {tty_fd}<>/dev/tty; } 2>/dev/null || return 0

  delete_image "$tty_fd" "$KITTY_IMAGE_ID"
  exec {tty_fd}>&-
}

main() {
  (($# >= 1)) || return 1

  local subcmd="$1"
  shift

  case "$subcmd" in
  render) cmd_render "$@" ;;
  clean) cmd_clean ;;
  *) return 1 ;;
  esac
}

main "$@"
