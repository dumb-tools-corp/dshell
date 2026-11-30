#!/usr/bin/env bash
# Quick Android/ADB device connection status & notification helper (bound to Super+\)
set -uo pipefail

if ! command -v adb >/dev/null 2>&1; then
    notify-send "Phone Connect" "adb is not installed"
    exit 0
fi

devs=$(adb devices 2>/dev/null | awk 'NR>1 && $2=="device" {print $1}')
if [[ -n "$devs" ]]; then
    first=$(echo "$devs" | head -n1)
    model=$(adb -s "$first" shell getprop ro.product.model 2>/dev/null | tr -d '\r' || echo "$first")
    notify-send "Phone Connected" "${model} (${first}) ready via ADB"
else
    notify-send "Phone Connect" "No ADB device detected — connect USB & enable USB debugging"
fi
