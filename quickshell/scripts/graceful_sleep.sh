#!/usr/bin/env bash
# Flush disk buffers and suspend on critical battery without closing open apps.
# Intended to be invoked by Quickshell's BatteryMonitor after the critical-battery countdown.

set -uo pipefail

DRY_RUN=0
FORCE=0

for arg in "$@"; do
    case "$arg" in
        --dry-run) DRY_RUN=1 ;;
        --force)   FORCE=1 ;;
    esac
done

LOCK_FILE="${XDG_RUNTIME_DIR:-/tmp}/quickshell-battery-sleep.lock"
exec 9>"$LOCK_FILE"
if ! flock -n 9; then
    exit 0
fi

is_discharging() {
    local saw_battery=0
    local ps type status online

    for ps in /sys/class/power_supply/*; do
        [[ -d "$ps" ]] || continue
        type=$(cat "$ps/type" 2>/dev/null || true)
        if [[ "$type" == "Battery" ]]; then
            saw_battery=1
            status=$(cat "$ps/status" 2>/dev/null || true)
            case "$status" in
                Discharging) return 0 ;;
                Charging|Full) return 1 ;;
            esac
        fi
    done

    if [[ "$saw_battery" -eq 0 ]]; then
        return 1
    fi

    for ps in /sys/class/power_supply/*; do
        [[ -d "$ps" ]] || continue
        type=$(cat "$ps/type" 2>/dev/null || true)
        if [[ "$type" == "Mains" ]]; then
            online=$(cat "$ps/online" 2>/dev/null || echo 0)
            [[ "$online" == "1" ]] && return 1
        fi
    done

    return 0
}

if [[ "$FORCE" -eq 0 ]] && ! is_discharging; then
    exit 0
fi

if [[ "$DRY_RUN" -eq 1 ]]; then
    echo "Dry run: would sync disk buffers and run systemctl suspend (keeping all apps open)."
    exit 0
fi

# Flush disk buffers cleanly, keep all open apps intact, and suspend.
sync

if [[ "$FORCE" -eq 0 ]] && ! is_discharging; then
    exit 0
fi

systemctl suspend
