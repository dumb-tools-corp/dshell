# Notifications & Native OSD

Quickshell owns the session's `org.freedesktop.Notifications` service through
`services/NotificationDaemon.qml` and provides a dedicated native click-through
OSD pill through `overlays/OsdOverlay.qml`.

## Separation of Real Notifications vs. Transient OSD

- **Native OSD Pill (`overlays/OsdOverlay.qml`)**:
  Handles transient hardware & system state feedback (Volume, Mic Mute,
  Brightness, Power Profile, Night Light, Caffeine, Airplane Mode, Touchpad,
  Display Projection, Caps Lock, Num Lock, and `Notify.status(...)` confirmations).
  - Non-interactive (`WlrKeyboardFocus.None`, empty input `mask`) and centered near the bottom edge.
  - Exposes `ShellState.osdVisible` so `NotificationDaemon` automatically shifts real app
    notification cards upward while the OSD pill is visible (zero overlap).
  - Can be toggled in **Settings Center → General → Native OSD Pill** (`Config.nativeOsdEnabled`).
- **Desktop Notifications (`services/NotificationDaemon.qml` + `popups/NotificationCard.qml`)**:
  Handles real application notifications with per-app collapsible grouping,
  persistent history, and Do Not Disturb.
  - Normal notifications stay for 5 seconds; low-urgency for 3 seconds; critical remain until dismissed.
  - Legacy `x-canonical-private-synchronous` / OSD-hinted notifications sent by external tools are
    automatically intercepted and routed into `OsdOverlay` when `Config.nativeOsdEnabled` is true.
  - Do Not Disturb hides ordinary app notifications while allowing critical alerts and OSD feedback.

## Hardware & Keybind Integrations

- **Volume / Mic / Brightness**: Bound in `~/.config/hypr/conf/keymaps.lua` directly to
  `quickshell ipc call osd volumeUp|volumeDown|volumeToggle|micToggle|brightnessUp|brightnessDown`
  (with `wpctl` / `brightnessctl` fallbacks if Quickshell isn't running).
- **Caps Lock & Num Lock**: Zero-polling via Hyprland non-consuming release binds
  (`{ release = true, non_consuming = true, locked = true, ignore_mods = true }`) invoking
  `quickshell ipc call osd checkCaps` and `checkNum`, which also keep `ShellState.capsLockOn`
  synced live on `LockScreen.qml`.
- **Caffeine & System Toggles**: `~/.config/hypr/scripts/caffeine.sh` and
  `~/.config/hypr/scripts/sysnotifier.sh` call `quickshell ipc call osd display <icon> <label> -1`
  directly (falling back to `notify-send` only if Quickshell is stopped).
- **Volume Bar Module**: Scroll adjusts volume, right-click mutes via `Audio.toggleNodeMute`,
  and middle-click cycles output sinks — all surfaced automatically through `OsdOverlay`.

## Testing

```sh
# Test Native OSD directly
quickshell ipc call osd display "󰓅" "Power: Performance" -1
quickshell ipc call osd checkCaps

# Test real desktop notifications
notify-send "Build Complete" "All checks passed"
```

The daemon is started by `shell.qml`. Do not start SwayNC, mako, dunst, or
another notification server alongside it: D-Bus notification ownership is
exclusive.
