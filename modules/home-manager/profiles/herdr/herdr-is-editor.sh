#!/usr/bin/env bash

# Return 0 when the given herdr pane has a terminal editor in the foreground.

set -euo pipefail

main() {
  local -r pane_id="${1:?Missing pane_id}"
  local proc_json

  proc_json="$(herdr pane process-info --pane "$pane_id" 2>/dev/null || true)"
  jq -e '
    (.result.process_info.foreground_processes // [])
    | any(
        [(.name // ""), ((.argv[0] // "") | split("/") | last)]
        | any(test("^(g?(view|n?vim)(diff)?|.*emacs.*)$"; "i"))
      )
  ' <<<"$proc_json" >/dev/null 2>&1
}

main "$@"
