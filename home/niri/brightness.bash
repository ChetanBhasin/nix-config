#!/usr/bin/env bash
# usage: niri-brightness {up|down}
# Adjust laptop backlight via SwayOSD when present; otherwise adjust an external
# monitor's hardware brightness via DDC/CI (ddcutil) and render the SwayOSD HUD.
set -euo pipefail

usage() {
  printf 'usage: %s {up|down}\n' "${0##*/}" >&2
  exit 64
}

[[ $# -eq 1 ]] || usage
step=5
case "$1" in
  up)
    delta="+$step"
    signed=$step
    ;;
  down)
    delta="-$step"
    signed=$(( -step ))
    ;;
  *)
    usage
    ;;
esac

shopt -s nullglob
backlights=(/sys/class/backlight/*)
shopt -u nullglob
if (( ${#backlights[@]} > 0 )); then
  exec swayosd-client --brightness "$delta"
fi

runtime_dir=${XDG_RUNTIME_DIR:-/tmp}
lock_file="$runtime_dir/niri-ddc-brightness.lock"
cache_file="$runtime_dir/niri-ddc-brightness.cache"

exec 9>"$lock_file"
flock -w 2 9 || exit 0

now=$(date +%s)
cur=""
max=""

if [[ -r "$cache_file" ]]; then
  read -r ts cached_cur cached_max < "$cache_file" || true
  if [[ "${ts:-}" =~ ^[0-9]+$ && "${cached_cur:-}" =~ ^[0-9]+$ && "${cached_max:-}" =~ ^[0-9]+$ ]] \
    && (( cached_max > 0 && now - ts <= 5 )); then
    cur=$cached_cur
    max=$cached_max
  fi
fi

if [[ -z "$cur" ]]; then
  line=$(ddcutil --terse getvcp 10 2>/dev/null | awk '$1 == "VCP" && $2 == "10" { print $4, $5; exit }') || true
  read -r cur max <<< "$line"
  if [[ ! "${cur:-}" =~ ^[0-9]+$ || ! "${max:-}" =~ ^[0-9]+$ ]] || (( max <= 0 )); then
    exit 0
  fi
fi

next=$(( cur + signed ))
(( next < 0 )) && next=0
(( next > max )) && next=$max

if ddcutil --noverify setvcp 10 "$next" >/dev/null 2>&1; then
  printf '%s %s %s\n' "$now" "$next" "$max" > "$cache_file"
  pct=$(( (next * 100 + max / 2) / max ))
  frac=$(awk -v c="$next" -v m="$max" 'BEGIN { printf "%.2f", c / m }')
  swayosd-client \
    --custom-progress "$frac" \
    --custom-progress-text "${pct}%" \
    --custom-icon "display-brightness-symbolic" >/dev/null 2>&1 || true
fi
