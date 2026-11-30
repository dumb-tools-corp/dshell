#!/usr/bin/env bash
# Gracefully close all open Hyprland application windows, flush buffers, and suspend.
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

LOCK_FILE="/tmp/quickshell-battery-sleep.lock"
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

is_protected_pid() {
    local pid=$1
    [[ -z "$pid" || "$pid" -le 1 ]] && return 0
    [[ "$pid" -eq "$$" || "$pid" -eq "$PPID" ]] && return 0

    local comm
    comm=$(cat "/proc/$pid/comm" 2>/dev/null || true)
    case "$comm" in
        ""|Hyprland|start-hyprland|quickshell|systemd|dbus-daemon|dbus-broker|pipewire|pipewire-pulse|wireplumber|xdg-desktop-por*|polkit-gnome-au*|hyprpolkitagent|awww-daemon)
            return 0
            ;;
    esac
    return 1
}

get_client_count() {
    hyprctl clients -j 2>/dev/null | jq 'length' 2>/dev/null || echo 0
}

if [[ "$FORCE" -eq 0 ]] && ! is_discharging; then
    exit 0
fi

if [[ "$DRY_RUN" -eq 1 ]]; then
    echo "Dry run: would gracefully close the following Hyprland windows and run systemctl suspend:"
    hyprctl clients -j 2>/dev/null | jq -r '.[] | "  \(.address) pid=\(.pid) class=\(.class) title=\(.title)"' || true
    exit 0
fi

# 1. Ask every Hyprland window to close gracefully (xdg_toplevel.close / WM_DELETE_WINDOW).
if command -v hyprctl >/dev/null 2>&1 && command -v jq >/dev/null 2>&1; then
    mapfile -t addrs < <(hyprctl clients -j 2>/dev/null | jq -r '.[].address // empty' 2>/dev/null || true)
    if [[ "${#addrs[@]}" -gt 0 ]]; then
        batch=""
        for addr in "${addrs[@]}"; do
            [[ -n "$addr" ]] || continue
            if [[ -n "$batch" ]]; then
                batch+=" ; "
            fi
            batch+="dispatch closewindow address:${addr}"
        done
        if [[ -n "$batch" ]]; then
            hyprctl --batch "$batch" >/dev/null 2>&1 || true
        fi

        # Wait up to 6s for apps to save state and exit cleanly.
        for _ in $(seq 1 24); do
            count=$(get_client_count)
            [[ "$count" -eq 0 ]] && break
            sleep 0.25
        done
    fi

    # 2. Send graceful SIGTERM (never SIGKILL) to any remaining open window PIDs.
    mapfile -t rem_pids < <(hyprctl clients -j 2>/dev/null | jq -r '.[].pid // empty' 2>/dev/null | sort -u || true)
    if [[ "${#rem_pids[@]}" -gt 0 ]]; then
        sent_term=0
        for pid in "${rem_pids[@]}"; do
            if ! is_protected_pid "$pid"; then
                kill -TERM "$pid" 2>/dev/null || true
                sent_term=1
            fi
        done
        if [[ "$sent_term" -eq 1 ]]; then
            for _ in $(seq 1 12); do
                count=$(get_client_count)
                [[ "$count" -eq 0 ]] && break
                sleep 0.25
            done
        fi
    fi
fi

# 3. Flush disk buffers so saved app state is safely persisted.
sync

# 4. Final check: if charger was connected while closing apps, skip suspending.
if [[ "$FORCE" -eq 0 ]] && ! is_discharging; then
    exit 0
fi

# 5. Suspend the laptop.
systemctl suspend
