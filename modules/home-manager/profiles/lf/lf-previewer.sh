#!/usr/bin/env bash
set -euo pipefail

readonly VIEWER_EXEC="@nvimHighlight@"
readonly IMAGE_PREVIEW_EXEC="@imagePreview@"
readonly EZA_EXEC="@eza@"

readonly target_file="$1"
readonly width="${2:-80}"
readonly height="${3:-0}"
readonly mode="${6:-preview}"
readonly offset="${lf_user_preview_offset:-0}"

preview_dir() {
  local level=2
  local -a args=(
    --tree
    --color=always
    --icons=always
    --group-directories-first
    --ignore-glob=".git"
    --git-ignore
  )
  if [[ "${lf_hidden:-false}" == "true" ]]; then
    args+=(--all)
  fi
  if (($(find "$target_file/" -maxdepth 1 -mindepth 1 2>/dev/null | head -n 101 | wc -l) > 100)); then
    level=1
  fi
  args+=(--level="$level")
  if [[ "$height" -gt 0 ]]; then
    "$EZA_EXEC" "${args[@]}" -- "$target_file/" | head -n "$height" || true
  else
    "$EZA_EXEC" "${args[@]}" -- "$target_file/" || true
  fi
  exit 1
}

if [[ -d "$target_file" ]]; then
  preview_dir
fi

filename="${target_file##*/}"
file_extension="${filename##*.}"
file_extension_lower="${file_extension,,}"
mimetype="$(file -Lb --mime-type -- "$target_file")"

preview_image() {
  if [[ "${LF_PREVIEW_NO_IMAGE:-0}" == "1" ]]; then
    return 1
  fi
  if [[ "$mode" == "preload" ]]; then
    exit 1
  fi
  if "$IMAGE_PREVIEW_EXEC" render "$target_file" "$width" "$height" "$mimetype"; then
    exit 1
  fi
}

preview_text() {
  "$VIEWER_EXEC" "$target_file" "$height" "$width" "$offset" || return 1
  if [[ "$offset" -gt 0 ]]; then
    exit 1
  fi
  exit 0
}

case "$mimetype" in
image/vnd.djvu)
  djvutxt "$target_file" | fmt -w "$width" && exit 0
  exiftool "$target_file" && exit 0
  ;;

image/* | video/* | audio/*)
  preview_image || true
  mediainfo -- "$target_file" && exit 0
  ;;

application/pdf)
  preview_image || true
  pdftotext -l 10 -nopgbrk -q -- "$target_file" - | fmt -w "$width" && exit 0
  mutool draw -F txt -i -- "$target_file" 1-10 | fmt -w "$width" && exit 0
  exiftool "$target_file" && exit 0
  ;;

application/postscript | application/eps)
  preview_image || true
  exiftool "$target_file" && exit 0
  ;;

text/rtf | *msword)
  catdoc -- "$target_file" && exit 0
  ;;

*wordprocessingml.document | */epub+zip | */x-fictionbook+xml)
  pandoc -s -t markdown -- "$target_file" && exit 0
  ;;

message/rfc822)
  mu view -- "$target_file" && exit 0
  ;;

*ms-excel)
  xls2csv -- "$target_file" && exit 0
  ;;

application/x-executable | application/x-pie-executable | application/x-sharedlib)
  readelf -WCa "$target_file" && exit 0
  ;;

text/*)
  preview_text || true
  ;;
esac

case "$file_extension_lower" in
a | ace | alz | arc | arj | bz | bz2 | cab | cpio | deb | gz | jar | lha | lz | lzh | lzma | lzo | \
  rpm | rz | t7z | tar | tbz | tbz2 | tgz | tlz | txz | tZ | tzo | war | xpi | xz | Z | zip)
  atool --list -- "$target_file" && exit 0
  bsdtar --list --file "$target_file" && exit 0
  ;;

rar)
  unrar lt -p- -- "$target_file" && exit 0
  ;;

7z)
  7zz l -p -- "$target_file" && exit 0
  ;;

torrent)
  transmission-show -- "$target_file" && exit 0
  ;;

odt | sxw)
  odt2txt "$target_file" && exit 0
  pandoc -s -t markdown -- "$target_file" && exit 0
  ;;

ods | odp)
  odt2txt "$target_file" && exit 0
  ;;

xlsx)
  xlsx2csv -- "$target_file" && exit 0
  ;;

htm | html | xhtml)
  w3m -dump "$target_file" && exit 0
  lynx -dump -- "$target_file" && exit 0
  elinks -dump "$target_file" && exit 0
  pandoc -s -t markdown -- "$target_file" && exit 0
  ;;

json)
  jq --color-output . "$target_file" && exit 0
  python3 -m json.tool -- "$target_file" && exit 0
  ;;

ipynb)
  jupyter nbconvert --to markdown "$target_file" --stdout && exit 0
  jq --color-output . "$target_file" && exit 0
  python3 -m json.tool -- "$target_file" && exit 0
  ;;

dff | dsf | wv | wvc)
  mediainfo "$target_file" && exit 0
  exiftool "$target_file" && exit 0
  ;;
esac

if [[ "$(file -Lb --mime-encoding -- "$target_file")" != "binary" ]]; then
  preview_text || true
fi

file -Lb -- "$target_file"
exit 0
