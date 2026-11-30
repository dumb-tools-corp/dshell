import QtQuick
import QtQuick.Layouts
import Quickshell
import "../.."
import ".."

// Reusable Bluetooth panel shared by BluetoothPopup (bar) and SettingsPopup (Control Center).
ColumnLayout {
    id: root

    property bool showBack: false
    property bool active: false
    signal backClicked()

    spacing: 12

    // Stop radio discovery whenever the panel closes or is destroyed.
    onActiveChanged: {
        if (!active && BluetoothPower.discovering) BluetoothPower.setDiscovering(false);
    }
    Component.onDestruction: {
        if (BluetoothPower.discovering) BluetoothPower.setDiscovering(false);
    }

    ScriptModel {
        id: devModel
        values: BluetoothPower.devices
    }

    PanelHeader {
        showBack: root.showBack
        glyph: "󰂯"
        title: "Bluetooth"
        onBackClicked: root.backClicked()

        IconButton {
            visible: BluetoothPower.enabled
            glyph: "󰑐"
            active: BluetoothPower.discovering
            onClicked: BluetoothPower.toggleDiscovery()
        }

        ToggleSwitch {
            checked: BluetoothPower.enabled
            interactive: !!BluetoothPower.adapter
            onToggled: BluetoothPower.toggle()
        }
    }

    Divider {}

    EmptyState {
        visible: !BluetoothPower.enabled
        glyph: "󰂲"
        title: BluetoothPower.adapter ? "Bluetooth is off" : "No Bluetooth adapter found"
        subtitle: BluetoothPower.adapter ? "Turn it on to see your devices" : ""
    }

    ColumnLayout {
        Layout.fillWidth: true
        visible: BluetoothPower.enabled
        spacing: 8

        SectionLabel {
            title: "DEVICES"
            detail: BluetoothPower.discovering ? "Scanning…" : (BluetoothPower.devices.length + " known")
            detailColor: BluetoothPower.discovering ? Theme.primary : Theme.outline
        }

        ListView {
            id: devList
            Layout.fillWidth: true
            Layout.preferredHeight: Math.max(48, Math.min(240, contentHeight))
            clip: true
            spacing: 4
            model: devModel
            boundsBehavior: Flickable.StopAtBounds
            interactive: contentHeight > height

            delegate: Rectangle {
                id: devRow
                required property var modelData
                readonly property var dev: modelData

                width: ListView.view.width - (devList.interactive ? 6 : 0)
                height: 48
                radius: Config.cornerRadius
                color: dev && dev.connected
                       ? Theme.alpha(Theme.primary, 0.10)
                       : (devMouse.containsMouse ? Theme.surface_variant : "transparent")
                border.color: dev && dev.connected ? Theme.alpha(Theme.primary, 0.4) : "transparent"
                border.width: 1

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    spacing: 10

                    Text {
                        Layout.preferredWidth: 20
                        horizontalAlignment: Text.AlignHCenter
                        text: (devRow.dev && devRow.dev.connected) ? "󰂱" : ""
                        font.family: Theme.fontFamily
                        font.pixelSize: 15
                        color: (devRow.dev && devRow.dev.connected) ? Theme.primary : Theme.color7
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2

                        Text {
                            Layout.fillWidth: true
                            text: devRow.dev ? (devRow.dev.name || devRow.dev.address) : ""
                            elide: Text.ElideRight
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall + 1
                            font.bold: !!devRow.dev && devRow.dev.connected
                            color: Theme.foreground
                        }

                        Text {
                            Layout.fillWidth: true
                            text: {
                                if (!devRow.dev) return "";
                                if (devRow.dev.connected) {
                                    return devRow.dev.batteryAvailable
                                           ? ("Connected · " + Math.round(devRow.dev.battery * 100) + "%")
                                           : "Connected";
                                }
                                return devRow.dev.paired ? ("Paired · " + devRow.dev.address) : devRow.dev.address;
                            }
                            elide: Text.ElideRight
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            color: (devRow.dev && devRow.dev.connected) ? Theme.primary : Theme.outline
                        }
                    }

                    Rectangle {
                        implicitWidth: 78
                        implicitHeight: 24
                        radius: Config.cornerRadius
                        color: btnMouse.containsMouse
                               ? ((devRow.dev && devRow.dev.connected) ? Theme.error : Theme.primary)
                               : Theme.surface
                        border.color: Theme.outline_variant
                        border.width: 1

                        Text {
                            anchors.centerIn: parent
                            text: (devRow.dev && devRow.dev.connected) ? "Disconnect" : "Connect"
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.bold: true
                            color: btnMouse.containsMouse
                                   ? Theme.on_primary
                                   : ((devRow.dev && devRow.dev.connected) ? Theme.error : Theme.foreground)
                        }

                        MouseArea {
                            id: btnMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (!devRow.dev) return;
                                if (devRow.dev.connected) devRow.dev.disconnect();
                                else devRow.dev.connect();
                            }
                        }
                    }
                }

                MouseArea {
                    id: devMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.NoButton
                }
            }
        }

        Text {
            Layout.fillWidth: true
            visible: BluetoothPower.devices.length === 0
            horizontalAlignment: Text.AlignHCenter
            text: "No devices yet. Press scan to look for nearby ones."
            wrapMode: Text.WordWrap
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            color: Theme.on_surface_variant
        }
    }
}
