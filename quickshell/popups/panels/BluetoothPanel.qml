import QtQuick
import QtQuick.Layouts
import Quickshell
import "../.."
import ".."

// Reusable Bluetooth panel shared by BluetoothPopup (bar), SettingsPopup (Control Center),
// and SettingsCenter: separates Paired vs. Nearby devices with Pair/Forget actions and
// headset audio profile switching (A2DP Hi-Fi vs. HFP Mic).
ColumnLayout {
    id: root

    property bool showBack: false
    property bool active: false
    signal backClicked()

    property string confirmForgetAddr: ""

    spacing: 12

    Timer {
        id: forgetConfirmTimer
        interval: 3200
        repeat: false
        onTriggered: root.confirmForgetAddr = ""
    }

    onActiveChanged: {
        if (active) {
            root.confirmForgetAddr = "";
            BluetoothPower.refreshAudioProfiles();
        } else if (BluetoothPower.discovering) {
            BluetoothPower.setDiscovering(false);
        }
    }
    Component.onCompleted: if (active) BluetoothPower.refreshAudioProfiles()
    Component.onDestruction: {
        if (BluetoothPower.discovering) BluetoothPower.setDiscovering(false);
    }

    PanelHeader {
        showBack: root.showBack
        glyph: "󰂯"
        title: "Bluetooth"
        subtitle: BluetoothPower.hasConnectedDevice ? BluetoothPower.subtitle : ""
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
        subtitle: BluetoothPower.adapter ? "Turn it on to manage or pair devices" : ""
    }

    ColumnLayout {
        Layout.fillWidth: true
        visible: BluetoothPower.enabled
        spacing: 10

        // ---- Connected Headset Audio Profile Switcher (A2DP vs. HFP) ----
        Rectangle {
            visible: BluetoothPower.hasConnectedDevice && BluetoothPower.audioProfiles.length >= 2
            Layout.fillWidth: true
            implicitHeight: profCol.implicitHeight + 16
            radius: Config.cornerRadius
            color: Theme.surface_variant
            border.width: 1
            border.color: Theme.alpha(Theme.primary, 0.35)

            ColumnLayout {
                id: profCol
                anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                anchors.margins: 8
                spacing: 6

                SectionLabel {
                    title: "AUDIO PROFILE"
                    detail: BluetoothPower.connectedDevice ? (BluetoothPower.connectedDevice.name || "") : ""
                }

                Flow {
                    Layout.fillWidth: true
                    spacing: 4

                    Repeater {
                        model: BluetoothPower.audioProfiles
                        delegate: Rectangle {
                            id: profChip
                            required property var modelData
                            width: profLbl.implicitWidth + 14
                            height: 24
                            radius: Config.cornerRadius
                            color: modelData.active ? Theme.primary : (pfM.containsMouse ? Theme.surface : "transparent")
                            border.width: 1
                            border.color: modelData.active ? Theme.primary : Theme.outline_variant

                            Text {
                                id: profLbl
                                anchors.centerIn: parent
                                text: profChip.modelData.label
                                font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: profChip.modelData.active
                                color: profChip.modelData.active ? Theme.on_primary : Theme.foreground
                            }

                            MouseArea {
                                id: pfM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: BluetoothPower.setAudioProfile(profChip.modelData.name)
                            }
                        }
                    }
                }
            }
        }

        // ---- PAIRED DEVICES ----
        SectionLabel {
            visible: BluetoothPower.pairedDevices.length > 0
            title: "PAIRED DEVICES"
            detail: BluetoothPower.pairedDevices.length + " saved"
        }

        ColumnLayout {
            visible: BluetoothPower.pairedDevices.length > 0
            Layout.fillWidth: true
            spacing: 4

            Repeater {
                model: BluetoothPower.pairedDevices
                delegate: Rectangle {
                    id: devRow
                    required property var modelData
                    readonly property var dev: modelData
                    readonly property bool isBusy: !!dev && BluetoothPower.busyAddress === dev.address
                    readonly property bool armedForget: !!dev && root.confirmForgetAddr === dev.address

                    Layout.fillWidth: true
                    implicitHeight: 50
                    radius: Config.cornerRadius
                    color: dev && dev.connected
                           ? Theme.alpha(Theme.primary, 0.10)
                           : (devMouse.containsMouse ? Theme.surface_variant : "transparent")
                    border.color: dev && dev.connected ? Theme.alpha(Theme.primary, 0.4) : Theme.outline_variant
                    border.width: 1

                    MouseArea {
                        id: devMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.NoButton
                        z: 0
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 8
                        spacing: 8
                        z: 1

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
                                font.pixelSize: Theme.fontSizeSmall
                                font.bold: !!devRow.dev && devRow.dev.connected
                                color: Theme.foreground
                            }

                            Text {
                                Layout.fillWidth: true
                                text: {
                                    if (!devRow.dev) return "";
                                    if (devRow.isBusy) return "Working…";
                                    if (devRow.armedForget) return "Click Forget again to remove";
                                    if (devRow.dev.connected) {
                                        return devRow.dev.batteryAvailable
                                               ? ("Connected · " + Math.round(devRow.dev.battery * 100) + "%")
                                               : "Connected";
                                    }
                                    return "Paired · " + devRow.dev.address;
                                }
                                elide: Text.ElideRight
                                font.family: Theme.fontFamily
                                font.pixelSize: 10
                                color: devRow.armedForget ? Theme.error
                                     : ((devRow.dev && devRow.dev.connected) ? Theme.primary : Theme.outline)
                            }
                        }

                        // Connect / Disconnect button
                        Rectangle {
                            implicitWidth: 74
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

                        // Forget / Remove device button (2-click safety confirm)
                        Rectangle {
                            implicitWidth: devRow.armedForget ? 50 : 24
                            implicitHeight: 24
                            radius: Config.cornerRadius
                            color: devRow.armedForget ? Theme.error
                                 : (fgMouse.containsMouse ? Theme.alpha(Theme.error, 0.18) : "transparent")
                            border.width: 1
                            border.color: devRow.armedForget ? Theme.error : Theme.outline_variant

                            Text {
                                anchors.centerIn: parent
                                text: devRow.armedForget ? "Forget" : "󰆴"
                                font.family: Theme.fontFamily
                                font.pixelSize: devRow.armedForget ? 9 : 12
                                font.bold: devRow.armedForget
                                color: devRow.armedForget ? Theme.on_primary
                                     : (fgMouse.containsMouse ? Theme.error : Theme.on_surface_variant)
                            }

                            MouseArea {
                                id: fgMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (!devRow.dev) return;
                                    if (devRow.armedForget) {
                                        root.confirmForgetAddr = "";
                                        forgetConfirmTimer.stop();
                                        BluetoothPower.forgetDevice(devRow.dev);
                                    } else {
                                        root.confirmForgetAddr = String(devRow.dev.address || "");
                                        forgetConfirmTimer.restart();
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // ---- NEARBY / UNPAIRED DEVICES ----
        SectionLabel {
            visible: BluetoothPower.discovering || BluetoothPower.nearbyDevices.length > 0
            title: "NEARBY DEVICES"
            detail: BluetoothPower.discovering ? "Scanning…" : (BluetoothPower.nearbyDevices.length + " found")
            detailColor: BluetoothPower.discovering ? Theme.primary : Theme.outline
        }

        ColumnLayout {
            visible: BluetoothPower.nearbyDevices.length > 0
            Layout.fillWidth: true
            spacing: 4

            Repeater {
                model: BluetoothPower.nearbyDevices.slice(0, 8)
                delegate: Rectangle {
                    id: nearRow
                    required property var modelData
                    readonly property var dev: modelData
                    readonly property bool isBusy: !!dev && BluetoothPower.busyAddress === dev.address

                    Layout.fillWidth: true
                    implicitHeight: 46
                    radius: Config.cornerRadius
                    color: nearMouse.containsMouse ? Theme.surface_variant : "transparent"
                    border.width: 1
                    border.color: Theme.outline_variant

                    MouseArea {
                        id: nearMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.NoButton
                        z: 0
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 8
                        spacing: 8
                        z: 1

                        Text {
                            Layout.preferredWidth: 20
                            horizontalAlignment: Text.AlignHCenter
                            text: "󰂰"
                            font.family: Theme.fontFamily; font.pixelSize: 14
                            color: Theme.outline
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1
                            Text {
                                Layout.fillWidth: true
                                text: nearRow.dev ? (nearRow.dev.name || nearRow.dev.address) : ""
                                elide: Text.ElideRight
                                font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall
                                color: Theme.foreground
                            }
                            Text {
                                Layout.fillWidth: true
                                text: nearRow.isBusy ? "Pairing…" : (nearRow.dev ? nearRow.dev.address : "")
                                elide: Text.ElideRight
                                font.family: Theme.fontFamily; font.pixelSize: 10
                                color: Theme.outline
                            }
                        }

                        Rectangle {
                            implicitWidth: 56; implicitHeight: 24; radius: Config.cornerRadius
                            color: pairM.containsMouse ? Theme.primary : Theme.surface
                            border.width: 1; border.color: pairM.containsMouse ? Theme.primary : Theme.outline_variant
                            Text {
                                anchors.centerIn: parent
                                text: nearRow.isBusy ? "…" : "Pair"
                                font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true
                                color: pairM.containsMouse ? Theme.on_primary : Theme.foreground
                            }
                            MouseArea {
                                id: pairM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: if (nearRow.dev) BluetoothPower.pairDevice(nearRow.dev)
                            }
                        }
                    }
                }
            }
        }

        Text {
            Layout.fillWidth: true
            visible: BluetoothPower.pairedDevices.length === 0 && BluetoothPower.nearbyDevices.length === 0
            horizontalAlignment: Text.AlignHCenter
            text: BluetoothPower.discovering
                  ? "Scanning for nearby Bluetooth devices…"
                  : "No devices yet. Press scan to discover nearby devices."
            wrapMode: Text.WordWrap
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            color: Theme.on_surface_variant
        }
    }
}
