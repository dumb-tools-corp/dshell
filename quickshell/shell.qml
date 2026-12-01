import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import Quickshell.Hyprland
import "."
import "services"
import "bar"
import "widgets"
import "launcher"
import "overlays"

// Entry point for the desktop shell (see docs/ARCHITECTURE.md).
ShellRoot {
    id: root
    property bool barVisible: true
    property string pendingLauncherAction: ""
    property var pendingLauncherArgs: []

    function callLauncher(action, args) {
        pendingLauncherAction = action;
        pendingLauncherArgs = args || [];
        if (launcherLoader.active) dispatchLauncherAction();
        else launcherLoader.activeAsync = true;
    }

    function dispatchLauncherAction() {
        const target = launcherLoader.item;
        const action = pendingLauncherAction;
        const args = pendingLauncherArgs;
        if (!target || action.length === 0) return;
        pendingLauncherAction = "";
        pendingLauncherArgs = [];
        if (action === "toggle") target.toggle(args[0]);
        else if (action === "present") target.present(args[0]);
        else if (action === "dmenu") target.presentDmenu(args[0], args[1], args[2]);
        else if (action === "reindex") target.rebuildFileCache(true);
        else if (action === "reloadConfig") {
            target.loadBangConfig();
        } else if (action === "randomWallpaper") {
            target.applyRandomWallpaper(true);
        }
    }

    function closeLauncher() {
        pendingLauncherAction = "";
        pendingLauncherArgs = [];
        if (launcherLoader.active) {
            launcherLoader.item.dismiss();
            launcherUnloadTimer.restart();
        } else {
            launcherLoader.active = false;
        }
    }

    Timer {
        id: launcherUnloadTimer
        interval: 2200
        repeat: false
        onTriggered: {
            if (launcherLoader.item && !launcherLoader.item.open)
                launcherLoader.active = false;
        }
    }

    LazyLoader {
        id: launcherLoader
        Launcher {}
        onActiveChanged: {
            if (active) root.dispatchLauncherAction();
        }
    }

    Connections {
        target: launcherLoader.active ? launcherLoader.item : null
        ignoreUnknownSignals: true
        function onOpenChanged() {
            if (!launcherLoader.item) return;
            if (launcherLoader.item.open) launcherUnloadTimer.stop();
            else launcherUnloadTimer.restart();
        }
    }

    IpcHandler {
        target: "bar"
        function toggle() { root.barVisible = !root.barVisible; }
        function toggleAutoHide() { Config.set("autoHideBar", !Config.autoHideBar); }
        function setAutoHide(enabled: bool) { Config.set("autoHideBar", enabled); }
        function toggleTransparent() {
            const next = !Config.barTransparent;
            Config.set("barTransparent", next);
            if (next && Config.barOpacity >= 0.85) Config.set("barOpacity", 0.0);
            else if (!next && Config.barOpacity < 0.5) Config.set("barOpacity", 1.0);
        }
    }

    IpcHandler {
        target: "popup"
        function toggle(name: string): void {
            const fm = Hyprland.focusedMonitor;
            const focused = fm ? fm.name : "";
            let target = null;
            for (let i = 0; i < bars.instances.length; i++) {
                const b = bars.instances[i];
                if (b.screen && b.screen.name === focused) target = b;
            }
            if (!target && bars.instances.length > 0) target = bars.instances[0];
            for (let i = 0; i < bars.instances.length; i++) {
                const b = bars.instances[i];
                if (b === target) b.activePopup = (b.activePopup === name ? "" : name);
                else b.activePopup = "";
            }
        }
        function close(): void {
            for (let i = 0; i < bars.instances.length; i++) bars.instances[i].activePopup = "";
        }
    }

    IpcHandler {
        target: "launcher"
        function toggle(mode: string): void { root.callLauncher("toggle", [mode]); }
        function open(mode: string): void { root.callLauncher("present", [mode]); }
        function close(): void { root.closeLauncher(); }
        function dmenu(prompt: string, inPath: string, outPath: string): void {
            root.callLauncher("dmenu", [prompt, inPath, outPath]);
        }
        function reindex(): void { root.callLauncher("reindex", []); }
        function reloadConfig(): void { root.callLauncher("reloadConfig", []); }
    }

    IpcHandler {
        target: "wallpaper"
        function toggle(): void { root.callLauncher("toggle", ["wallpapers"]); }
        function open(): void { root.callLauncher("present", ["wallpapers"]); }
        function close(): void { root.closeLauncher(); }
        function random(): void { root.callLauncher("randomWallpaper", []); }
    }

    IpcHandler {
        target: "widgets"
        function picker(): void { root.callLauncher("toggle", ["widgets"]); }
        function openPicker(): void { root.callLauncher("present", ["widgets"]); }
        function toggle(): void { Config.set("desktopWidgetsEnabled", !Config.desktopWidgetsEnabled); }
        function toggleButton(): void { Config.set("showDesktopWidgetsButton", !Config.showDesktopWidgetsButton); }
        function toggleSnap(): void { Config.set("desktopGridSnap", !Config.desktopGridSnap); }
        function preset(name: string): void { Config.applyLayoutPreset(name, ""); }
        function savePreset(name: string): void { Config.saveLayoutPreset(name || "Custom", ""); }
        function reset(): void { Config.resetDesktopLayout(); }
    }

    IpcHandler {
        target: "nightlight"
        function toggle(): void { NightLight.toggle(); }
        function set(enabled: bool): void { NightLight.setEnabled(enabled); }
        function temp(k: string): void { NightLight.setTemp(k); }
    }

    NotificationDaemon {
        id: notificationDaemon
        Component.onCompleted: ShellState.notificationDaemon = notificationDaemon
    }

    BatteryMonitor {
        notifications: notificationDaemon
    }

    LockScreen {
        id: lockScreen
    }

    PolkitDialog {}
    WindowSwitcher {}
    CaptureStudio {}
    KeybindsOverlay {}
    SettingsCenter {}
    PowerMenu {}
    OsdOverlay {}

    // Desktop layer: widgets sit above the wallpaper and below normal windows.
    Variants {
        id: desktops
        model: Quickshell.screens
        Desktop {
            onPickerRequested: root.callLauncher("present", ["widgets"])
            onWallpaperRequested: root.callLauncher("present", ["wallpapers"])
        }
    }

    Variants {
        id: bars
        model: Quickshell.screens
        Bar {
            visible: root.barVisible
            notifications: notificationDaemon
        }
    }
}
