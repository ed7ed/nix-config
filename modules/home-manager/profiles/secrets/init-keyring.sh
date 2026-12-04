#!/usr/bin/env bash
set -euo pipefail

ensure_keyring() {
  local -r path="$1"
  local -r display_name="$2"
  local header

  if [[ -f "$path" ]] && IFS= read -r header <"$path" && [[ "$header" == "[keyring]" ]]; then
    return 0
  fi

  install -m 600 /dev/stdin "$path" <<EOF
[keyring]
display-name=$display_name
ctime=$(date +%s)
mtime=0
lock-on-idle=false
lock-after=false
EOF
}

main() {
  local -r keyring_dir="$1"

  mkdir -p "$keyring_dir"
  # Ensure both default and login keyrings are unencrypted (go-keyring checks login first).
  ensure_keyring "$keyring_dir/Default_keyring.keyring" "Default keyring"
  ensure_keyring "$keyring_dir/login.keyring" "Login"

  if [[ ! -s "$keyring_dir/default" ]]; then
    printf 'Default_keyring\n' >"$keyring_dir/default"
  fi
}

main "$@"
