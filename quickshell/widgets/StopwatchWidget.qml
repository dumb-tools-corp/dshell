import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

WidgetFrame {
    id: root

    widgetId: "stopwatch"
    title: "STOPWATCH"
    icon: "󰔛"
    minWidth: 225
    minHeight: 128
    maxWidth: 440
    maxHeight: 360
    compactWidth: 264
    compactHeight: 142
    expandedWidth: 332
    expandedHeight: 264

    property bool running: false
    property real elapsedMs: 0
    property double lastTick: 0
    property var laps: []
    property int lapCount: 0
    property bool _restored: false

    function persistState(immediate) {
        if (!root._restored) return;
        RuntimeState.set("stopwatch", {
            running: root.running,
            elapsedMs: root.elapsedMs,
            savedAtMs: Date.now(),
            laps: root.laps,
            lapCount: root.lapCount
        }, !!immediate);
    }

    function restoreState() {
        if (!RuntimeState.isLoaded || root._restored) return;
        const saved = RuntimeState.get("stopwatch", null);
        if (saved && typeof saved === "object") {
            let ms = Math.max(0, Number(saved.elapsedMs) || 0);
            const wasRunning = !!saved.running;
            const savedAt = Number(saved.savedAtMs) || 0;
            if (wasRunning && savedAt > 0) {
                ms += Math.max(0, Date.now() - savedAt);
            }
            root.elapsedMs = ms;
            root.laps = Array.isArray(saved.laps) ? saved.laps : [];
            root.lapCount = Math.max(root.laps.length, Number(saved.lapCount) || 0);
            root.lastTick = Date.now();
            root.running = wasRunning;
        }
        root._restored = true;
    }

    function fmt(ms) {
        const total = Math.max(0, Math.floor(ms));
        const m = Math.floor(total / 60000);
        const s = Math.floor((total % 60000) / 1000);
        const d = Math.floor((total % 1000) / 100);
        return String(m).padStart(2, "0") + ":" + String(s).padStart(2, "0") + "." + d;
    }

    function toggle() {
        if (running) {
            const now = Date.now();
            elapsedMs += Math.max(0, now - lastTick);
            running = false;
        } else {
            lastTick = Date.now();
            running = true;
        }
        persistState(true);
    }

    function lap() {
        if (elapsedMs <= 0) return;
        lapCount++;
        const next = laps.slice();
        next.unshift("#" + lapCount + "   " + fmt(elapsedMs));
        laps = next.slice(0, 12);
        persistState(true);
    }

    function reset() {
        running = false;
        elapsedMs = 0;
        laps = [];
        lapCount = 0;
        persistState(true);
    }

    Component.onCompleted: restoreState()
    Component.onDestruction: persistState(true)

    Connections {
        target: RuntimeState
        function onIsLoadedChanged() { if (RuntimeState.isLoaded) root.restoreState(); }
    }

    Timer {
        interval: 100
        running: root.visible && root.running
        repeat: true
        onTriggered: {
            const now = Date.now();
            root.elapsedMs += Math.max(0, now - root.lastTick);
            root.lastTick = now;
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        Text {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            text: root.fmt(root.elapsedMs)
            color: root.running ? Theme.primary : Theme.foreground
            font.family: Theme.fontFamily
            font.pixelSize: root.isCompact ? 26 : 32
            font.bold: true
        }

        RowLayout {
            Layout.fillWidth: true; spacing: 6
            Rectangle {
                Layout.fillWidth: true; height: 28; radius: 4
                color: stM.containsMouse ? Theme.primary : Theme.alpha(Theme.primary, 0.22)
                border.width: 1; border.color: Theme.primary
                Text { anchors.centerIn: parent; text: root.running ? "Pause" : "Start"; color: stM.containsMouse ? Theme.on_primary : Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 11; font.bold: true }
                MouseArea { id: stM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.toggle() }
            }
            Rectangle {
                Layout.fillWidth: true; height: 28; radius: 4
                color: lpM.containsMouse ? Theme.surface_variant : Theme.alpha(Theme.surface_variant, 0.6)
                border.width: 1; border.color: Theme.outline_variant
                Text { anchors.centerIn: parent; text: "Lap"; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 11 }
                MouseArea { id: lpM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.lap() }
            }
            Rectangle {
                width: 34; height: 28; radius: 4
                color: rsM.containsMouse ? Theme.alpha(Theme.error, 0.2) : "transparent"
                border.width: 1; border.color: Theme.outline_variant
                Text { anchors.centerIn: parent; text: "󰑐"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 13 }
                MouseArea { id: rsM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.reset() }
            }
        }

        ListView {
            visible: (root.expanded || root.isTall) && root.laps.length > 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 3
            model: root.laps
            delegate: Text {
                required property string modelData
                text: modelData
                color: Theme.on_surface_variant
                font.family: Theme.fontFamily; font.pixelSize: 10
            }
        }
    }
}
