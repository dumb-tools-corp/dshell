import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import ".."

WidgetFrame {
    id: root

    widgetId: "services"
    title: "SERVICES"
    icon: "󰒋"
    minWidth: 230
    minHeight: 156
    maxWidth: 460
    maxHeight: 380
    compactWidth: 284
    compactHeight: 184
    expandedWidth: 364
    expandedHeight: 296

    readonly property var units: [
        { name: "dsearch-daemon", user: true },
        { name: "dsearch-serve",  user: true },
        { name: "pipewire",       user: true },
        { name: "NetworkManager", user: false },
        { name: "bluetooth",      user: false }
    ]
    property var statuses: ({})

    function refresh() {
        if (!visible || srvProc.running) return;
        const script =
            "for u in dsearch-daemon dsearch-serve pipewire; do printf '%s|%s\\n' \"$u\" \"$(systemctl --user is-active \"$u\" 2>/dev/null || echo inactive)\"; done; " +
            "for u in NetworkManager bluetooth; do printf '%s|%s\\n' \"$u\" \"$(systemctl is-active \"$u\" 2>/dev/null || echo inactive)\"; done";
        srvProc.command = ["sh", "-c", script];
        srvProc.running = true;
    }

    Process {
        id: srvProc
        stdout: StdioCollector {
            onStreamFinished: {
                const map = {};
                const lines = text.trim().split("\n");
                for (let i = 0; i < lines.length; i++) {
                    const p = lines[i].split("|");
                    if (p.length >= 2) map[p[0]] = p[1].trim();
                }
                root.statuses = map;
            }
        }
    }

    Timer { interval: 15000; running: root.visible; repeat: true; onTriggered: root.refresh() }
    Component.onCompleted: refresh()

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 10
        spacing: 5

        Repeater {
            model: root.units
            delegate: Rectangle {
                id: sRow
                required property var modelData
                readonly property string st: String(root.statuses[modelData.name] || "…")
                readonly property bool ok: st === "active"
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 3
                color: Theme.alpha(Theme.surface_variant, 0.58)
                border.width: 1; border.color: Theme.alpha(Theme.outline_variant, 0.7)

                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8; spacing: 8
                    Rectangle { width: 7; height: 7; radius: 3.5; color: sRow.ok ? Theme.success : Theme.error }
                    Text { Layout.fillWidth: true; text: sRow.modelData.name; elide: Text.ElideRight; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10 }
                    Text { text: sRow.st; color: sRow.ok ? Theme.success : Theme.outline; font.family: Theme.fontFamily; font.pixelSize: 9 }
                    Text {
                        visible: sRow.modelData.user
                        text: "󰑐"
                        color: rstM.containsMouse ? Theme.primary : Theme.outline
                        font.family: Theme.fontFamily; font.pixelSize: 11
                        MouseArea {
                            id: rstM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                Quickshell.execDetached(["systemctl", "--user", "restart", sRow.modelData.name]);
                                Notify.status("Restarting " + sRow.modelData.name);
                            }
                        }
                    }
                }
            }
        }
    }
}
