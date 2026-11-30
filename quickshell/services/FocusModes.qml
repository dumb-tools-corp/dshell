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

    // Track caffeine flag for clean save/restore
    property bool caffeineOn: false
    FileView {
        id: caffeineCheck
        path: "/tmp/caffeine_on"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.caffeineOn = true
        onLoadFailed: root.caffeineOn = false
    }

    function setCaffeine(wantOn) {
        if (wantOn === root.caffeineOn) return;
        Quickshell.execDetached([Config.homeDir + "/.config/hypr/scripts/caffeine.sh", wantOn ? "on" : "off"]);
        // Fallback: if script only supports toggle, ensure state matches
        caffeineFallbackTimer.wantOn = wantOn;
        caffeineFallbackTimer.restart();
    }

    Timer {
        id: caffeineFallbackTimer
        property bool wantOn: false
        interval: 450
        repeat: false
        onTriggered: {
            caffeineCheck.reload();
            if (root.caffeineOn !== wantOn) {
                Quickshell.execDetached([Config.homeDir + "/.config/hypr/scripts/caffeine.sh", "toggle"]);
            }
        }
    }

    function captureSnapshot() {
        const nd = ShellState.notificationDaemon;
        return {
            dnd: nd ? !!nd.dnd : false,
            autoHideBar: !!Config.autoHideBar,
            desktopWidgetsEnabled: !!Config.desktopWidgetsEnabled,
            nightLightEnabled: !!NightLight.enabled,
            nightLightTemp: String(NightLight.temp || "3400K"),
            caffeineOn: !!root.caffeineOn,
            themeMode: String(Theme.mode || "dark"),
            activeLayoutPreset: String(Config.activeLayoutPreset || "")
        };
    }

    function restoreSnapshot() {
        const snap = root.savedSnapshot;
        root.savedSnapshot = null;
        if (!snap) return;

        const nd = ShellState.notificationDaemon;
        if (nd) nd.dnd = !!snap.dnd;
        Config.set("autoHideBar", !!snap.autoHideBar);
        Config.set("desktopWidgetsEnabled", !!snap.desktopWidgetsEnabled);
        NightLight.setTemp(snap.nightLightTemp);
        NightLight.setEnabled(!!snap.nightLightEnabled);
        setCaffeine(!!snap.caffeineOn);
        if (snap.themeMode && snap.themeMode !== Theme.mode) {
            Theme.setMode(snap.themeMode);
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
                restoreSnapshot();
                Notify.status(prevLabel + " mode off");
            }
            return;
        }
        if (!modeMeta[m]) return;
        if (root.activeMode === m) return;

        // Capture baseline snapshot only when entering from normal mode
        if (root.activeMode === "") {
            root.savedSnapshot = captureSnapshot();
        } else {
            // Reset timer from previous mode if leaving focus
            ShellState.clearTimerIfSource("focus");
        }

        root.activeMode = m;
        ShellState.activeMode = m;
        const nd = ShellState.notificationDaemon;

        if (m === "focus") {
            if (nd) nd.dnd = true;
            Config.set("autoHideBar", true);
            Config.set("desktopWidgetsEnabled", false);
            if (!ShellState.timerRunning) {
                ShellState.startFocusTimer(25);
            }
            Notify.status("Focus mode on (DND · Auto-hide · 25m)");
        } else if (m === "presentation") {
            if (nd) nd.dnd = true;
            Config.set("desktopWidgetsEnabled", false);
            setCaffeine(true);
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
        const dayH = Math.max(0, Math.min(23, Number(Config.dayThemeHour) || 7));
        const nightH = Math.max(0, Math.min(23, Number(Config.nightThemeHour) || 19));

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
