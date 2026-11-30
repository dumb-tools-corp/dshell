#!/usr/bin/env bash

# Thresholds
LOW_THRESHOLD=60
CRITICAL_THRESHOLD=30

STATE_FILE="/tmp/power_mode_state"
OVERRIDE_FILE="/tmp/power_mode_override"

get_battery() { cat /sys/class/power_supply/BAT0/capacity; }
get_status() { cat /sys/class/power_supply/BAT0/status; }

apply_profile() {
  local profile=$1
  local mode_name=$2
  local scheduler=$3
  local prev_mode=$(cat "$STATE_FILE" 2>/dev/null)

  if [[ "$mode_name" != "$prev_mode" ]]; then
    # 1. Apply Power Profile via power-profiles-daemon
    powerprofilesctl set "$profile" >/dev/null 2>&1

    # 2. Apply SCX Scheduler
    scx_loader -s "$scheduler" >/dev/null 2>&1

    # 3. Update State & Notify
    echo "$mode_name" >"$STATE_FILE"
    notify-send -u normal -i "speedometer" "Power Management" "Mode: ${mode_name}\nProfile: ${profile}\nScheduler: scx_${scheduler}"
  fi
}

check_battery() {
  local status=$(get_status)
  local capacity=$(get_battery)

  if [[ "$status" == "Charging" || "$status" == "Full" ]]; then
    rm -f "$OVERRIDE_FILE"
    apply_profile "balanced" "PERFORMANCE (AC)" "lavd"
    return
  fi

  if [[ -f "$OVERRIDE_FILE" ]]; then
    return
  fi

  if [[ "$capacity" -le $CRITICAL_THRESHOLD ]]; then
    apply_profile "power-saver" "EXTREME POWERSAVE (Critical)" "tickless"
  elif [[ "$capacity" -le $LOW_THRESHOLD ]]; then
    apply_profile "power-saver" "POWERSAVE (Low)" "lavd"
  else
    apply_profile "balanced" "PERFORMANCE (High)" "lavd"
  fi
}

toggle_mode() {
  local current=$(cat "$STATE_FILE" 2>/dev/null)

  if [[ "$current" == "PERFORMANCE (High)" || "$current" == "MANUAL PERFORMANCE" || "$current" == "PERFORMANCE (AC)" ]]; then
    touch "$OVERRIDE_FILE"
    apply_profile "power-saver" "MANUAL POWERSAVE" "tickless"
  else
    touch "$OVERRIDE_FILE"
    apply_profile "balanced" "MANUAL PERFORMANCE" "lavd"
  fi
}

case "$1" in
"check") check_battery ;;
"toggle") toggle_mode ;;
esac
