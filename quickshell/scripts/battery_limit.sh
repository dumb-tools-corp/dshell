#!/usr/bin/env bash
# Toggle hardware battery charge limit (80% saver mode).
# Uses Acer WMI health_mode when present, falling back to generic charge_control_end_threshold.
set -euo pipefail

ACTION="${1:-get}"
ACER_PATH="/sys/bus/wmi/drivers/acer-wmi-battery/health_mode"

write_val() {
    local path="$1"
    local val="$2"
    if [[ -w "$path" ]]; then
        printf '%s\n' "$val" > "$path"
    else
        pkexec /bin/sh -c 'printf "%s\n" "$1" > "$2"' _ "$val" "$path"
    fi
}

if [[ -e "$ACER_PATH" ]]; then
    case "$ACTION" in
        get)
            cat "$ACER_PATH"
            ;;
        on|1|true)
            write_val "$ACER_PATH" "1"
            cat "$ACER_PATH"
            ;;
        off|0|false)
            write_val "$ACER_PATH" "0"
            cat "$ACER_PATH"
            ;;
        *)
            echo "Usage: $0 {get|on|off}" >&2
            exit 2
            ;;
    esac
    exit 0
fi

BAT_DIR="$(ls -d /sys/class/power_supply/BAT* 2>/dev/null | head -n1 || true)"
THRESH_PATH="${BAT_DIR:+$BAT_DIR/charge_control_end_threshold}"

if [[ -n "$THRESH_PATH" && -e "$THRESH_PATH" ]]; then
    case "$ACTION" in
        get)
            v="$(cat "$THRESH_PATH")"
            [[ "$v" -le 85 ]] && echo 1 || echo 0
            ;;
        on|1|true)
            write_val "$THRESH_PATH" "80"
            echo 1
            ;;
        off|0|false)
            write_val "$THRESH_PATH" "100"
            echo 0
            ;;
        *)
            echo "Usage: $0 {get|on|off}" >&2
            exit 2
            ;;
    esac
    exit 0
fi

echo "unsupported" >&2
exit 1
