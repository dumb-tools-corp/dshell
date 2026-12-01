#!/usr/bin/env bash

# File to track caffeine state
STATE_FILE="/tmp/caffeine_on"

show_osd() {
  local icon="$1"
  local label="$2"
  local body="$3"
  if command -v quickshell >/dev/null 2>&1; then
    quickshell ipc call osd display "$icon" "$label" -1 >/dev/null 2>&1 && return 0
  fi
  notify-send -h string:x-canonical-private-synchronous:caffeine "$label" "$body" -i coffee >/dev/null 2>&1 || true
}

enable_caffeine() {
  if [[ ! -f "$STATE_FILE" ]]; then
    touch "$STATE_FILE"
    # Kill hypridle if it is running
    pkill hypridle >/dev/null 2>&1 || true
    show_osd "󰅶" "Caffeine Enabled" "Idle management suspended"
  fi
}

disable_caffeine() {
  if [[ -f "$STATE_FILE" ]]; then
    rm -f "$STATE_FILE"
    # Restart hypridle if it isn't already running
    pgrep hypridle >/dev/null || hypridle &
    show_osd "󰛊" "Caffeine Disabled" "Idle management resumed"
  fi
}

toggle_caffeine() {
  if [[ -f "$STATE_FILE" ]]; then
    disable_caffeine
  else
    enable_caffeine
  fi
}

case "$1" in
"on")
  enable_caffeine
  ;;
"off")
  disable_caffeine
  ;;
"toggle")
  toggle_caffeine
  ;;
"waybar")
  if [[ -f "$STATE_FILE" ]]; then
    # Nerd Font: nf-md-coffee (󰅶)
    echo '{"text": "󰅶", "class": "active", "tooltip": "Caffeine: ON"}'
  else
    # Nerd Font: nf-md-flask (󰛊) - shows Caffeine is inactive
    echo '{"text": "󰛊", "class": "inactive", "tooltip": "Caffeine: OFF"}'
  fi
  ;;
*)
  echo "Usage: $0 {on|off|toggle|waybar}"
  exit 1
  ;;
esac
