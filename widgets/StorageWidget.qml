import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import ".."

WidgetFrame {
    id: root

    widgetId: "storage"
    title: "STORAGE"
    icon: "󰋊"
    minWidth: 230
    minHeight: 140
    maxWidth: 520
    maxHeight: 420
    compactWidth: 290
    compactHeight: 164
    expandedWidth: 380
    expandedHeight: 286

    property var mounts: []

    readonly property string dfCmd:
        "df -h -x tmpfs -x devtmpfs -x squashfs -x overlay -x efivarfs --output=target,used,size,pcent 2>/dev/null | tail -n +2"

    Process {
        id: dfProc
        command: ["sh", "-c", root.dfCmd]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.trim().split("\n");
                const out = [];
                for (let i = 0; i < lines.length; i++) {
                    const p = lines[i].trim().split(/\s+/);
                    if (p.length >= 4) {
                        const pct = parseInt(p[3].replace("%", "")) || 0;
                        out.push({ mount: p[0], used: p[1], total: p[2], pct: pct });
                    }
                }
                root.mounts = out.slice(0, 6);
            }
        }
    }

    Timer {
        interval: 30000
        running: root.visible
        repeat: true
        onTriggered: if (!dfProc.running) dfProc.running = true
    }
    Component.onCompleted: dfProc.running = true

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        Repeater {
            model: root.mounts.slice(0, (root.expanded || root.isTall) ? 6 : 3)
            delegate: ColumnLayout {
                required property var modelData
                Layout.fillWidth: true
                spacing: 3

                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        Layout.fillWidth: true
                        text: String(parent.parent.modelData.mount)
                        elide: Text.ElideMiddle
                        color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true
                    }
                    Text {
                        text: parent.parent.modelData.used + " / " + parent.parent.modelData.total + " (" + parent.parent.modelData.pct + "%)"
                        color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 10
                    }
                }

                Rectangle {
                    Layout.fillWidth: true; height: 5; radius: 2; color: Theme.surface_variant
                    Rectangle {
                        width: parent.width * Math.min(1, parent.parent.modelData.pct / 100.0)
                        height: parent.height; radius: 2
                        color: parent.parent.modelData.pct >= 90 ? Theme.error : (parent.parent.modelData.pct >= 75 ? Theme.warning : Theme.color6)
                    }
                }
            }
        }

        Item { Layout.fillHeight: true }
    }
}
