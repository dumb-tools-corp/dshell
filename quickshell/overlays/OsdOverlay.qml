import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import ".."

// Native Shell OSD Pill Overlay for Volume, Mic Mute, Brightness, Power Profile, and Caps/Num Lock.
// Lazy-loaded & non-interactive (click-through).
// IPC: `quickshell ipc call osd show <icon> <label> <percent>` | `caps <bool>` | `num <bool>`
Scope {
    id: root

    property bool armed: false
    property bool shown: false
    property string osdIcon: "󰕾"
    property string osdLabel: ""
    property int osdPercent: -1       // -1 = status-only pill (no progress bar)
    property color osdAccent: Theme.primary

    property real _lastSinkVol: -1
    property bool _lastSinkMuted: false
    property bool _lastSrcMuted: false
    property int _lastBright: -1
    property string _lastProfile: ""

    readonly property var targetScreen: {
        const fm = Hyprland.focusedMonitor;
        if (fm) {
            for (let i = 0; i < Quickshell.screens.length; i++)
                if (Quickshell.screens[i].name === fm.name) return Quickshell.screens[i];
        }
        return Quickshell.screens.length > 0 ? Quickshell.screens[0] : null;
    }

    function present(icon, label, pct, accentColor) {
        if (!Config.nativeOsdEnabled) return;
        root.osdIcon = String(icon || "󰕾");
        root.osdLabel = String(label || "");
        root.osdPercent = (pct === undefined || pct === null) ? -1 : Math.round(Number(pct));
        root.osdAccent = accentColor || Theme.primary;
        root.shown = true;
        hideTimer.restart();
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
        target: Audio
        function onSinkVolumeChanged() {
            if (!root.armed) return;
            if (Math.abs(Audio.sinkVolume - root._lastSinkVol) < 0.005) return;
            root._lastSinkVol = Audio.sinkVolume;
            const pct = Math.round(Audio.sinkVolume * 100);
            root.present(
                Audio.volumeIcon,
                Audio.sinkMuted ? "Muted" : ("Volume " + pct + "%"),
                Audio.sinkMuted ? 0 : Math.min(100, pct),
                Audio.sinkMuted ? Theme.error : (pct > 100 ? Theme.warning : Theme.primary)
            );
        }
        function onSinkMutedChanged() {
            if (!root.armed || Audio.sinkMuted === root._lastSinkMuted) return;
            root._lastSinkMuted = Audio.sinkMuted;
            const pct = Math.round(Audio.sinkVolume * 100);
            root.present(
                Audio.volumeIcon,
                Audio.sinkMuted ? "Audio Muted" : ("Volume " + pct + "%"),
                Audio.sinkMuted ? 0 : Math.min(100, pct),
                Audio.sinkMuted ? Theme.error : Theme.primary
            );
        }
        function onSourceMutedChanged() {
            if (!root.armed || Audio.sourceMuted === root._lastSrcMuted) return;
            root._lastSrcMuted = Audio.sourceMuted;
            root.present(
                Audio.sourceMuted ? "󰍭" : "󰍬",
                Audio.sourceMuted ? "Microphone Muted" : "Microphone Live",
                -1,
                Audio.sourceMuted ? Theme.error : Theme.success
            );
        }
    }

    Connections {
        target: Brightness
        function onPercentChanged() {
            if (!root.armed || Brightness.percent === root._lastBright || Brightness.percent < 0) return;
            root._lastBright = Brightness.percent;
            root.present(Brightness.icon, "Brightness " + Brightness.percent + "%", Brightness.percent, Theme.warning);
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

    IpcHandler {
        target: "osd"
        function display(icon: string, label: string, percent: int): void {
            root.present(icon, label, percent, Theme.primary);
        }
        function caps(enabled: bool): void {
            root.present("󰪛", enabled ? "Caps Lock On" : "Caps Lock Off", -1, enabled ? Theme.warning : Theme.on_surface_variant);
        }
        function num(enabled: bool): void {
            root.present("󰎠", enabled ? "Num Lock On" : "Num Lock Off", -1, enabled ? Theme.primary : Theme.on_surface_variant);
        }
    }

    LazyLoader {
        active: root.shown

        PanelWindow {
            screen: root.targetScreen
            anchors { bottom: true }
            margins.bottom: 46
            implicitWidth: Math.max(210, Math.min(320, pillRow.implicitWidth + 30))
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
