import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import ".."

// Native Shell OSD Pill Overlay for Volume, Mic Mute, Brightness, Power Profile,
// Night Light, Caffeine, System Toggles, and Caps/Num Lock.
// Lazy-loaded & non-interactive (click-through).
//
// IPC:
//   quickshell ipc call osd volumeUp | volumeDown | volumeToggle | micToggle
//   quickshell ipc call osd brightnessUp | brightnessDown
//   quickshell ipc call osd display <icon> <label> <percent>
//   quickshell ipc call osd caps <bool> | num <bool>
Scope {
    id: root

    property bool armed: false
    property bool shown: false
    onShownChanged: ShellState.osdVisible = shown
    Component.onDestruction: ShellState.osdVisible = false
    property string osdIcon: "󰕾"
    property string osdLabel: ""
    property int osdPercent: -1       // -1 = status-only pill (no progress bar)
    property color osdAccent: Theme.primary

    property real _lastSinkVol: -1
    property bool _lastSinkMuted: false
    property bool _lastSrcMuted: false
    property int _lastBright: -1
    property string _lastProfile: ""
    property bool _lastNightLight: false
    property string _pendingLockCheck: "" // "" | "init" | "caps" | "num"
    property string _pendingStepKind: ""  // "" | "volume" | "mic" | "brightness"

    Timer {
        id: stepSettleTimer
        interval: 45
        repeat: false
        onTriggered: {
            const k = root._pendingStepKind;
            root._pendingStepKind = "";
            if (k === "volume") root.showVolumeNow();
            else if (k === "mic") root.showMicNow();
            else if (k === "brightness") root.showBrightnessNow();
        }
    }

    function scheduleStepShow(kind) {
        root._pendingStepKind = kind;
        stepSettleTimer.restart();
    }

    Process {
        id: lockStateProc
        command: [
            "sh", "-c",
            "c=0; n=0; " +
            "if ls /sys/class/leds/*::capslock/brightness >/dev/null 2>&1; then " +
            "  grep -q '^1$' /sys/class/leds/*::capslock/brightness 2>/dev/null && c=1; " +
            "  grep -q '^1$' /sys/class/leds/*::numlock/brightness 2>/dev/null && n=1; " +
            "elif command -v hyprctl >/dev/null 2>&1; then " +
            "  eval \"$(hyprctl devices -j 2>/dev/null | python3 -c 'import sys,json; d=json.load(sys.stdin); ks=d.get(\"keyboards\",[]); print(\"c=%d n=%d\"%(any(k.get(\"capsLock\") for k in ks), any(k.get(\"numLock\") for k in ks)))' 2>/dev/null)\"; " +
            "fi; printf '%s %s\\n' \"$c\" \"$n\""
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const parts = text.trim().split(/\s+/);
                const caps = parts[0] === "1";
                const num = parts[1] === "1";
                ShellState.capsLockOn = caps;
                ShellState.numLockOn = num;
                const mode = root._pendingLockCheck;
                root._pendingLockCheck = "";
                if (mode === "caps" && !ShellState.screenLocked) {
                    root.present("󰪛", caps ? "Caps Lock On" : "Caps Lock Off", -1, caps ? Theme.warning : Theme.on_surface_variant);
                } else if (mode === "num" && !ShellState.screenLocked) {
                    root.present("󰎠", num ? "Num Lock On" : "Num Lock Off", -1, num ? Theme.primary : Theme.on_surface_variant);
                }
            }
        }
    }

    Timer {
        id: lockReadDelay
        interval: 25
        repeat: false
        onTriggered: {
            if (lockStateProc.running) lockStateProc.running = false;
            lockStateProc.running = true;
        }
    }

    function queryLockState(mode) {
        root._pendingLockCheck = mode;
        lockReadDelay.restart();
    }

    Component.onCompleted: queryLockState("init")

    readonly property var targetScreen: {
        const fm = Hyprland.focusedMonitor;
        if (fm) {
            for (let i = 0; i < Quickshell.screens.length; i++)
                if (Quickshell.screens[i].name === fm.name) return Quickshell.screens[i];
        }
        return Quickshell.screens.length > 0 ? Quickshell.screens[0] : null;
    }

    function toneToColor(tone) {
        const t = String(tone || "").toLowerCase();
        if (t === "error" || t === "danger") return Theme.error;
        if (t === "warning" || t === "warn") return Theme.warning;
        if (t === "success" || t === "ok") return Theme.success;
        if (t === "muted") return Theme.on_surface_variant;
        return Theme.primary;
    }

    function present(icon, label, pct, accentColor) {
        if (!Config.nativeOsdEnabled || ShellState.screenLocked) return;
        root.osdIcon = String(icon || "󰕾");
        root.osdLabel = String(label || "");
        root.osdPercent = (pct === undefined || pct === null) ? -1 : Math.round(Number(pct));
        root.osdAccent = accentColor || Theme.primary;
        root.shown = true;
        hideTimer.restart();
    }

    function showVolumeNow() {
        if (root._pendingStepKind === "volume") {
            stepSettleTimer.stop();
            root._pendingStepKind = "";
        }
        const pct = Math.round(Audio.sinkVolume * 100);
        root._lastSinkVol = Audio.sinkVolume;
        root._lastSinkMuted = Audio.sinkMuted;
        root.present(
            Audio.volumeIcon,
            Audio.sinkMuted ? "Audio Muted" : ("Volume " + pct + "%"),
            Audio.sinkMuted ? 0 : Math.min(100, pct),
            Audio.sinkMuted ? Theme.error : (pct > 100 ? Theme.warning : Theme.primary)
        );
    }

    function showMicNow() {
        if (root._pendingStepKind === "mic") {
            stepSettleTimer.stop();
            root._pendingStepKind = "";
        }
        root._lastSrcMuted = Audio.sourceMuted;
        root.present(
            Audio.sourceMuted ? "󰍭" : "󰍬",
            Audio.sourceMuted ? "Microphone Muted" : "Microphone Live",
            -1,
            Audio.sourceMuted ? Theme.error : Theme.success
        );
    }

    function showBrightnessNow() {
        if (root._pendingStepKind === "brightness") {
            stepSettleTimer.stop();
            root._pendingStepKind = "";
        }
        root._lastBright = Brightness.percent;
        const pct = Math.max(0, Math.min(100, Brightness.percent));
        const ic = pct < 35 ? "󰃞" : (pct < 70 ? "󰃟" : "󰃠");
        root.present(ic, "Brightness " + pct + "%", pct, Theme.warning);
    }

    Timer {
        id: armTimer
        interval: 1800
        repeat: false
        running: true
        onTriggered: {
            root._lastSinkVol = Audio.sinkVolume;
            root._lastSinkMuted = Audio.sinkMuted;
            root._lastSrcMuted = Audio.sourceMuted;
            root._lastBright = Brightness.percent;
            root._lastProfile = String(Battery.powerProfile || "");
            root._lastNightLight = NightLight.enabled;
            root.armed = true;
        }
    }

    Timer {
        id: hideTimer
        interval: 1550
        repeat: false
        onTriggered: root.shown = false
    }

    Connections {
        target: ShellState
        function onOsdRequested(icon, label, percent, tone) {
            root.present(icon, label, percent, root.toneToColor(tone));
        }
    }

    Connections {
        target: Audio
        function onSinkVolumeChanged() {
            if (!root.armed) return;
            if (Math.abs(Audio.sinkVolume - root._lastSinkVol) < 0.005) return;
            root.showVolumeNow();
        }
        function onSinkMutedChanged() {
            if (!root.armed || Audio.sinkMuted === root._lastSinkMuted) return;
            root.showVolumeNow();
        }
        function onSourceMutedChanged() {
            if (!root.armed || Audio.sourceMuted === root._lastSrcMuted) return;
            root.showMicNow();
        }
    }

    Connections {
        target: Brightness
        function onPercentChanged() {
            if (!root.armed || Brightness.percent === root._lastBright || Brightness.percent < 0) return;
            root.showBrightnessNow();
        }
    }

    Connections {
        target: Battery
        function onPowerProfileChanged() {
            const p = String(Battery.powerProfile || "");
            if (!root.armed || !p || p === root._lastProfile) return;
            root._lastProfile = p;
            const ic = p === "performance" ? "󰓅" : (p === "power-saver" ? "󰌪" : "󰾅");
            const col = p === "performance" ? Theme.error : (p === "power-saver" ? Theme.success : Theme.primary);
            root.present(ic, "Power: " + Battery.powerProfileLabel, -1, col);
        }
    }

    Connections {
        target: NightLight
        function onEnabledChanged() {
            if (!root.armed || NightLight.enabled === root._lastNightLight) return;
            root._lastNightLight = NightLight.enabled;
            root.present(
                NightLight.enabled ? "󰖔" : "󰖙",
                NightLight.enabled ? ("Night Light On (" + NightLight.temp + ")") : "Night Light Off",
                -1,
                NightLight.enabled ? Theme.warning : Theme.on_surface_variant
            );
        }
    }

    IpcHandler {
        target: "osd"
        function volumeUp(): void {
            Audio.stepSinkVolume(0.05);
            root.scheduleStepShow("volume");
        }
        function volumeDown(): void {
            Audio.stepSinkVolume(-0.05);
            root.scheduleStepShow("volume");
        }
        function volumeToggle(): void {
            Audio.toggleNodeMute(Audio.sink);
            root.scheduleStepShow("volume");
        }
        function micToggle(): void {
            Audio.toggleNodeMute(Audio.source);
            root.scheduleStepShow("mic");
        }
        function brightnessUp(): void {
            Brightness.step(5);
            root.scheduleStepShow("brightness");
        }
        function brightnessDown(): void {
            Brightness.step(-5);
            root.scheduleStepShow("brightness");
        }
        function display(icon: string, label: string, percent: int): void {
            root.present(icon, label, percent, Theme.primary);
        }
        function caps(enabled: bool): void {
            ShellState.capsLockOn = enabled;
            if (!ShellState.screenLocked)
                root.present("󰪛", enabled ? "Caps Lock On" : "Caps Lock Off", -1, enabled ? Theme.warning : Theme.on_surface_variant);
        }
        function num(enabled: bool): void {
            ShellState.numLockOn = enabled;
            if (!ShellState.screenLocked)
                root.present("󰎠", enabled ? "Num Lock On" : "Num Lock Off", -1, enabled ? Theme.primary : Theme.on_surface_variant);
        }
        function checkCaps(): void {
            root.queryLockState("caps");
        }
        function checkNum(): void {
            root.queryLockState("num");
        }
        function layout(name: string): void {
            const raw = String(name || "dwindle").trim().toLowerCase();
            const k = (raw === "floating" || raw === "lua:floating") ? "lua:floating" : raw;
            ShellState.activeLayout = k;
            const meta = {
                "dwindle":      { icon: "󰕰", label: "Layout: Dwindle",   col: Theme.primary },
                "master":       { icon: "󰕴", label: "Layout: Master",    col: Theme.primary },
                "scrolling":    { icon: "󰌨", label: "Layout: Scrolling", col: Theme.warning },
                "monocle":      { icon: "󰊓", label: "Layout: Monocle",   col: Theme.success },
                "lua:floating": { icon: "󰖲", label: "Layout: Floating",  col: Theme.secondary }
            };
            const labelBase = k.replace(/^lua:/, "");
            const m = meta[k] || {
                icon: "󰕰",
                label: "Layout: " + (labelBase.length > 0 ? (labelBase.charAt(0).toUpperCase() + labelBase.slice(1)) : "Dwindle"),
                col: Theme.primary
            };
            root.present(m.icon, m.label, -1, m.col);
        }
    }

    LazyLoader {
        active: root.shown

        PanelWindow {
            screen: root.targetScreen
            anchors { bottom: true }
            margins.bottom: 15
            implicitWidth: Math.max(210, Math.min(440, pillRow.implicitWidth + 32))
            implicitHeight: root.osdPercent >= 0 ? 52 : 40
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-osd"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            mask: Region {}

            Rectangle {
                anchors.fill: parent
                radius: Theme.popupRadius
                color: Theme.alpha(Theme.surface, 0.96)
                border.width: Theme.popupBorderWidth
                border.color: Theme.popupBorderColor

                ColumnLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    anchors.topMargin: 8
                    anchors.bottomMargin: 8
                    spacing: 6

                    RowLayout {
                        id: pillRow
                        Layout.fillWidth: true
                        spacing: 10

                        Text {
                            text: root.osdIcon
                            color: root.osdAccent
                            font.family: Theme.fontFamily
                            font.pixelSize: 16
                            font.bold: true
                        }

                        Text {
                            Layout.fillWidth: true
                            text: root.osdLabel
                            elide: Text.ElideRight
                            color: Theme.foreground
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                            font.bold: true
                        }
                    }

                    Rectangle {
                        visible: root.osdPercent >= 0
                        Layout.fillWidth: true
                        Layout.preferredHeight: 5
                        radius: Config.cornerRadius
                        color: Theme.surface_variant

                        Rectangle {
                            height: parent.height
                            width: parent.width * Math.max(0, Math.min(1, root.osdPercent / 100.0))
                            radius: parent.radius
                            color: root.osdAccent
                            Behavior on width { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
                        }
                    }
                }
            }
        }
    }
}
