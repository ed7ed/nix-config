#!/usr/bin/env bash
set -euo pipefail

export RCLONE_CONFIG=/dev/null
RCLONE_CONFIG_NEXTCLOUD_PASS="$(rclone obscure - <"$NEXTCLOUD_PASSWORD_FILE")"
export RCLONE_CONFIG_NEXTCLOUD_PASS

# Prints "path2" if remote file exists, "path1" if missing; returns 1 on error.
remote_mode() {
  local dst="$1" file="$2" out rc
  if out="$(rclone lsf "$dst" --files-only --max-depth 1 2>&1)"; then
    if [[ $'\n'"$out"$'\n' == *$'\n'"$file"$'\n'* ]]; then
      echo "path2"
    else
      echo "path1"
    fi
  else
    rc=$?
    [ "$rc" -eq 3 ] && echo "path1" && return 0
    echo "Remote check failed for ${dst}/${file} (exit ${rc}): ${out}" >&2
    return 1
  fi
}

check_local() {
  local path="$1" cmd="$2"
  [ -f "$path" ] || return 1
  [ -z "$cmd" ] || bash -c "$cmd" _ "$path"
}

any_exists() {
  local f
  for f in "$@"; do
    [ -e "$f" ] && return 0
  done
  return 1
}

conflict_entry() {
  stat -c '%i:%y:%s %n' "$1"
}

conflict_snapshot() {
  local path="$1" f
  for f in "${path}".conflict*; do
    [ -e "$f" ] || continue
    conflict_entry "$f"
  done
}

has_new_conflict() {
  local path="$1" before="$2" f entry
  for f in "${path}".conflict*; do
    [ -e "$f" ] || continue
    entry="$(conflict_entry "$f")"
    [[ $'\n'"$before"$'\n' == *$'\n'"$entry"$'\n'* ]] || return 0
  done
  return 1
}

sync_item() {
  local name="$1" src="$2" dst="$3" file="$4" hash="$5" check_cmd="$6"
  local workdir="${BISYNC_WORKDIR}/${name}-${hash}" path="" extra=() mode before_conflicts=""

  mkdir -p "$src" "$workdir" "${BACKUP_LOCAL}/${name}"

  if [ -n "$file" ]; then
    path="${src}/${file}"
    # Single-file syncs always touch 100% of tracked files on any edit, so bisync needs --force.
    extra=(--filter "+ /${file}" --filter "- *" --force)
  fi

  if ! any_exists "${workdir}"/*.path1.lst ||
    ! any_exists "${workdir}"/*.path2.lst ||
    { [ -n "$path" ] && ! check_local "$path" "$check_cmd"; }; then
    if [ -n "$file" ]; then
      if ! mode="$(remote_mode "$dst" "$file")"; then
        notify-send -u critical "Nextcloud sync failed (${name})" "Check: journalctl --user -u nextcloud-sync"
        return 1
      fi
      [ "$mode" = "path1" ] && [ ! -e "$path" ] && return 0
    else
      mode="path2"
    fi
    rclone mkdir "$dst"
    extra+=(--resync --resync-mode "$mode")
  fi

  if [ -n "$path" ]; then
    before_conflicts="$(conflict_snapshot "$path")"
  fi

  if ! rclone bisync "$src" "$dst" \
    --workdir "$workdir" \
    "${extra[@]}" \
    --conflict-resolve newer \
    --conflict-loser pathname \
    --backup-dir1 "${BACKUP_LOCAL}/${name}" \
    --backup-dir2 "${BACKUP_REMOTE}/${name}" \
    --resilient \
    --recover \
    --log-level INFO; then
    notify-send -u critical "Nextcloud sync failed (${name})" "Check: journalctl --user -u nextcloud-sync"
    return 1
  fi

  if [ -n "$path" ] && has_new_conflict "$path" "$before_conflicts"; then
    notify-send -u critical "Nextcloud sync conflict (${name})" "Review ${path}.conflict*"
  fi
}
