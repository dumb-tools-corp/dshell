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

    readonly property var units: {
        const d = Config.desktopWidgetData && Config.desktopWidgetData["services_cfg"];
        const raw = (d && typeof d.units === "string" && d.units.trim().length > 0)
            ? d.units
            : "user:dsearch-daemon, user:dsearch-serve, user:pipewire, NetworkManager, bluetooth";
        return raw.split(",").map(s => s.trim()).filter(s => s.length > 0).slice(0, 10).map(item => {
            if (item.indexOf("user:") === 0) return { name: item.slice(5).trim(), user: true };
            if (item.indexOf("sys:") === 0) return { name: item.slice(4).trim(), user: false };
            return { name: item, user: false };
        }).filter(u => u.name.length > 0);
    }
    onUnitsChanged: refresh()
    property var statuses: ({})

    function refresh() {
        if (!visible || srvProc.running || units.length === 0) return;
        const cmds = [];
        for (let i = 0; i < units.length; i++) {
            const u = units[i];
            const safe = u.name.replace(/[^a-zA-Z0-9@_.:-]/g, "");
            if (!safe) continue;
            const flag = u.user ? "--user " : "";
            cmds.push("st=$(systemctl " + flag + "is-active '" + safe + "' 2>/dev/null | head -n 1); [ -z \"$st\" ] && st='inactive'; printf '%s|%s\\n' '" + safe + "' \"$st\"");
        }
        if (cmds.length === 0) return;
        srvProc.command = ["sh", "-c", cmds.join("; ")];
        srvProc.running = true;
    }

    Process {
        id: srvProc
        stdout: StdioCollector {
            onStreamFinished: {
                const map = {};
                const lines = text.trim().length > 0 ? text.trim().split("\n") : [];
                for (let i = 0; i < lines.length; i++) {
                    const p = lines[i].split("|");
                    if (p.length >= 2) map[p[0]] = p[1].trim();
                }
                root.statuses = map;
            }
        }
    }

    Timer { id: refreshSoon; interval: 1400; repeat: false; onTriggered: root.refresh() }
    Timer { interval: 15000; running: root.visible && root.isStackTop; repeat: true; onTriggered: root.refresh() }
    Component.onCompleted: refresh()

    headerActions: [
        Rectangle {
            width: 20; height: 20; radius: 3; anchors.verticalCenter: parent.verticalCenter
            color: rfM.containsMouse ? Theme.surface_variant : "transparent"
            Text { anchors.centerIn: parent; text: "󰑐"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 11 }
            MouseArea { id: rfM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.refresh() }
        }
    ]

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 10
        spacing: 5

        ListView {
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 4
            model: root.units
            delegate: Rectangle {
                id: sRow
                required property var modelData
                readonly property string st: String(root.statuses[modelData.name] || "…")
                readonly property bool ok: st === "active"
                width: ListView.view.width
                height: Math.max(24, Math.min(30, Math.floor((ListView.view.height - (Math.max(1, root.units.length) - 1) * 4) / Math.max(1, root.units.length))))
                radius: 3
                color: Theme.alpha(Theme.surface_variant, 0.58)
                border.width: 1; border.color: Theme.alpha(Theme.outline_variant, 0.7)

                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8; spacing: 8
                    Rectangle { width: 7; height: 7; radius: 3.5; color: sRow.ok ? Theme.success : (sRow.st === "activating" ? Theme.warning : Theme.error) }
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
                                refreshSoon.restart();
                            }
                        }
                    }
                }
            }
        }
    }
}
