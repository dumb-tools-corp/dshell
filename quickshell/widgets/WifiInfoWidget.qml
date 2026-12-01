import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

// Desktop Network & IP widget driven directly by the event-driven `WifiState` singleton
// (zero polling, supports both Wired Ethernet and Wi-Fi + VPN badge).
WidgetFrame {
    id: root
    widgetId: "wifiinfo"
    title: WifiState.wiredConnected ? "ETHERNET & IP" : "WI-FI & IP"
    icon: WifiState.networkIcon
    minWidth: 220; minHeight: 132; maxWidth: 440; maxHeight: 280
    compactWidth: 276; compactHeight: 148; expandedWidth: 356; expandedHeight: 224

    readonly property string activeIp: WifiState.wiredConnected
        ? (WifiState.wiredIp || "Connected")
        : (WifiState.isConnected ? (WifiState.wifiIp || "Connected") : "Offline")

    readonly property string activeIface: WifiState.wiredConnected
        ? (WifiState.wiredInterface || "eth")
        : (WifiState.wifiDev ? WifiState.wifiDev.name : "none")

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            Text {
                Layout.fillWidth: true
                text: WifiState.primaryLabel
                elide: Text.ElideRight
                color: WifiState.hasInternet ? Theme.primary : Theme.on_surface_variant
                font.family: Theme.fontFamily; font.pixelSize: 15; font.bold: true
            }
            Text {
                visible: WifiState.wiredConnected ? (WifiState.wiredSpeed.length > 0) : WifiState.isConnected
                text: WifiState.wiredConnected
                      ? WifiState.wiredSpeed
                      : (Math.round(WifiState.signalStrength * 100) + "%")
                color: Theme.success; font.family: Theme.fontFamily; font.pixelSize: 11; font.bold: true
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Text { text: "Interface"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 10 }
            Item { Layout.fillWidth: true }
            Text {
                text: root.activeIface + (WifiState.anyVpnActive ? " · VPN" : "")
                color: WifiState.anyVpnActive ? Theme.success : Theme.foreground
                font.family: Theme.fontFamily; font.pixelSize: 10
            }
        }

        Rectangle {
            Layout.fillWidth: true; height: 28; radius: Config.cornerRadius
            color: cpM.containsMouse ? Theme.alpha(Theme.primary, 0.2) : Theme.alpha(Theme.surface_variant, 0.65)
            border.width: 1; border.color: Theme.outline_variant
            RowLayout {
                anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8
                Text { text: "IP"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true }
                Text {
                    Layout.fillWidth: true; horizontalAlignment: Text.AlignRight
                    text: root.activeIp
                    color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true
                }
            }
            MouseArea {
                id: cpM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                onClicked: {
                    if (root.activeIp !== "Offline" && root.activeIp !== "Connected") {
                        Quickshell.execDetached(["wl-copy", root.activeIp]);
                        Notify.status("Copied IP: " + root.activeIp);
                    }
                }
            }
        }
    }
}
