import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

WidgetFrame {
    id: root
    widgetId: "metronome"
    title: "METRONOME"
    icon: "󰝚"
    minWidth: 220; minHeight: 142; maxWidth: 420; maxHeight: 300
    compactWidth: 268; compactHeight: 164; expandedWidth: 344; expandedHeight: 232

    readonly property var cfg: {
        const d = Config.desktopWidgetData && Config.desktopWidgetData["metronome_cfg"];
        return (d && typeof d === "object") ? d : ({ bpm: 100, beats: "4" });
    }
    readonly property int bpm: Math.max(40, Math.min(220, parseInt(cfg.bpm) || 100))
    readonly property int beatsPerBar: Math.max(2, Math.min(8, parseInt(cfg.beats) || 4))
    property bool active: false
    property int beat: 0
    property double lastTapMs: 0

    function setBpm(next) {
        const clamped = Math.max(40, Math.min(220, Math.round(next)));
        const cur = Object.assign({ bpm: 100, beats: "4" }, cfg);
        cur.bpm = clamped;
        Config.setWidgetData("metronome_cfg", cur);
    }

    function tapTempo() {
        const now = Date.now();
        if (lastTapMs > 0 && (now - lastTapMs) < 2000 && (now - lastTapMs) > 220) {
            setBpm(60000 / (now - lastTapMs));
        }
        lastTapMs = now;
    }

    Timer {
        interval: Math.max(250, Math.round(60000 / root.bpm))
        running: root.visible && root.active
        repeat: true
        onTriggered: root.beat = (root.beat + 1) % root.beatsPerBar
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            Text { text: root.bpm + " BPM"; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 20; font.bold: true }
            Item { Layout.fillWidth: true }
            Rectangle {
                width: 24; height: 24; radius: 4; color: mM.containsMouse ? Theme.surface_variant : "transparent"; border.width: 1; border.color: Theme.outline_variant
                Text { anchors.centerIn: parent; text: "-"; color: Theme.foreground; font.bold: true }
                MouseArea { id: mM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.setBpm(root.bpm - 5) }
            }
            Rectangle {
                width: 24; height: 24; radius: 4; color: pM.containsMouse ? Theme.surface_variant : "transparent"; border.width: 1; border.color: Theme.outline_variant
                Text { anchors.centerIn: parent; text: "+"; color: Theme.foreground; font.bold: true }
                MouseArea { id: pM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.setBpm(root.bpm + 5) }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 8

            Repeater {
                model: root.beatsPerBar
                delegate: Rectangle {
                    required property int index
                    readonly property bool lit: root.active && root.beat === index
                    Layout.fillWidth: true
                    Layout.preferredHeight: 28
                    radius: 14
                    color: lit ? (index === 0 ? Theme.primary : Theme.secondary) : Theme.alpha(Theme.surface_variant, 0.7)
                    border.width: 1; border.color: lit ? "transparent" : Theme.outline_variant
                    Behavior on color { ColorAnimation { duration: 70 } }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true; spacing: 6
            Rectangle {
                Layout.fillWidth: true; height: 26; radius: 4
                color: root.active ? Theme.alpha(Theme.error, 0.22) : Theme.alpha(Theme.primary, 0.22)
                border.width: 1; border.color: root.active ? Theme.error : Theme.primary
                Text { anchors.centerIn: parent; text: root.active ? "Stop" : "Start"; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { root.active = !root.active; root.beat = 0; } }
            }
            Rectangle {
                Layout.fillWidth: true; height: 26; radius: 4
                color: tapM.containsMouse ? Theme.surface_variant : "transparent"
                border.width: 1; border.color: Theme.outline_variant
                Text { anchors.centerIn: parent; text: "Tap Tempo"; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10 }
                MouseArea { id: tapM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.tapTempo() }
            }
        }
    }
}
