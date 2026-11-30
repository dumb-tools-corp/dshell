import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Bluetooth
import ".."

WidgetFrame {
    id: root
    widgetId: "bluetooth"
    title: "BLUETOOTH"
    icon: "󰂯"
    minWidth: 220; minHeight: 140; maxWidth: 440; maxHeight: 340
    compactWidth: 276; compactHeight: 164; expandedWidth: 356; expandedHeight: 256

    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property bool btOn: !!adapter && adapter.enabled
    readonly property var devices: {
        const src = (adapter && adapter.devices) ? adapter.devices.values : null;
        if (!src) return [];
        const out = [];
        for (let i = 0; i < src.length; i++) if (src[i]) out.push(src[i]);
        out.sort((a, b) => (a.connected === b.connected) ? 0 : (a.connected ? -1 : 1));
        return out;
    }

    headerActions: [
        Rectangle {
            width: 34; height: 18; radius: 9; anchors.verticalCenter: parent.verticalCenter
            color: root.btOn ? Theme.primary : Theme.outline_variant
            Text { anchors.centerIn: parent; text: root.btOn ? "ON" : "OFF"; color: root.btOn ? Theme.on_primary : Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 8; font.bold: true }
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: BluetoothPower.toggle() }
        }
    ]

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 10
        spacing: 6

        Text {
            visible: !root.btOn || root.devices.length === 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            text: !root.btOn ? "Bluetooth is off" : "No paired devices"
            color: Theme.on_surface_variant
            font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall
        }

        ListView {
            visible: root.btOn && root.devices.length > 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 5
            model: root.devices
            delegate: Rectangle {
                id: dRow
                required property var modelData
                width: ListView.view.width
                height: 36; radius: 4
                color: modelData.connected ? Theme.alpha(Theme.primary, 0.16) : Theme.alpha(Theme.surface_variant, 0.55)
                border.width: 1; border.color: modelData.connected ? Theme.primary : Theme.outline_variant

                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8; spacing: 8
                    Text { text: dRow.modelData.connected ? "󰂱" : "󰂯"; color: dRow.modelData.connected ? Theme.primary : Theme.outline; font.family: Theme.fontFamily; font.pixelSize: 13 }
                    Text { Layout.fillWidth: true; text: dRow.modelData.name || dRow.modelData.address; elide: Text.ElideRight; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: dRow.modelData.connected }
                    Text {
                        visible: dRow.modelData.connected && dRow.modelData.batteryAvailable
                        text: Math.round(dRow.modelData.battery * 100) + "%"
                        color: Theme.success; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true
                    }
                }
                MouseArea {
                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                    onClicked: { if (dRow.modelData.connected) dRow.modelData.disconnect(); else dRow.modelData.connect(); }
                }
            }
        }
    }
}
