import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import ".."

WidgetFrame {
    id: root
    widgetId: "ports"
    title: "LISTENING PORTS"
    icon: "󰛶"
    minWidth: 235; minHeight: 150; maxWidth: 480; maxHeight: 380
    compactWidth: 292; compactHeight: 180; expandedWidth: 388; expandedHeight: 290

    property var entries: []

    Process {
        id: ssProc
        command: ["sh", "-c", "ss -tlnp 2>/dev/null | tail -n +2 | awk '{split($4,a,\":\"); port=a[length(a)]; proc=$6; gsub(/.*\\(\\(\"|\",.*/,\"\",proc); if(port~/^[0-9]+$/) print port\"|\"proc}' | sort -nu | head -n 12"]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.trim().length > 0 ? text.trim().split("\n") : [];
                const out = [];
                for (let i = 0; i < lines.length; i++) {
                    const p = lines[i].split("|");
                    if (p[0]) out.push({ port: p[0], proc: p[1] || "service" });
                }
                root.entries = out;
            }
        }
    }

    Timer { interval: 8000; running: root.visible && root.isStackTop; repeat: true; onTriggered: if (!ssProc.running) ssProc.running = true }
    Component.onCompleted: ssProc.running = true

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 10
        spacing: 5

        Text {
            visible: root.entries.length === 0
            Layout.fillWidth: true; Layout.fillHeight: true
            horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
            text: "No listening TCP ports"
            color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall
        }

        ListView {
            visible: root.entries.length > 0
            Layout.fillWidth: true; Layout.fillHeight: true
            clip: true; spacing: 4
            model: root.entries
            delegate: Rectangle {
                id: pRow
                required property var modelData
                width: ListView.view.width; height: 28; radius: 3
                color: pM.containsMouse ? Theme.alpha(Theme.primary, 0.16) : Theme.alpha(Theme.surface_variant, 0.52)
                border.width: 1; border.color: Theme.outline_variant

                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8; spacing: 8
                    Text { text: ":" + pRow.modelData.port; color: Theme.primary; font.family: Theme.fontFamily; font.pixelSize: 11; font.bold: true }
                    Text { Layout.fillWidth: true; text: pRow.modelData.proc; elide: Text.ElideRight; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10 }
                    Text { text: "󰏌"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 11 }
                }

                MouseArea {
                    id: pM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: Quickshell.execDetached(["xdg-open", "http://127.0.0.1:" + pRow.modelData.port])
                }
            }
        }
    }
}
