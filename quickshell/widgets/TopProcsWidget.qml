import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import ".."

WidgetFrame {
    id: root
    widgetId: "topprocs"
    title: "PROCESS RADAR"
    icon: "󰨇"
    minWidth: 235; minHeight: 156; maxWidth: 480; maxHeight: 380
    compactWidth: 296; compactHeight: 186; expandedWidth: 388; expandedHeight: 286

    readonly property string sortMode: {
        const d = Config.desktopWidgetData && Config.desktopWidgetData["topprocs_cfg"];
        return (d && d.sortBy === "RAM") ? "RAM" : "CPU";
    }
    onSortModeChanged: refresh()
    property var procs: []

    function refresh() {
        if (psProc.running) return;
        const flag = root.sortMode === "RAM" ? "-%mem" : "-%cpu";
        psProc.command = ["sh", "-c", "ps -eo comm,%cpu,%mem --sort=" + flag + " --no-headers | head -n 8"];
        psProc.running = true;
    }

    Process {
        id: psProc
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.trim().length > 0 ? text.trim().split("\n") : [];
                const out = [];
                for (let i = 0; i < lines.length; i++) {
                    const m = lines[i].trim().match(/^(.+?)\s+([0-9.]+)\s+([0-9.]+)$/);
                    if (m) out.push({ name: m[1].trim(), cpu: m[2], mem: m[3] });
                }
                root.procs = out;
            }
        }
    }

    Timer { interval: 3500; running: root.visible && root.isStackTop; repeat: true; onTriggered: root.refresh() }
    Component.onCompleted: refresh()

    headerActions: [
        Rectangle {
            width: 36; height: 18; radius: 3; anchors.verticalCenter: parent.verticalCenter
            color: Theme.alpha(Theme.primary, 0.2); border.width: 1; border.color: Theme.primary
            Text { anchors.centerIn: parent; text: root.sortMode; color: Theme.primary; font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true }
            MouseArea {
                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                onClicked: {
                    const next = root.sortMode === "CPU" ? "RAM" : "CPU";
                    Config.setWidgetData("topprocs_cfg", { sortBy: next });
                }
            }
        }
    ]

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 10
        spacing: 4

        Repeater {
            model: root.procs.slice(0, (root.expanded || root.isTall) ? 8 : 5)
            delegate: Rectangle {
                id: prRow
                required property var modelData
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 3
                color: Theme.alpha(Theme.surface_variant, 0.5)

                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8; spacing: 8
                    Text { Layout.fillWidth: true; text: prRow.modelData.name; elide: Text.ElideRight; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10 }
                    Text { text: prRow.modelData.cpu + "%"; color: root.sortMode === "CPU" ? Theme.primary : Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: root.sortMode === "CPU" }
                    Text { text: prRow.modelData.mem + "%"; color: root.sortMode === "RAM" ? Theme.secondary : Theme.outline; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: root.sortMode === "RAM" }
                }
            }
        }
    }
}
