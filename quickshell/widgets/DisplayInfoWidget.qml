import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import ".."

WidgetFrame {
    id: root
    widgetId: "displayinfo"
    title: "DISPLAY SPEC"
    icon: "󰍹"
    minWidth: 225; minHeight: 136; maxWidth: 440; maxHeight: 300
    compactWidth: 276; compactHeight: 156; expandedWidth: 356; expandedHeight: 236

    property string monName: "—"
    property string monRes: "—"
    property string monScale: "—"
    property string monModel: "—"

    Process {
        id: monProc
        command: ["sh", "-c", "hyprctl monitors -j 2>/dev/null | jq -r '.[0] | \"\\(.name)|\\(.width)x\\(.height)@\\(.refreshRate | round)Hz|\\(.scale)|\\(.description)\"'"]
        stdout: StdioCollector {
            onStreamFinished: {
                const p = text.trim().split("|");
                if (p.length >= 4) {
                    root.monName = p[0];
                    root.monRes = p[1];
                    root.monScale = p[2] + "x";
                    root.monModel = p[3];
                }
            }
        }
    }

    Timer { interval: 20000; running: root.visible; repeat: true; onTriggered: if (!monProc.running) monProc.running = true }
    Component.onCompleted: monProc.running = true

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 7

        RowLayout {
            Layout.fillWidth: true
            Text { text: root.monRes; color: Theme.primary; font.family: Theme.fontFamily; font.pixelSize: 16; font.bold: true }
            Item { Layout.fillWidth: true }
            Text { text: root.monName; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true }
        }

        Rectangle { Layout.fillWidth: true; height: 1; color: Theme.outline_variant }

        RowLayout {
            Layout.fillWidth: true
            Text { text: "Scale"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 10 }
            Item { Layout.fillWidth: true }
            Text { text: root.monScale; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true }
        }
        RowLayout {
            Layout.fillWidth: true
            Text { text: "Workspace"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 10 }
            Item { Layout.fillWidth: true }
            Text { text: "WS " + (Hyprland.focusedWorkspace ? Hyprland.focusedWorkspace.id : 1); color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true }
        }
        Text {
            Layout.fillWidth: true
            text: root.monModel
            elide: Text.ElideRight
            color: Theme.outline; font.family: Theme.fontFamily; font.pixelSize: 9
        }
    }
}
