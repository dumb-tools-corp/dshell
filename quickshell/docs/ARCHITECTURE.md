# Quickshell Architecture & Developer Guide

This document explains how `~/.config/quickshell` is structured, how state flows from system services into the UI, how shared panels eliminate duplication between the top bar and Control Center, and how to extend the shell cleanly.

---

## 1. High-Level Architecture

The shell follows a **unidirectional, component-composed architecture** familiar from modern web apps:

```text
System Services (UPower, PipeWire, NetworkManager, BlueZ, Hyprland, awww, dsearch)
                                   │
                                   ▼
                 Domain Singletons (qmldir, root/*.qml)
  Config · Theme · Battery · Audio · WifiState · BluetoothPower · Caffeine · Brightness · NightLight
                                   │
          ┌────────────────────────┼────────────────────────┐
          ▼                        ▼                        ▼
   Bar Modules              Shared Domain Panels       Overlays & Surfaces
  (modules/*.qml)          (popups/panels/*.qml)     LockScreen · Launcher
  BarIconModule base        BatteryPanel · WifiPanel  NotificationDaemon
  Battery/Network/BT/       BluetoothPanel · AudioPanel  Desktop · CaptureStudio
  Volume/Caffeine/Clock     GeneralSettingsPanel      WindowSwitcher · PolkitDialog
                                   │
                        ┌──────────┴──────────┐
                        ▼                     ▼
                Direct Bar Popups       Control Center
             (popups/*Popup.qml)     (popups/SettingsPopup.qml)
```

### Core Design Rules

1. **Single source of truth for hardware & system state**: No UI component spawns its own `powerprofilesctl`, `nmcli`, `PwObjectTracker`, or `/tmp/caffeine_on` watcher. All state lives in root singletons registered in `qmldir`.
2. **One Panel, Two Hosts**: Every system submenu (`Battery`, `Wi-Fi`, `Bluetooth`, `Audio`) is authored **once** in `popups/panels/`. Direct bar popups (`BatteryPopup`, `WifiPopup`, `BluetoothPopup`, `VolumePopup`) are thin ~25-line window wrappers (`PopupBase` + `PopupSurface`), and `SettingsPopup` embeds the exact same panel components inline with `showBack: true`.
3. **Shared UI primitives**: Popups and panels compose `PopupSurface`, `PanelHeader`, `SectionLabel`, `EmptyState`, `Divider`, `ToggleSwitch`, `IconButton`, `QuickTile`, `QsSlider`, and `FooterButton` instead of repeating layout/animation styles.
4. **Theme-token only**: Components bind exclusively to `Theme.*` and `Config.cornerRadius` — never hardcode palette hex colors.

---

## 2. Directory Map

```text
~/.config/quickshell/
├── shell.qml                   # ShellRoot: spawns per-screen Bars & Desktops, global daemons, IPC
├── qmldir                      # Registers all singletons and components across subdirectories
├── Config.qml                  # Core persisted settings (~/.config/quickshell/settings.json)
├── Theme.qml                   # Core live theme palette (palette.json + ~/.config/theme/state/mode)
├── Makefile                    # Delegates dtheme build/install to ~/Projects/dtheme
├── settings.json               # Persisted user preferences (git-ignored)
├── palette.json                # Generated live theme palette (written by dtheme)
│
├── services/                   # Domain state singletons & background daemons
│   ├── Battery.qml             # UPower battery, 24h history, 80% Acer charge limit, powerprofilesctl
│   ├── BatteryMonitor.qml      # Low/critical battery alerts, auto-sleep, 100% top-up auto-restore
│   ├── Audio.qml               # PipeWire default sink/source, devices, per-app streams, PwObjectTracker
│   ├── WifiState.qml           # NetworkManager Wi-Fi device, sorted networks, scan/toggle helpers
│   ├── BluetoothPower.qml      # BlueZ adapter, sorted devices, rfkill-safe power toggle, discovery
│   ├── Caffeine.qml            # /tmp/caffeine_on FileView watcher + caffeine.sh toggle
│   ├── Brightness.qml          # Backlight brightnessctl state
│   ├── NightLight.qml          # hyprsunset colour temperature control
│   ├── Display.qml             # Hyprland monitor topology, layout presets, scale/mode/DDC brightness
│   ├── HyprSettings.qml        # Live Hyprland config engine, safe overrides & session undo stack
│   ├── Keybinds.qml            # Categorized Hyprland-Lua keymap parser, conflict detection & custom binds
│   ├── CalendarService.qml     # Proactive upcoming event reminders & Clock tooltip preview
│   ├── RuntimeState.qml        # Persisted runtime state (timers, FocusModes, notifications, SWR widget caches)
│   ├── FocusModes.qml          # Focus mode orchestration, optional Focus widget preset & day/night scheduler
│   ├── NotificationDaemon.qml  # org.freedesktop.Notifications server, per-app collapsible grouping & history
│   ├── Notify.qml              # Thin status helper (routes to native OsdOverlay when enabled, else NotificationDaemon)
│   └── ShellState.qml          # Shared reactive bus (OSD visibility, Caps/Num Lock, screenLocked, active mode, mic privacy)
│
├── bar/                        # Top panel shell
│   └── Bar.qml                 # Top Wayland panel, auto-hide, per-monitor wallpaper contrast, popup host
│
├── modules/                    # Top bar modules
│   ├── BarIconModule.qml       # Shared pill base for right-side status icons
│   ├── BatteryModule.qml       # Thin Battery icon pill -> BatteryPopup
│   ├── NetworkModule.qml       # Thin Wi-Fi icon pill -> WifiPopup
│   ├── BluetoothModule.qml     # Thin Bluetooth icon pill -> BluetoothPopup (right-click toggles)
│   ├── VolumeModule.qml        # Thin Volume icon pill -> VolumePopup (scroll, right-click mute, middle-click sink cycle)
│   ├── CaffeineModule.qml      # Thin Caffeine icon pill (click toggles)
│   ├── Workspaces.qml          # Hyprland workspace strip, live previews & scratchpad badge
│   ├── LayoutModule.qml        # Standalone Hyprland 4-layout switcher pill & picker popover (Config.showLayout)
│   ├── MprisModule.qml         # Media playback bar module
│   ├── ActivityPillModule.qml  # Active capture/focus/background activity indicator
│   ├── ClockModule.qml         # Clock pill -> CalendarPopup / ClockFormatPopup
│   ├── NotificationBellModule.qml
│   ├── SystemTrayModule.qml    # Collapsible StatusNotifier tray with per-app hiding
│   └── DsearchModule.qml       # Launcher / search trigger
│
├── popups/                     # Bar popups, Control Center, and shared UI primitives
│   ├── PopupBase.qml           # Layer-shell popup window, positioning, animations, Escape & focus grab
│   ├── PopupSurface.qml        # Animated outer surface card (slide/scale/opacity)
│   ├── PanelHeader.qml         # Back button + icon + title/subtitle + trailing slot
│   ├── SectionLabel.qml        # Uppercase tracked section heading + right metadata
│   ├── EmptyState.qml          # Centered icon + title + subtitle for disabled/empty states
│   ├── Divider.qml             # 1px horizontal rule (Theme.outline_variant)
│   ├── ToggleSwitch.qml        # Animated toggle control
│   ├── IconButton.qml          # Square bordered glyph button
│   ├── FooterButton.qml        # Full-width action button
│   ├── QuickTile.qml           # 2-column Control Center quick-setting tile
│   ├── QsSlider.qml            # Slider with clickable mute/toggle glyph
│   ├── SettingsPopup.qml       # Unified Control Center composing popups/panels/*
│   ├── BatteryPopup.qml        # Thin wrapper around panels/BatteryPanel
│   ├── WifiPopup.qml           # Thin wrapper around panels/WifiPanel
│   ├── BluetoothPopup.qml      # Thin wrapper around panels/BluetoothPanel
│   ├── VolumePopup.qml         # Thin wrapper around panels/AudioPanel
│   ├── MprisPopup.qml          # Media player popup (seek bar, shuffle/loop toggles, multi-player tabs)
│   ├── CalendarPopup.qml       # Calendar + dsearch agenda popup
│   ├── ClockFormatPopup.qml    # Quick clock format switcher
│   ├── TrayMenuPopup.qml       # D-Bus menu for system tray items
│   ├── NotificationCard.qml    # Shared notification toast/history card
│   └── panels/                 # Single-source reusable domain panels (also lazy-loaded by SettingsCenter)
│       ├── BatteryPanel.qml    # 24h chart, hardware stats, 80% saver, top-up once, power profiles
│   │   ├── WifiPanel.qml       # Connected card, inline QR share, password prompt, forget & network list
│   │   ├── BluetoothPanel.qml  # Device list, battery %, connect/disconnect, scan
│   │   ├── AudioPanel.qml      # Output/input sliders, device switchers, per-app streams
│   │   ├── DisplayPanel.qml    # Multi-monitor presets, scale/mode/rotation, internal/DDC brightness
│   │   ├── GeneralSettingsPanel.qml     # Bar behaviour, position, module toggles & hidden tray restore
│   │   ├── AppearanceSettingsPanel.qml  # Theme mode, wallpaper presets, slideshow, corners & Night Light
│   │   ├── BarDesktopSettingsPanel.qml  # Bar top/bottom position, module reordering, desktop widgets & OSD
│   │   ├── HyprlandSettingsPanel.qml    # Live Hyprland gaps, borders, blur, layout & animation tuning
│   │   ├── WindowRulesPanel.qml         # Visual per-app Hyprland window rules editor (dshell-windowrules.lua)
│   │   ├── InputSettingsPanel.qml       # Keyboard repeat, touchpad gestures & pointer sensitivity
│   │   ├── LauncherSearchPanel.qml      # dsearch semantic/index settings with native folder pickers
│   │   └── KeybindsPanel.qml            # Interactive Hyprland keybind editor & conflict inspector
│
├── overlays/                   # Fullscreen & modal overlays
│   ├── LockScreen.qml          # Two-stage ext-session-lock-v1 + PAM lockscreen with media controls & live Caps Lock
│   ├── OsdOverlay.qml          # Native click-through OSD pill (volume, mic, brightness, power, Night Light, Caps/Num Lock)
│   ├── PowerMenu.qml           # Centered keyboard-driven session power menu (Lock, Sleep, Logout, Reboot, Shutdown)
│   ├── CaptureStudio.qml       # Screenshot (region/window/fullscreen/scroll), MP4 recording & Color Picker
│   ├── WindowSwitcher.qml      # Super+Tab live-thumbnail switcher with type-to-filter, close & Roman WS badges
│   ├── KeybindsOverlay.qml     # Searchable Hyprland keybind cheatsheet
│   ├── SettingsCenter.qml      # Modular lazy-loaded All Settings modal (Hyprland + Shell + 1-click dshell sync)
│   └── PolkitDialog.qml        # Native Polkit authentication prompt
│
├── launcher/                   # Launcher.qml + WallpaperPickerView, WidgetsView, PreviewPane, ResultDelegate, DsearchProvider
├── widgets/                    # Desktop.qml + DesktopMarquee, DesktopContextMenu, FolderWidget (Quick-Peek), WidgetFrame, WidgetCatalog.js, StocksWidget...
├── scripts/                    # Helper scripts (wallpaper_contrast.py, fetch_stocks.py, pick_folder.py, battery_history.py, ...)
├── data/                       # Static data (emoji.json, etc.)
└── docs/                       # Guides (ARCHITECTURE.md, THEMING.md, LAUNCHER.md, NOTIFICATIONS.md, ...)
```

---

## 3. Lifecycle & Memory Strategy

- **Pre-loaded popups**: `BatteryPopup` and `SettingsPopup` stay pre-loaded in `Bar.qml` (driven by `open: barWindow.activePopup === ...`) for zero-latency opening.
- **Lazy-loaded popups & launcher**: `WifiPopup`, `BluetoothPopup`, `VolumePopup`, `MprisPopup`, `CalendarPopup`, `TrayMenuPopup`, and `Launcher` mount via `LazyLoader` on demand and unload after closing (`popupUnloadTimer` / `launcherUnloadTimer`) to keep idle RSS low.
- **Scanner & discovery hygiene**: `WifiPanel` enables `WifiState.setScanning(true)` only while `active` is `true`, and `BluetoothPanel` stops adapter discovery on close/destruction so radios are never left scanning in the background.

---

## 4. Complete IPC Reference

Invoke any handler via `quickshell ipc call <target> <method> [args...]`:

| Target | Methods | Source |
| --- | --- | --- |
| `bar` | `toggle`, `toggleAutoHide`, `setAutoHide(bool)`, `toggleTransparent` | `shell.qml` |
| `popup` | `toggle(name)`, `close` (`battery`, `wifi`, `bluetooth`, `volume`, `settings`, `calendar`, `mpris`) | `shell.qml` |
| `launcher` | `toggle(mode)`, `open(mode)`, `close`, `dmenu(prompt, in, out)`, `reindex`, `reloadConfig` | `shell.qml` |
| `wallpaper` | `toggle`, `open`, `close`, `random` | `shell.qml` |
| `widgets` | `picker`, `openPicker`, `toggle`, `toggleButton`, `toggleSnap`, `preset(name)`, `savePreset(name)`, `reset` | `shell.qml` |
| `nightlight` | `toggle`, `set(bool)`, `temp(k)` | `shell.qml` |
| `theme` | `reload`, `toggle`, `setMode(dark\|light)`, `setPreset(name)`, `setStrength(key,val)`, `apply(path)`, `reapply` | `Theme.qml` |
| `battery` | `status`, `testLow`, `testCritical`, `cancel` | `BatteryMonitor.qml` |
| `lockscreen` | `lock`, `isLocked`, `testPam`, `lastProbe` | `LockScreen.qml` |
| `notifications` | `toggleDnd`, `setDnd(bool)`, `isDnd`, `clear`, `clearHistory`, `toggleCenter` | `NotificationDaemon.qml` |
| `capture` | `toggle(mode)`, `open(mode)`, `region`, `window`, `fullscreen`, `scroll`, `record`, `colorpicker`, `stop` | `CaptureStudio.qml` |
| `osd` | `volumeUp`, `volumeDown`, `volumeToggle`, `micToggle`, `brightnessUp`, `brightnessDown`, `display(icon,label,pct)`, `caps(bool)`, `num(bool)`, `checkCaps`, `checkNum`, `layout(name)` | `OsdOverlay.qml` |
| `powermenu` | `toggle`, `open`, `close` | `PowerMenu.qml` |
| `switcher` | `toggle`, `open`, `close`, `next`, `prev` | `WindowSwitcher.qml` |
| `mode` | `set(name)`, `toggle(name)`, `off`, `status` | `FocusModes.qml` |
| `keybinds` | `toggle`, `open`, `close` | `KeybindsOverlay.qml` |
| `settings` | `toggle`, `open`, `openSection(name)`, `close` | `SettingsCenter.qml` |

---

## 5. Extending the Shell (Recipes)

### Adding a New Bar Status Module + Popup + Control Center Submenu

1. **Create a singleton** (if managing new hardware/daemon state) in `MyFeature.qml` (`pragma Singleton`) and register it in `qmldir`.
2. **Create the shared UI panel** in `popups/panels/MyFeaturePanel.qml`:
   - Root element: `ColumnLayout` with `property bool showBack: false`, `property bool active: false`, `signal backClicked()`.
   - Start with `PanelHeader { showBack: root.showBack; ... }` + `Divider {}`.
3. **Create the thin bar popup** in `popups/MyFeaturePopup.qml`:
   - Compose `PopupBase` → `PopupSurface` → `MyFeaturePanel { active: root.open }`.
4. **Embed the same panel in `popups/SettingsPopup.qml`**:
   - Add a `QuickTile` calling `root.openView("myfeature")` and instantiate `MyFeaturePanel { visible: root.activeView === "myfeature"; showBack: true; active: root.open && root.activeView === "myfeature"; onBackClicked: root.openView("main") }`.
5. **Add the bar icon pill** in `modules/MyFeatureModule.qml`:
   - Subclass `BarIconModule` (~10 lines) and place it inside `Bar.qml`.

### Linting & Verifying Changes

```sh
# Static QML check
/usr/lib/qt6/bin/qmllint ~/.config/quickshell/popups/panels/*.qml ~/.config/quickshell/popups/*Popup.qml

# Live IPC smoke tests
quickshell ipc call popup toggle battery
quickshell ipc call popup toggle settings
quickshell ipc call popup close
```
