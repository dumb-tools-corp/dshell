#!/usr/bin/env bash
# System toggle & status helper referenced by Hyprland keymaps:
#   sysnotifier.sh display-toggle | airplane-toggle | touchpad-toggle | reload
# Routes feedback directly to Quickshell's native OSD (with notify-send fallback).

set -uo pipefail

show_osd() {
    local icon="$1"
    local title="$2"
    local body="${3:-}"
    local sync_key="${4:-sys}"
    local label="${title}${body:+ · ${body}}"
    if command -v quickshell >/dev/null 2>&1; then
        quickshell ipc call osd display "$icon" "$label" -1 >/dev/null 2>&1 && return 0
    fi
    notify-send -h "string:x-canonical-private-synchronous:${sync_key}" "$title" "$body" >/dev/null 2>&1 || true
}

cmd="${1:-}"

case "$cmd" in
    airplane-toggle)
        wifi_state=$(nmcli radio wifi 2>/dev/null || echo "enabled")
        if [[ "$wifi_state" == "enabled" ]]; then
            nmcli radio all off >/dev/null 2>&1 || true
            show_osd "󰀝" "Airplane mode" "Enabled" "airplane"
        else
            nmcli radio all on >/dev/null 2>&1 || true
            show_osd "󰀞" "Airplane mode" "Disabled" "airplane"
        fi
        ;;

    touchpad-toggle)
        state_file="/tmp/hypr_touchpad_disabled"
        tp_name=$(hyprctl devices -j 2>/dev/null | jq -r '.mice[] | select(.name | test("touchpad|synaptics|elan|trackpad"; "i")) | .name' | head -n1 || true)
        if [[ -z "$tp_name" ]]; then
            show_osd "󰤳" "Touchpad" "No touchpad detected" "touchpad"
            exit 0
        fi
        if [[ -f "$state_file" ]]; then
            rm -f "$state_file"
            hyprctl eval "hl.device({ name = '${tp_name}', enabled = true })" >/dev/null 2>&1 || true
            show_osd "󰟸" "Touchpad" "Enabled" "touchpad"
        else
            touch "$state_file"
            hyprctl eval "hl.device({ name = '${tp_name}', enabled = false })" >/dev/null 2>&1 || true
            show_osd "󰤳" "Touchpad" "Disabled" "touchpad"
        fi
        ;;

    display-toggle)
        mapfile -t mons < <(hyprctl monitors all -j 2>/dev/null | jq -r '.[].name' || true)
        if [[ "${#mons[@]}" -lt 2 ]]; then
            show_osd "󰍹" "Display" "Single display (${mons[0]:-eDP-1})" "display"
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
                show_osd "󰍺" "Display" "Mirroring ${int} → ${ext}" "display"
                ;;
            mirror)
                echo "external" >"$mode_file"
                hyprctl eval "hl.monitor({ output = '${ext}', mode = 'preferred', position = 'auto', scale = 1 })" >/dev/null 2>&1 || true
                hyprctl eval "hl.monitor({ output = '${int}', disabled = true })" >/dev/null 2>&1 || true
                show_osd "󰍹" "Display" "External only (${ext})" "display"
                ;;
            *)
                echo "extend" >"$mode_file"
                hyprctl eval "hl.monitor({ output = '${int}', mode = 'preferred', position = 'auto', scale = 1.2 })" >/dev/null 2>&1 || true
                hyprctl eval "hl.monitor({ output = '${ext}', mode = 'preferred', position = 'auto', scale = 1 })" >/dev/null 2>&1 || true
                show_osd "󰍺" "Display" "Extended (${int} + ${ext})" "display"
                ;;
        esac
        ;;

    reload)
        hyprctl reload >/dev/null 2>&1 || true
        quickshell ipc call theme reload >/dev/null 2>&1 || true
        show_osd "󰑐" "Desktop Reloaded" "Hyprland & Quickshell synced" "reload"
        ;;

    *)
        echo "Usage: $0 {display-toggle|airplane-toggle|touchpad-toggle|reload}"
        exit 1
        ;;
esac
