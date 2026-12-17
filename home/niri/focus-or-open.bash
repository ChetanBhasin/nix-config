#!/usr/bin/env bash
# usage: niri-focus-or-open <app-id-regex> <command...>
# Focus a matching window (cycling to another instance if the current window
# already matches), or launch <command...> when none is running.
set -euo pipefail

pattern=$1
shift

window_id=$(
  niri msg --json windows | jq -r --arg p "$pattern" '
    [ .[] | select((.app_id // "") | test("(?i)" + $p)) ] as $matches
    | (
        [ $matches[] | select(.is_focused | not) ][0]
        // $matches[0]
      ).id // empty
  '
)

if [[ -n "$window_id" ]]; then
  exec niri msg action focus-window --id "$window_id" >/dev/null
else
  exec "$@"
fi
