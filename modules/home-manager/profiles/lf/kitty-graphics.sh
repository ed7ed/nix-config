#!/usr/bin/env bash
# shellcheck disable=SC2034 # Constants are also used by image-preview.sh.
# Kitty graphics protocol primitives, terminal detection, and placeholder rendering.

set -euo pipefail

[[ -n "${_KITTY_GRAPHICS_LOADED:-}" ]] && return 0
readonly _KITTY_GRAPHICS_LOADED=1

# ==============================================================================
# Constants & kitty unicode placeholder diacritics
# ==============================================================================

# Fixed 256-color palette index in [16, 29]: preserved verbatim by lf/tcell and tmux
# regardless of COLORTERM, and below snacks.nvim's image ids (which start at 31).
readonly KITTY_IMAGE_ID=17
readonly KITTY_IMAGE_SGR=$'\x1b[38;5;17m'
readonly KITTY_SGR_RESET=$'\x1b[0m'
readonly KITTY_PLACEHOLDER=$'\U0010eeee'
readonly KITTY_CHUNK_SIZE=4096

readonly DEFAULT_CELL_WIDTH="9.0"
readonly DEFAULT_CELL_HEIGHT="18.0"

# Kitty unicode placeholder row/column diacritics table (297 entries).
# Spec: https://sw.kovidgoyal.net/kitty/graphics-protocol/#unicode-placeholders
readonly -a KITTY_DIACRITICS=(
  $'\u0305' $'\u030D' $'\u030E' $'\u0310' $'\u0312' $'\u033D' $'\u033E' $'\u033F'
  $'\u0346' $'\u034A' $'\u034B' $'\u034C' $'\u0350' $'\u0351' $'\u0352' $'\u0357'
  $'\u035B' $'\u0363' $'\u0364' $'\u0365' $'\u0366' $'\u0367' $'\u0368' $'\u0369'
  $'\u036A' $'\u036B' $'\u036C' $'\u036D' $'\u036E' $'\u036F' $'\u0483' $'\u0484'
  $'\u0485' $'\u0486' $'\u0487' $'\u0592' $'\u0593' $'\u0594' $'\u0595' $'\u0597'
  $'\u0598' $'\u0599' $'\u059C' $'\u059D' $'\u059E' $'\u059F' $'\u05A0' $'\u05A1'
  $'\u05A8' $'\u05A9' $'\u05AB' $'\u05AC' $'\u05AF' $'\u05C4' $'\u0610' $'\u0611'
  $'\u0612' $'\u0613' $'\u0614' $'\u0615' $'\u0616' $'\u0617' $'\u0657' $'\u0658'
  $'\u0659' $'\u065A' $'\u065B' $'\u065D' $'\u065E' $'\u06D6' $'\u06D7' $'\u06D8'
  $'\u06D9' $'\u06DA' $'\u06DB' $'\u06DC' $'\u06DF' $'\u06E0' $'\u06E1' $'\u06E2'
  $'\u06E4' $'\u06E7' $'\u06E8' $'\u06EB' $'\u06EC' $'\u0730' $'\u0732' $'\u0733'
  $'\u0735' $'\u0736' $'\u073A' $'\u073D' $'\u073F' $'\u0740' $'\u0741' $'\u0743'
  $'\u0745' $'\u0747' $'\u0749' $'\u074A' $'\u07EB' $'\u07EC' $'\u07ED' $'\u07EE'
  $'\u07EF' $'\u07F0' $'\u07F1' $'\u07F3' $'\u0816' $'\u0817' $'\u0818' $'\u0819'
  $'\u081B' $'\u081C' $'\u081D' $'\u081E' $'\u081F' $'\u0820' $'\u0821' $'\u0822'
  $'\u0823' $'\u0825' $'\u0826' $'\u0827' $'\u0829' $'\u082A' $'\u082B' $'\u082C'
  $'\u082D' $'\u0951' $'\u0953' $'\u0954' $'\u0F82' $'\u0F83' $'\u0F86' $'\u0F87'
  $'\u135D' $'\u135E' $'\u135F' $'\u17DD' $'\u193A' $'\u1A17' $'\u1A75' $'\u1A76'
  $'\u1A77' $'\u1A78' $'\u1A79' $'\u1A7A' $'\u1A7B' $'\u1A7C' $'\u1B6B' $'\u1B6D'
  $'\u1B6E' $'\u1B6F' $'\u1B70' $'\u1B71' $'\u1B72' $'\u1B73' $'\u1CD0' $'\u1CD1'
  $'\u1CD2' $'\u1CDA' $'\u1CDB' $'\u1CE0' $'\u1DC0' $'\u1DC1' $'\u1DC3' $'\u1DC4'
  $'\u1DC5' $'\u1DC6' $'\u1DC7' $'\u1DC8' $'\u1DC9' $'\u1DCB' $'\u1DCC' $'\u1DD1'
  $'\u1DD2' $'\u1DD3' $'\u1DD4' $'\u1DD5' $'\u1DD6' $'\u1DD7' $'\u1DD8' $'\u1DD9'
  $'\u1DDA' $'\u1DDB' $'\u1DDC' $'\u1DDD' $'\u1DDE' $'\u1DDF' $'\u1DE0' $'\u1DE1'
  $'\u1DE2' $'\u1DE3' $'\u1DE4' $'\u1DE5' $'\u1DE6' $'\u1DFE' $'\u20D0' $'\u20D1'
  $'\u20D4' $'\u20D5' $'\u20D6' $'\u20D7' $'\u20DB' $'\u20DC' $'\u20E1' $'\u20E7'
  $'\u20E9' $'\u20F0' $'\u2CEF' $'\u2CF0' $'\u2CF1' $'\u2DE0' $'\u2DE1' $'\u2DE2'
  $'\u2DE3' $'\u2DE4' $'\u2DE5' $'\u2DE6' $'\u2DE7' $'\u2DE8' $'\u2DE9' $'\u2DEA'
  $'\u2DEB' $'\u2DEC' $'\u2DED' $'\u2DEE' $'\u2DEF' $'\u2DF0' $'\u2DF1' $'\u2DF2'
  $'\u2DF3' $'\u2DF4' $'\u2DF5' $'\u2DF6' $'\u2DF7' $'\u2DF8' $'\u2DF9' $'\u2DFA'
  $'\u2DFB' $'\u2DFC' $'\u2DFD' $'\u2DFE' $'\u2DFF' $'\uA66F' $'\uA67C' $'\uA67D'
  $'\uA6F0' $'\uA6F1' $'\uA8E0' $'\uA8E1' $'\uA8E2' $'\uA8E3' $'\uA8E4' $'\uA8E5'
  $'\uA8E6' $'\uA8E7' $'\uA8E8' $'\uA8E9' $'\uA8EA' $'\uA8EB' $'\uA8EC' $'\uA8ED'
  $'\uA8EE' $'\uA8EF' $'\uA8F0' $'\uA8F1' $'\uAAB0' $'\uAAB2' $'\uAAB3' $'\uAAB7'
  $'\uAAB8' $'\uAABE' $'\uAABF' $'\uAAC1' $'\uFE20' $'\uFE21' $'\uFE22' $'\uFE23'
  $'\uFE24' $'\uFE25' $'\uFE26' $'\U00010A0F' $'\U00010A38' $'\U0001D185' $'\U0001D186' $'\U0001D187'
  $'\U0001D188' $'\U0001D189' $'\U0001D1AA' $'\U0001D1AB' $'\U0001D1AC' $'\U0001D1AD' $'\U0001D242' $'\U0001D243'
  $'\U0001D244'
)

# ==============================================================================
# Terminal & tmux detection
# ==============================================================================

in_tmux() {
  [[ -n "${TMUX:-}" ]]
}

is_remote_session() {
  [[ -n "${SSH_CLIENT:-}" || -n "${SSH_CONNECTION:-}" ]]
}

tmux_query() {
  local fmt="$1"
  in_tmux || return 1

  local out
  out="$(timeout 1 tmux display-message -p "$fmt" 2>/dev/null)" || return 1

  out="${out#"${out%%[![:space:]]*}"}"
  out="${out%"${out##*[![:space:]]}"}"
  [[ -n "$out" ]] || return 1
  printf '%s\n' "$out"
}

_matches_supported_term() {
  local value="${1,,}"
  [[ "$value" == *ghostty* || "$value" == *kitty* ]]
}

is_supported_terminal() {
  local term="${TERM:-}"
  local term_program="${TERM_PROGRAM:-}"

  if _matches_supported_term "$term"; then
    return 0
  fi

  case "${term_program,,}" in
  ghostty | kitty) return 0 ;;
  esac

  if [[ -n "${GHOSTTY_RESOURCES_DIR:-}" || -n "${KITTY_WINDOW_ID:-}" ]]; then
    return 0
  fi

  local client_term
  client_term="$(tmux_query '#{client_termname}')" || return 1
  _matches_supported_term "$client_term"
}

# ==============================================================================
# Terminal cell pixel geometry & aspect-ratio fitting
# ==============================================================================

query_tty_cell_size() {
  local tty_fd="$1"

  local metrics
  metrics="$(
    LC_ALL=C perl -e '
      my $tiocgwinsz = ($^O eq "darwin") ? 0x40087468 : 0x5413;
      my $buf = "\0" x 8;
      ioctl(STDIN, $tiocgwinsz, $buf) or exit 1;
      my ($rows, $cols, $xpixel, $ypixel) = unpack("SSSS", $buf);
      exit 1 unless $rows > 0 && $cols > 0 && $xpixel > 0 && $ypixel > 0;
      printf "%.6f %.6f\n", $xpixel / $cols, $ypixel / $rows;
    ' <&"$tty_fd" 2>/dev/null
  )" || return 1

  [[ -n "$metrics" ]] || return 1
  printf '%s\n' "$metrics"
}

query_tmux_cell_size() {
  local out cell_w cell_h
  out="$(tmux_query '#{client_cell_width} #{client_cell_height}')" || return 1
  read -r cell_w cell_h <<<"$out"

  LC_ALL=C awk -v cw="${cell_w:-0}" -v ch="${cell_h:-0}" '
    BEGIN {
      if ((cw + 0) > 0 && (ch + 0) > 0) {
        printf "%.6f %.6f\n", cw + 0, ch + 0
        exit 0
      }
      exit 1
    }
  '
}

get_cell_size() {
  local tty_fd="$1"

  if query_tty_cell_size "$tty_fd"; then
    return 0
  fi

  if query_tmux_cell_size; then
    return 0
  fi

  printf '%s %s\n' "$DEFAULT_CELL_WIDTH" "$DEFAULT_CELL_HEIGHT"
}

# Fit an image of (img_w x img_h) pixels into (max_cols x max_rows) cells
# preserving aspect ratio without upscaling. Prints "<cols> <rows>".
fit_cells() {
  local img_w="$1"
  local img_h="$2"
  local max_cols="$3"
  local max_rows="$4"
  local cell_w="$5"
  local cell_h="$6"
  local max_diacritics="${#KITTY_DIACRITICS[@]}"

  LC_ALL=C awk \
    -v img_w="$img_w" \
    -v img_h="$img_h" \
    -v max_cols="$max_cols" \
    -v max_rows="$max_rows" \
    -v cell_w="$cell_w" \
    -v cell_h="$cell_h" \
    -v max_diacritics="$max_diacritics" '
    function ceil(x) { return int(x) + (x > int(x) ? 1 : 0) }
    function round(x,    lo, frac) {
      lo = int(x)
      frac = x - lo
      if (frac > 0.5) return lo + 1
      if (frac < 0.5) return lo
      return (lo % 2 == 0) ? lo : lo + 1
    }
    function max(a, b) { return a > b ? a : b }
    function min(a, b) { return a < b ? a : b }

    BEGIN {
      max_cols = max(1, max_cols)
      max_rows = max(1, min(max_rows, max_diacritics))

      img_cols = img_w / cell_w
      img_rows = img_h / cell_h

      if (img_cols <= max_cols && img_rows <= max_rows) {
        cols = max(1, ceil(img_cols))
        rows = max(1, ceil(img_rows))
      } else {
        scale = min(max_cols / img_cols, max_rows / img_rows)
        cols = max(1, min(max_cols, round(img_cols * scale)))
        rows = max(1, min(max_rows, round(img_rows * scale)))
      }

      printf "%d %d\n", cols, rows
    }
  '
}

# ==============================================================================
# Kitty graphics protocol framing, transmission, placement & placeholders
# ==============================================================================

# Build a silenced (q=2) kitty apc escape sequence, dcs-wrapped when inside tmux.
format_kitty_escape() {
  local params="$1"
  local payload="${2:-}"
  local esc=$'\x1b'

  local seq="${esc}_G${params},q=2"
  if [[ -n "$payload" ]]; then
    seq+=";${payload}"
  fi
  seq+="${esc}\\"

  if in_tmux; then
    printf '%s' "${esc}Ptmux;${seq//$esc/$esc$esc}${esc}\\"
  else
    printf '%s' "$seq"
  fi
}

write_kitty() {
  local tty_fd="$1"
  local params="$2"
  local payload="${3:-}"

  format_kitty_escape "$params" "$payload" >&"$tty_fd"
}

# Transmit a png via `t=f` (local file path) or chunked `t=d` (base64 over ssh).
transmit_png() {
  local tty_fd="$1"
  local img_id="$2"
  local png_path="$3"

  if ! is_remote_session; then
    local encoded_path
    encoded_path="$(printf '%s' "$png_path" | base64 -w 0)"
    write_kitty "$tty_fd" "a=t,t=f,f=100,i=${img_id}" "$encoded_path"
    return 0
  fi

  local -a chunks=()
  readarray -t chunks < <(base64 -w "$KITTY_CHUNK_SIZE" -- "$png_path")

  local total="${#chunks[@]}"
  local i is_last more params
  for ((i = 0; i < total; i++)); do
    is_last=$((i == total - 1))
    more=$((is_last ? 0 : 1))

    if ((i == 0)); then
      params="a=t,t=d,f=100,i=${img_id},m=${more}"
    else
      params="m=${more}"
    fi

    write_kitty "$tty_fd" "$params" "${chunks[i]}"
    if ((! is_last)); then
      sleep 0.001
    fi
  done
}

place_image() {
  local tty_fd="$1"
  local img_id="$2"
  local cols="$3"
  local rows="$4"

  write_kitty "$tty_fd" "a=p,U=1,i=${img_id},C=1,c=${cols},r=${rows}"
}

delete_image() {
  local tty_fd="$1"
  local img_id="$2"

  write_kitty "$tty_fd" "a=d,d=I,i=${img_id}"
}

# Print the kitty unicode placeholder grid to stdout for lf's preview pane.
#
# Only column 0 carries explicit (row, col=0) diacritics; subsequent cells use bare
# U+10EEEE so the terminal inherits the row and auto-increments the column per kitty spec.
# Avoiding combining marks on the rightmost terminal column prevents tmux (with decawm off)
# from merging the last cell's diacritics into the penultimate cell and cropping the right edge.
render_placeholder_grid() {
  local sgr_fg="$1"
  local cols="$2"
  local rows="$3"

  local col0="${KITTY_DIACRITICS[0]}"
  local tail=""
  if ((cols > 1)); then
    local spaces
    printf -v spaces '%*s' "$((cols - 1))" ""
    tail="${spaces// /$KITTY_PLACEHOLDER}"
  fi

  local grid=""
  local r
  for ((r = 0; r < rows; r++)); do
    grid+="${sgr_fg}${KITTY_PLACEHOLDER}${KITTY_DIACRITICS[r]}${col0}${tail}${KITTY_SGR_RESET}"$'\n'
  done

  printf '%s' "$grid"
}
