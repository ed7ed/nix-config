#!/usr/bin/env bash
# Resolve keyboard layouts for the login screen from vconsole.conf ($1):
# ensures a latin/us layout is available and starts in us when the primary
# layout types no latin letters, stripping grp:/grp_led: options so shift+tab
# and the on-screen keyboard button control switching.

set -euo pipefail

unset KEYMAP XKBLAYOUT XKBMODEL XKBVARIANT XKBOPTIONS
# shellcheck disable=SC1090
[[ ! -f $1 ]] || . "$1"

if [[ -z ${XKBLAYOUT:-} ]]; then
  [[ -z ${KEYMAP:-} ]] || echo "KEYMAP=$KEYMAP"
  exit 0
fi

IFS=, read -ra layouts <<<"$XKBLAYOUT"
IFS=, read -ra variants <<<"${XKBVARIANT:-}"
entries=()
for i in "${!layouts[@]}"; do
  entries+=("${layouts[i]}:${variants[i]:-}")
done

if [[ ${layouts[0]} == "rs" && ${variants[0]:-} == latin* && ${variants[0]:-} != latinunicode* ]]; then
  [[ " ${entries[*]} " == *" us: "* ]] || entries+=(us:)
else
  case ${layouts[0]} in
  af | am | ara | bd | bg | by | et | ge | gr | il | in | iq | ir | kg | kh | kz | la | lk | mk | mm | mn | mv | np | rs | ru | sy | th | tj | ua)
    front=us:
    for i in "${!entries[@]}"; do
      if [[ ${entries[i]} == us:* && ${entries[i]} != us:chr && ${entries[i]} != us:rus ]]; then
        front=${entries[i]}
        unset 'entries[i]'
        break
      fi
    done
    entries=("$front" "${entries[@]}")
    ;;
  *)
    [[ " ${entries[*]} " == *" us: "* ]] || entries+=(us:)
    ;;
  esac
fi

layout="" variant="" options=""
for entry in "${entries[@]}"; do
  layout+=,${entry%%:*} variant+=,${entry#*:}
done
IFS=, read -ra list <<<"${XKBOPTIONS:-}"
for option in "${list[@]}"; do
  case $option in
  "" | grp:* | grp_led:*) ;;
  *) options+=,$option ;;
  esac
done

echo "XKBLAYOUT=${layout#,}"
[[ -z ${XKBMODEL:-} ]] || echo "XKBMODEL=$XKBMODEL"
[[ $variant != *[!,]* ]] || echo "XKBVARIANT=${variant#,}"
[[ -z $options ]] || echo "XKBOPTIONS=${options#,}"
