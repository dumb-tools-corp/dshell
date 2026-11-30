import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Networking
import ".."

WidgetFrame {
    id: root
    widgetId: "wifiinfo"
    title: "WI-FI & IP"
    icon: "󰤨"
    minWidth: 220; minHeight: 132; maxWidth: 440; maxHeight: 280
    compactWidth: 276; compactHeight: 148; expandedWidth: 356; expandedHeight: 224

    property string localIp: "—"
    property string ifaceName: "—"

    readonly property var wifiDev: {
        const list = Networking.devices ? Networking.devices.values : null;
        if (!list) return null;
        for (let i = 0; i < list.length; i++) if (list[i] && list[i].scannerEnabled !== undefined) return list[i];
        return null;
    }
    readonly property var connectedNet: {
        const nets = (wifiDev && wifiDev.networks) ? wifiDev.networks.values : null;
        if (!nets) return null;
        for (let i = 0; i < nets.length; i++) if (nets[i] && nets[i].connected) return nets[i];
        return null;
    }

    Process {
        id: ipProc
        command: ["sh", "-c", "ip -4 route get 1.1.1.1 2>/dev/null | awk '{for(i=1;i<=NF;i++){if($i==\"dev\")d=$(i+1); if($i==\"src\")s=$(i+1)}} END{printf \"%s|%s\\n\", d, s}'"]
        stdout: StdioCollector {
            onStreamFinished: {
                const p = text.trim().split("|");
                root.ifaceName = (p[0] && p[0].length > 0) ? p[0] : "none";
                root.localIp = (p[1] && p[1].length > 0) ? p[1] : "Offline";
            }
        }
    }

    Timer { interval: 15000; running: root.visible; repeat: true; onTriggered: if (!ipProc.running) ipProc.running = true }
    Component.onCompleted: ipProc.running = true

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            Text {
                Layout.fillWidth: true
                text: root.connectedNet ? root.connectedNet.name : (Networking.wifiEnabled ? "Not connected" : "Wi-Fi Off")
                elide: Text.ElideRight
                color: root.connectedNet ? Theme.primary : Theme.on_surface_variant
                font.family: Theme.fontFamily; font.pixelSize: 15; font.bold: true
            }
            Text {
                visible: !!root.connectedNet
                text: Math.round((root.connectedNet ? root.connectedNet.signalStrength : 0) * 100) + "%"
                color: Theme.success; font.family: Theme.fontFamily; font.pixelSize: 11; font.bold: true
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Text { text: "Interface"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 10 }
            Item { Layout.fillWidth: true }
            Text { text: root.ifaceName; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10 }
        }

        Rectangle {
            Layout.fillWidth: true; height: 28; radius: 4
            color: cpM.containsMouse ? Theme.alpha(Theme.primary, 0.2) : Theme.alpha(Theme.surface_variant, 0.65)
            border.width: 1; border.color: Theme.outline_variant
            RowLayout {
                anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8
                Text { text: "IPv4: " + root.localIp; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true }
                Item { Layout.fillWidth: true }
                Text { text: "󰆏 Copy"; color: Theme.primary; font.family: Theme.fontFamily; font.pixelSize: 9 }
            }
            MouseArea {
                id: cpM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                onClicked: { Quickshell.execDetached(["wl-copy", root.localIp]); Notify.status("Copied IP: " + root.localIp); }
            }
        }
    }
}
