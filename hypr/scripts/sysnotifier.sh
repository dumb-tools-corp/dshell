#!/usr/bin/env bash
# System toggle & status helper referenced by Hyprland keymaps:
#   sysnotifier.sh display-toggle | airplane-toggle | touchpad-toggle | reload

set -uo pipefail

cmd="${1:-}"

case "$cmd" in
    airplane-toggle)
        wifi_state=$(nmcli radio wifi 2>/dev/null || echo "enabled")
        if [[ "$wifi_state" == "enabled" ]]; then
            nmcli radio all off >/dev/null 2>&1 || true
            notify-send -h string:x-canonical-private-synchronous:airplane "Airplane mode" "Enabled"
        else
            nmcli radio all on >/dev/null 2>&1 || true
            notify-send -h string:x-canonical-private-synchronous:airplane "Airplane mode" "Disabled"
        fi
        ;;

    touchpad-toggle)
        state_file="/tmp/hypr_touchpad_disabled"
        tp_name=$(hyprctl devices -j 2>/dev/null | jq -r '.mice[] | select(.name | test("touchpad|synaptics|elan|trackpad"; "i")) | .name' | head -n1 || true)
        if [[ -z "$tp_name" ]]; then
            notify-send -h string:x-canonical-private-synchronous:touchpad "Touchpad" "No touchpad device detected"
            exit 0
        fi
        if [[ -f "$state_file" ]]; then
            rm -f "$state_file"
            hyprctl eval "hl.device({ name = '${tp_name}', enabled = true })" >/dev/null 2>&1 || true
            notify-send -h string:x-canonical-private-synchronous:touchpad "Touchpad" "Enabled"
        else
            touch "$state_file"
            hyprctl eval "hl.device({ name = '${tp_name}', enabled = false })" >/dev/null 2>&1 || true
            notify-send -h string:x-canonical-private-synchronous:touchpad "Touchpad" "Disabled"
        fi
        ;;

    display-toggle)
        mapfile -t mons < <(hyprctl monitors all -j 2>/dev/null | jq -r '.[].name' || true)
        if [[ "${#mons[@]}" -lt 2 ]]; then
            notify-send -h string:x-canonical-private-synchronous:display "Display" "Single display active (${mons[0]:-eDP-1})"
            exit 0
        fi
        int="${mons[0]}"
        ext="${mons[1]}"
        mode_file="/tmp/hypr_display_mode"
        cur=$(cat "$mode_file" 2>/dev/null || echo "extend")
        case "$cur" in
            extend)
                echo "mirror" >"$mode_file"
                hyprctl eval "hl.monitor({ output = '${ext}', mode = 'preferred', position = 'auto', scale = 1, mirror = '${int}' })" >/dev/null 2>&1 || true
                notify-send -h string:x-canonical-private-synchronous:display "Display" "Mirroring ${int} → ${ext}"
                ;;
            mirror)
                echo "external" >"$mode_file"
                hyprctl eval "hl.monitor({ output = '${ext}', mode = 'preferred', position = 'auto', scale = 1 })" >/dev/null 2>&1 || true
                hyprctl eval "hl.monitor({ output = '${int}', disabled = true })" >/dev/null 2>&1 || true
                notify-send -h string:x-canonical-private-synchronous:display "Display" "External only (${ext})"
                ;;
            *)
                echo "extend" >"$mode_file"
                hyprctl eval "hl.monitor({ output = '${int}', mode = 'preferred', position = 'auto', scale = 1.2 })" >/dev/null 2>&1 || true
                hyprctl eval "hl.monitor({ output = '${ext}', mode = 'preferred', position = 'auto', scale = 1 })" >/dev/null 2>&1 || true
                notify-send -h string:x-canonical-private-synchronous:display "Display" "Extended (${int} + ${ext})"
                ;;
        esac
        ;;

    reload)
        hyprctl reload >/dev/null 2>&1 || true
        quickshell ipc call theme reload >/dev/null 2>&1 || true
        notify-send -h string:x-canonical-private-synchronous:reload "Desktop Reloaded" "Hyprland & Quickshell synced"
        ;;

    *)
        echo "Usage: $0 {display-toggle|airplane-toggle|touchpad-toggle|reload}"
        exit 1
        ;;
esac
