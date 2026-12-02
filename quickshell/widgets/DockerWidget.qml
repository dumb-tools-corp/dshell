import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import ".."

WidgetFrame {
    id: root
    widgetId: "docker"
    title: "CONTAINERS"
    icon: "󰡨"
    minWidth: 235; minHeight: 150; maxWidth: 480; maxHeight: 380
    compactWidth: 292; compactHeight: 176; expandedWidth: 388; expandedHeight: 286

    property string runtime: ""
    property string statusMessage: "Docker / Podman not found"
    property var containers: []

    function refresh() {
        if (!dProc.running) dProc.running = true;
    }

    Process {
        id: dProc
        command: ["sh", "-c", "if command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1; then rt=docker; elif command -v podman >/dev/null 2>&1; then rt=podman; elif command -v docker >/dev/null 2>&1; then echo 'DAEMON_DOWN'; exit 0; else echo 'NONE'; exit 0; fi; echo \"RT|$rt\"; $rt ps -a --format '{{.ID}}|{{.Names}}|{{.State}}|{{.Status}}' 2>/dev/null | head -n 12"]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.trim().length > 0 ? text.trim().split("\n") : [];
                if (lines.length === 0 || lines[0] === "NONE") {
                    root.runtime = "";
                    root.statusMessage = "Docker / Podman not found";
                    root.containers = [];
                    return;
                }
                if (lines[0] === "DAEMON_DOWN") {
                    root.runtime = "";
                    root.statusMessage = "Docker daemon not running";
                    root.containers = [];
                    return;
                }
                const out = [];
                for (let i = 0; i < lines.length; i++) {
                    if (lines[i].indexOf("RT|") === 0) {
                        root.runtime = lines[i].slice(3).trim();
                        root.statusMessage = "No " + root.runtime + " containers";
                        continue;
                    }
                    const p = lines[i].split("|");
                    if (p.length >= 3) out.push({ id: p[0], name: p[1], state: p[2], status: p[3] || p[2] });
                }
                root.containers = out;
            }
        }
    }

    Timer { id: refreshSoon; interval: 1400; repeat: false; onTriggered: root.refresh() }
    Timer { interval: 10000; running: root.visible && root.isStackTop; repeat: true; onTriggered: root.refresh() }
    Component.onCompleted: refresh()

    headerActions: [
        Rectangle {
            width: 20; height: 20; radius: 3; anchors.verticalCenter: parent.verticalCenter
            color: drM.containsMouse ? Theme.surface_variant : "transparent"
            Text { anchors.centerIn: parent; text: "󰑐"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 11 }
            MouseArea { id: drM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.refresh() }
        }
    ]

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 10
        spacing: 5

        Text {
            visible: root.containers.length === 0
            Layout.fillWidth: true; Layout.fillHeight: true
            horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
            text: root.statusMessage
            color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall
        }

        ListView {
            visible: root.containers.length > 0
            Layout.fillWidth: true; Layout.fillHeight: true
            clip: true; spacing: 4
            model: root.containers
            delegate: Rectangle {
                id: cRow
                required property var modelData
                readonly property bool up: modelData.state === "running"
                width: ListView.view.width; height: 34; radius: 4
                color: Theme.alpha(Theme.surface_variant, 0.55)
                border.width: 1; border.color: up ? Theme.alpha(Theme.success, 0.5) : Theme.outline_variant

                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8; spacing: 8
                    Rectangle { width: 7; height: 7; radius: 3.5; color: cRow.up ? Theme.success : Theme.outline }
                    ColumnLayout {
                        Layout.fillWidth: true; spacing: 0
                        Text { Layout.fillWidth: true; text: cRow.modelData.name; elide: Text.ElideRight; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true }
                        Text { Layout.fillWidth: true; text: cRow.modelData.status; elide: Text.ElideRight; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 8 }
                    }
                    Rectangle {
                        width: 44; height: 20; radius: 3
                        color: actM.containsMouse ? Theme.primary : Theme.surface
                        border.width: 1; border.color: Theme.outline_variant
                        Text { anchors.centerIn: parent; text: cRow.up ? "Stop" : "Start"; color: actM.containsMouse ? Theme.on_primary : Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 9 }
                        MouseArea {
                            id: actM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (!root.runtime) return;
                                Quickshell.execDetached([root.runtime, cRow.up ? "stop" : "start", cRow.modelData.id]);
                                Notify.status((cRow.up ? "Stopping " : "Starting ") + cRow.modelData.name);
                                refreshSoon.restart();
                            }
                        }
                    }
                }
            }
        }
    }
}
