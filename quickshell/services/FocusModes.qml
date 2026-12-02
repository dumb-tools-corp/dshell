pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import ".."

// One-click Context Modes (Focus, Presentation, Night) + Auto Day/Night Cycle.
//
// IPC:
//   quickshell ipc call mode toggle focus|presentation|night
//   quickshell ipc call mode set focus|presentation|night|off
//   quickshell ipc call mode status
Singleton {
    id: root

    property string activeMode: ""
    property var savedSnapshot: null
    property string lastAutoPhase: "" // "day" | "night" | ""
    property bool _restored: false

    function persistMode(immediate) {
        if (!root._restored) return;
        RuntimeState.set("focusMode", root.activeMode.length > 0 ? {
            activeMode: root.activeMode,
            savedSnapshot: root.savedSnapshot
        } : null, !!immediate);
    }

    function restoreMode() {
        if (!RuntimeState.isLoaded || root._restored) return;
        const saved = RuntimeState.get("focusMode", null);
        if (saved && typeof saved === "object" && saved.activeMode && modeMeta[saved.activeMode]) {
            root.activeMode = String(saved.activeMode);
            root.savedSnapshot = saved.savedSnapshot || null;
            ShellState.activeMode = root.activeMode;
        }
        root._restored = true;
    }

    Connections {
        target: RuntimeState
        function onIsLoadedChanged() { if (RuntimeState.isLoaded) root.restoreMode(); }
    }
    Component.onCompleted: root.restoreMode()

    readonly property var modeMeta: ({
        focus: {
            id: "focus",
            label: "Focus",
            icon: "󰔟",
            desc: "DND on · Auto-hide bar · Minimal widgets · 25m timer"
        },
        presentation: {
            id: "presentation",
            label: "Present",
            icon: "󰐨",
            desc: "DND on · Hide desktop widgets · Caffeine on"
        },
        night: {
            id: "night",
            label: "Night",
            icon: "󰖔",
            desc: "Dark theme · Warm Night Light · DND on"
        }
    })

    function getMeta(modeId) {
        return modeMeta[modeId] || { id: "", label: "Normal", icon: "󰀻", desc: "" };
    }

    function captureSnapshot() {
        const nd = ShellState.notificationDaemon;
        return {
            dnd: nd ? !!nd.dnd : false,
            autoHideBar: !!Config.autoHideBar,
            desktopWidgetsEnabled: !!Config.desktopWidgetsEnabled,
            nightLightEnabled: !!NightLight.enabled,
            nightLightTemp: String(NightLight.temp || "3400K"),
            caffeineOn: !!Caffeine.active,
            themeMode: String(Theme.mode || "dark"),
            activeLayoutPreset: String(Config.activeLayoutPreset || ""),
            desktopSnap: Config.autoPresetOnFocusMode ? Config.captureDesktopSnapshot() : null
        };
    }

    function restoreSnapshot(keepSnapshot, nextMode) {
        const snap = root.savedSnapshot;
        if (!keepSnapshot) root.savedSnapshot = null;
        if (!snap) return;

        const nd = ShellState.notificationDaemon;
        if (nd) nd.dnd = !!snap.dnd;
        Config.set("autoHideBar", !!snap.autoHideBar);
        if (snap.desktopSnap) {
            Config.restoreDesktopSnapshot(snap.desktopSnap);
        }
        if (snap.activeLayoutPreset !== undefined) {
            Config.set("activeLayoutPreset", String(snap.activeLayoutPreset || ""));
        }
        Config.set("desktopWidgetsEnabled", !!snap.desktopWidgetsEnabled);
        if (nextMode !== "night") {
            NightLight.setTemp(snap.nightLightTemp);
            NightLight.setEnabled(!!snap.nightLightEnabled);
            if (snap.themeMode && snap.themeMode !== Theme.mode) {
                Theme.setMode(snap.themeMode);
            }
        }
        if (nextMode !== "presentation") {
            Caffeine.setEnabled(!!snap.caffeineOn);
        }
        ShellState.clearTimerIfSource("focus");
    }

    function setMode(mode) {
        const m = String(mode || "").trim().toLowerCase();
        if (m === "" || m === "off" || m === "normal" || m === "none") {
            if (root.activeMode !== "") {
                const prevLabel = getMeta(root.activeMode).label;
                root.activeMode = "";
                ShellState.activeMode = "";
                restoreSnapshot(false, "");
                root.persistMode(true);
                Notify.status(prevLabel + " mode off");
            }
            return;
        }
        if (!modeMeta[m]) return;
        if (root.activeMode === m) return;

        // Capture baseline snapshot when entering from normal mode, or cleanly restore
        // the previous mode's changes before applying the newly selected mode.
        if (root.activeMode === "") {
            root.savedSnapshot = captureSnapshot();
        } else {
            if (root.savedSnapshot) {
                restoreSnapshot(true, m);
            } else {
                ShellState.clearTimerIfSource("focus");
                root.savedSnapshot = captureSnapshot();
            }
        }

        root.activeMode = m;
        ShellState.activeMode = m;
        root.persistMode(true);
        const nd = ShellState.notificationDaemon;

        if (m === "focus") {
            if (nd) nd.dnd = true;
            Config.set("autoHideBar", true);
            if (Config.autoPresetOnFocusMode) {
                Config.applyLayoutPreset("Focus", "");
            } else {
                Config.set("desktopWidgetsEnabled", false);
            }
            if (!ShellState.timerRunning) {
                ShellState.startFocusTimer(25);
            }
            Notify.status(Config.autoPresetOnFocusMode
                ? "Focus mode on (DND · Focus widget preset · 25m)"
                : "Focus mode on (DND · Auto-hide · 25m)");
        } else if (m === "presentation") {
            if (nd) nd.dnd = true;
            Config.set("desktopWidgetsEnabled", false);
            Caffeine.setEnabled(true);
            Notify.status("Presentation mode on (DND · Caffeine · Widgets hidden)");
        } else if (m === "night") {
            if (nd) nd.dnd = true;
            Theme.setMode("dark");
            NightLight.setTemp("2700K");
            NightLight.setEnabled(true);
            Notify.status("Night mode on (Dark · 2700K · DND)");
        }
    }

    function toggleMode(mode) {
        const m = String(mode || "").trim().toLowerCase();
        if (root.activeMode === m) setMode("off");
        else setMode(m);
    }

    Connections {
        target: ShellState
        function onExitModeRequested() {
            root.setMode("off");
        }
    }

    // ---- Auto Day/Night Theme, NightLight & Paired Wallpaper Scheduler ----
    function evaluateSchedule(force) {
        if (!Config.isLoaded || !Config.autoThemeSchedule) {
            root.lastAutoPhase = "";
            return;
        }
        const now = new Date();
        const hour = now.getHours();
        const rawDay = (Config.dayThemeHour !== undefined && Config.dayThemeHour !== null && !isNaN(Number(Config.dayThemeHour)))
            ? Number(Config.dayThemeHour) : 7;
        const rawNight = (Config.nightThemeHour !== undefined && Config.nightThemeHour !== null && !isNaN(Number(Config.nightThemeHour)))
            ? Number(Config.nightThemeHour) : 19;
        const dayH = Math.max(0, Math.min(23, Math.round(rawDay)));
        const nightH = Math.max(0, Math.min(23, Math.round(rawNight)));

        const isDay = (dayH < nightH)
            ? (hour >= dayH && hour < nightH)
            : (hour >= dayH || hour < nightH);
        const phase = isDay ? "day" : "night";

        if (!force && phase === root.lastAutoPhase) return;
        root.lastAutoPhase = phase;

        // Respect manual Night context mode override
        if (root.activeMode === "night" && isDay) return;

        const targetTheme = isDay ? "light" : "dark";
        if (Theme.mode !== targetTheme) {
            Theme.setMode(targetTheme);
        }
        NightLight.setEnabled(!isDay);

        const wp = String(isDay ? Config.dayWallpaper : Config.nightWallpaper || "").trim();
        if (wp.length > 0) {
            Theme.applyWallpaper(Config.expandHome(wp));
        }
    }

    Timer {
        id: scheduleTimer
        interval: 60000
        repeat: true
        running: Config.isLoaded && Config.autoThemeSchedule
        onTriggered: root.evaluateSchedule(false)
    }

    // ---- Timed Wallpaper Slideshow (auto-pauses on battery & when screen locked) ----
    function advanceSlideshow() {
        if (!Config.isLoaded || (Number(Config.wallpaperSlideshowMinutes) || 0) <= 0) return;
        if (ShellState.screenLocked) return;
        if (Config.wallpaperSlideshowPauseBattery && Battery.hasBattery && !Battery.plugged) return;
        if (slideshowProc.running) return;
        const dir = Config.expandHome(Config.wallpaperDir || "~/Pictures/Wallpapers");
        slideshowProc.command = ["python3", Quickshell.shellPath("scripts/list_wallpapers.py"), dir, "random"];
        slideshowProc.running = true;
    }

    Process {
        id: slideshowProc
        stdout: StdioCollector {
            onStreamFinished: {
                const p = String(text || "").trim();
                if (p.length > 0 && p !== Theme.activeWallpaperPath) {
                    Theme.applyWallpaper(p, "");
                }
            }
        }
    }

    Timer {
        id: wallpaperSlideshowTimer
        interval: Math.max(1, Number(Config.wallpaperSlideshowMinutes) || 30) * 60000
        repeat: true
        running: Config.isLoaded && (Number(Config.wallpaperSlideshowMinutes) || 0) > 0
        onTriggered: root.advanceSlideshow()
    }

    Connections {
        target: Config
        function onIsLoadedChanged() {
            if (Config.isLoaded && Config.autoThemeSchedule) root.evaluateSchedule(false);
        }
        function onAutoThemeScheduleChanged() {
            if (Config.autoThemeSchedule) root.evaluateSchedule(true);
            else root.lastAutoPhase = "";
        }
        function onDayThemeHourChanged() { if (Config.autoThemeSchedule) root.evaluateSchedule(true); }
        function onNightThemeHourChanged() { if (Config.autoThemeSchedule) root.evaluateSchedule(true); }
    }

    IpcHandler {
        target: "mode"
        function set(name: string): void { root.setMode(name); }
        function toggle(name: string): void { root.toggleMode(name); }
        function off(): void { root.setMode("off"); }
        function status(): string {
            return JSON.stringify({
                active: root.activeMode,
                autoSchedule: Config.autoThemeSchedule,
                phase: root.lastAutoPhase
            });
        }
    }
}
