import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

WidgetFrame {
    id: root
    widgetId: "quicktimer"
    title: "QUICK TIMERS"
    icon: "󱎫"
    minWidth: 220; minHeight: 150; maxWidth: 420; maxHeight: 320
    compactWidth: 268; compactHeight: 176; expandedWidth: 344; expandedHeight: 246

    readonly property var presetMins: {
        const d = Config.desktopWidgetData && Config.desktopWidgetData["quicktimer_cfg"];
        const raw = (d && d.presets) ? String(d.presets) : "3, 5, 10, 15, 30, 45";
        const arr = raw.split(",").map(s => Math.max(1, parseInt(s.trim()) || 0)).filter(n => n > 0).slice(0, 6);
        return arr.length > 0 ? arr : [3, 5, 10, 15, 30, 45];
    }

    property int totalSecs: 300
    property int leftSecs: 0
    property double endTimeMs: 0
    property bool active: false
    property bool _restored: false

    function persistState(immediate) {
        if (!root._restored) return;
        RuntimeState.set("quicktimer", {
            active: root.active,
            totalSecs: root.totalSecs,
            leftSecs: root.leftSecs,
            endTimeMs: root.active ? root.endTimeMs : 0
        }, !!immediate);
    }

    function restoreState() {
        if (!RuntimeState.isLoaded || root._restored) return;
        const saved = RuntimeState.get("quicktimer", null);
        if (saved && typeof saved === "object") {
            root.totalSecs = Math.max(1, Number(saved.totalSecs) || 300);
            if (saved.active && Number(saved.endTimeMs) > 0) {
                const left = Math.ceil((Number(saved.endTimeMs) - Date.now()) / 1000);
                if (left > 0) {
                    root.leftSecs = left;
                    root.endTimeMs = Number(saved.endTimeMs);
                    root.active = true;
                } else {
                    root.leftSecs = 0;
                    root.endTimeMs = 0;
                    root.active = false;
                }
            } else {
                root.leftSecs = Math.max(0, Number(saved.leftSecs) || 0);
                root.endTimeMs = 0;
                root.active = false;
            }
        }
        root._restored = true;
        root.syncShellTimer();
    }

    function startPreset(mins) {
        totalSecs = mins * 60;
        leftSecs = totalSecs;
        endTimeMs = Date.now() + totalSecs * 1000;
        active = true;
        persistState(true);
    }

    function toggleActive() {
        if (root.active) {
            root.active = false;
            root.endTimeMs = 0;
        } else if (root.leftSecs > 0) {
            root.endTimeMs = Date.now() + root.leftSecs * 1000;
            root.active = true;
        }
        persistState(true);
    }

    function clearTimer() {
        root.active = false;
        root.leftSecs = 0;
        root.endTimeMs = 0;
        persistState(true);
        ShellState.clearTimerIfSource("quicktimer");
    }

    function syncShellTimer() {
        if (root.active && root.leftSecs > 0) {
            ShellState.timerSource = "quicktimer";
            ShellState.timerLabel = "Timer";
            ShellState.timerTotalSecs = root.totalSecs;
            ShellState.timerRemainingSecs = root.leftSecs;
            ShellState.timerRunning = true;
        } else {
            ShellState.clearTimerIfSource("quicktimer");
        }
    }

    onActiveChanged: syncShellTimer()
    Component.onCompleted: restoreState()
    Component.onDestruction: {
        persistState(true);
        ShellState.clearTimerIfSource("quicktimer");
    }

    Connections {
        target: RuntimeState
        function onIsLoadedChanged() { if (RuntimeState.isLoaded) root.restoreState(); }
    }

    Connections {
        target: ShellState
        function onToggleTimerRequested() {
            if (ShellState.timerSource === "quicktimer") root.toggleActive();
        }
    }

    Timer {
        interval: 1000
        running: root.visible && root.active
        repeat: true
        onTriggered: {
            const left = root.endTimeMs > 0
                ? Math.max(0, Math.ceil((root.endTimeMs - Date.now()) / 1000))
                : Math.max(0, root.leftSecs - 1);
            if (left > 0) {
                root.leftSecs = left;
                ShellState.timerRemainingSecs = left;
            } else {
                root.leftSecs = 0;
                root.endTimeMs = 0;
                root.active = false;
                root.persistState(true);
                Notify.status("Quick timer finished!");
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            Text {
                readonly property int m: Math.floor(root.leftSecs / 60)
                readonly property int s: root.leftSecs % 60
                text: String(m).padStart(2, "0") + ":" + String(s).padStart(2, "0")
                color: root.active ? Theme.primary : Theme.foreground
                font.family: Theme.fontFamily; font.pixelSize: 26; font.bold: true
            }
            Item { Layout.fillWidth: true }
            Rectangle {
                visible: root.leftSecs > 0
                width: 58; height: 26; radius: 4
                color: root.active ? Theme.alpha(Theme.warning, 0.22) : Theme.alpha(Theme.primary, 0.22)
                border.width: 1; border.color: root.active ? Theme.warning : Theme.primary
                Text { anchors.centerIn: parent; text: root.active ? "Pause" : "Resume"; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.toggleActive() }
            }
            Rectangle {
                visible: root.leftSecs > 0
                width: 26; height: 26; radius: 4
                color: clrM.containsMouse ? Theme.alpha(Theme.error, 0.22) : "transparent"
                border.width: 1; border.color: clrM.containsMouse ? Theme.error : Theme.outline_variant
                Text { anchors.centerIn: parent; text: "󰑐"; color: clrM.containsMouse ? Theme.error : Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 12 }
                MouseArea { id: clrM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.clearTimer() }
            }
        }

        Rectangle {
            Layout.fillWidth: true; height: 5; radius: 2; color: Theme.surface_variant
            Rectangle {
                width: root.totalSecs > 0 ? parent.width * (root.leftSecs / root.totalSecs) : 0
                height: parent.height; radius: 2; color: Theme.primary
            }
        }

        GridLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            columns: 3
            columnSpacing: 6
            rowSpacing: 6

            Repeater {
                model: root.presetMins
                delegate: Rectangle {
                    id: pTile
                    required property int modelData
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: 4
                    color: ptM.containsMouse ? Theme.primary : Theme.alpha(Theme.surface_variant, 0.72)
                    border.width: 1; border.color: Theme.outline_variant
                    Text {
                        anchors.centerIn: parent
                        text: pTile.modelData + "m"
                        color: ptM.containsMouse ? Theme.on_primary : Theme.foreground
                        font.family: Theme.fontFamily; font.pixelSize: 11; font.bold: true
                    }
                    MouseArea { id: ptM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.startPreset(pTile.modelData) }
                }
            }
        }
    }
}
