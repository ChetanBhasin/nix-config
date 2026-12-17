#!/usr/bin/env bash
# usage: niri-arrange-window {left|right|up|down}
# Mirror the macOS Ctrl+Option window placement layer inside niri's scrollable
# tiling layout: half-width columns for left/right, stacked half-height windows
# for up/down.
set -euo pipefail

usage() {
  printf 'usage: %s {left|right|up|down}\n' "${0##*/}" >&2
  exit 64
}

[[ $# -eq 1 ]] || usage
action=$1

case "$action" in
  left)
    niri msg action move-window-to-tiling >/dev/null
    niri msg action set-column-width "50%" >/dev/null
    niri msg action move-column-left >/dev/null
    ;;
  right)
    niri msg action move-window-to-tiling >/dev/null
    niri msg action set-column-width "50%" >/dev/null
    niri msg action move-column-right >/dev/null
    ;;
  up)
    niri msg action move-window-to-tiling >/dev/null
    niri msg action move-window-up >/dev/null
    niri msg action set-window-height "50%" >/dev/null
    ;;
  down)
    niri msg action move-window-to-tiling >/dev/null
    niri msg action move-window-down >/dev/null
    niri msg action set-window-height "50%" >/dev/null
    ;;
  *)
    usage
    ;;
esac
