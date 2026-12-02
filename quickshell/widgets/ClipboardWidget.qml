import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import ".."

WidgetFrame {
    id: root

    widgetId: "clipboard"
    title: "CLIPBOARD"
    icon: "󰅌"
    minWidth: 235
    minHeight: 150
    maxWidth: 540
    maxHeight: 440
    compactWidth: 296
    compactHeight: 184
    expandedWidth: 396
    expandedHeight: 310

    property var items: []

    function refresh() {
        if (!visible || clipProc.running) return;
        clipProc.running = true;
    }

    function copyEntry(id) {
        Quickshell.execDetached(["sh", "-c", "cliphist decode \"$1\" | wl-copy", "_", id]);
        Notify.status("Copied from clipboard history");
    }

    Process {
        id: clipProc
        command: ["sh", "-c", "cliphist list 2>/dev/null | head -n 12"]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.trim().split("\n").filter(l => l.length > 0);
                root.items = lines.map(l => {
                    const t = l.indexOf("\t");
                    return { id: t > 0 ? l.slice(0, t) : "", text: t > 0 ? l.slice(t + 1) : l };
                });
            }
        }
    }

    Timer { interval: 8000; running: root.visible && !ShellState.screenLocked; repeat: true; onTriggered: root.refresh() }
    Component.onCompleted: refresh()

    headerActions: [
        Rectangle {
            width: 20; height: 20; radius: 3; anchors.verticalCenter: parent.verticalCenter
            color: rM.containsMouse ? Theme.alpha(Theme.primary, 0.2) : "transparent"
            Text { anchors.centerIn: parent; text: "󰑐"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 11 }
            MouseArea { id: rM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.refresh() }
        }
    ]

    ListView {
        anchors.fill: parent
        anchors.margins: 10
        spacing: 5
        clip: true
        model: root.items.slice(0, (root.expanded || root.isTall) ? 10 : 4)
        delegate: Rectangle {
            id: cRow
            required property var modelData
            width: ListView.view.width
            height: 28; radius: 3
            color: cM.containsMouse ? Theme.alpha(Theme.primary, 0.16) : Theme.alpha(Theme.surface_variant, 0.6)
            border.width: 1; border.color: cM.containsMouse ? Theme.primary : Theme.outline_variant
            Text {
                anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8
                verticalAlignment: Text.AlignVCenter
                text: String(cRow.modelData.text || "")
                elide: Text.ElideRight; color: Theme.foreground
                font.family: Theme.fontFamily; font.pixelSize: 10
            }
            MouseArea {
                id: cM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                onClicked: root.copyEntry(cRow.modelData.id)
            }
        }
    }
}
