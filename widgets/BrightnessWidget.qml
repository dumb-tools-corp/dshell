import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import ".."

WidgetFrame {
    id: root

    widgetId: "brightness"
    title: "DISPLAY"
    icon: "󰃠"
    minWidth: 225
    minHeight: 126
    maxWidth: 460
    maxHeight: 260
    compactWidth: 272
    compactHeight: 142
    expandedWidth: 348
    expandedHeight: 210

    property int pct: 70
    property bool caffeineOn: false

    function refresh() {
        if (!visible || brProc.running) return;
        brProc.running = true;
    }

    function setBrightness(p) {
        const clamped = Math.max(5, Math.min(100, Math.round(p)));
        pct = clamped;
        Quickshell.execDetached(["brightnessctl", "set", clamped + "%"]);
    }

    function toggleCaffeine() {
        caffeineOn = !caffeineOn;
        Quickshell.execDetached([Config.homeDir + "/.config/hypr/scripts/caffeine.sh", "toggle"]);
    }

    Process {
        id: brProc
        command: ["sh", "-c", "brightnessctl -m 2>/dev/null | cut -d, -f4 | tr -d '%'; [ -f /tmp/caffeine_on ] && echo 1 || echo 0"]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.trim().split("\n");
                if (lines[0]) {
                    const v = parseInt(lines[0]);
                    if (!isNaN(v)) root.pct = v;
                }
                root.caffeineOn = (lines[1] || "").trim() === "1";
            }
        }
    }

    Timer { interval: 10000; running: root.visible; repeat: true; onTriggered: root.refresh() }
    Component.onCompleted: refresh()

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        RowLayout {
            Layout.fillWidth: true; spacing: 8
            Text { text: "󰃠"; color: Theme.warning; font.family: Theme.fontFamily; font.pixelSize: 18 }
            Text { text: "Brightness " + root.pct + "%"; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true }
            Item { Layout.fillWidth: true }
            Rectangle {
                width: cafT.implicitWidth + 12; height: 22; radius: 3
                color: root.caffeineOn ? Theme.alpha(Theme.primary, 0.25) : Theme.surface_variant
                border.width: 1; border.color: root.caffeineOn ? Theme.primary : Theme.outline_variant
                Text { id: cafT; anchors.centerIn: parent; text: root.caffeineOn ? "󰅶 Awake" : "󰛊 Sleep"; color: root.caffeineOn ? Theme.primary : Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 9 }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.toggleCaffeine() }
            }
        }

        Rectangle {
            id: bTrack
            Layout.fillWidth: true; height: 10; radius: 5; color: Theme.surface_variant
            Rectangle {
                width: parent.width * (root.pct / 100.0)
                height: parent.height; radius: 5; color: Theme.warning
            }
            MouseArea {
                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                onPressed: (m) => root.setBrightness((m.x / bTrack.width) * 100)
                onPositionChanged: (m) => { if (pressed) root.setBrightness((m.x / bTrack.width) * 100); }
            }
        }

        RowLayout {
            Layout.fillWidth: true; spacing: 6
            Repeater {
                model: [25, 50, 75, 100]
                delegate: Rectangle {
                    required property int modelData
                    Layout.fillWidth: true; height: 24; radius: 3
                    color: bM.containsMouse ? Theme.alpha(Theme.warning, 0.22) : Theme.alpha(Theme.surface_variant, 0.65)
                    border.width: 1; border.color: Theme.outline_variant
                    Text { anchors.centerIn: parent; text: parent.modelData + "%"; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10 }
                    MouseArea { id: bM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.setBrightness(parent.modelData) }
                }
            }
        }
    }
}
