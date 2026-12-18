#!/usr/bin/env bash
# usage: niri-screenshot-annotate {region|clipboard}
# Capture a region (or pull a PNG from the clipboard) and open it in Satty.
set -euo pipefail

usage() {
  printf 'usage: %s {region|clipboard}\n' "${0##*/}" >&2
  exit 64
}

[[ $# -eq 1 ]] || usage
mkdir -p "$HOME/Pictures/Screenshots"

case "$1" in
  region)
    geometry=$(
      slurp -d \
        -b "${SLURP_BG:-1d202188}" \
        -c "${SLURP_BORDER:-c9a257ff}" \
        -s "${SLURP_SEL:-c9a25722}" \
        -w 2
    ) || exit 0
    [[ -n "$geometry" ]] || exit 0
    grim -g "$geometry" - | satty --filename -
    ;;
  clipboard)
    wl-paste --type image/png 2>/dev/null | satty --filename -
    ;;
  *)
    usage
    ;;
esac
