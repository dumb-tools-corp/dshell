import QtQuick
import ".."
import "./panels"

// Bar Bluetooth popup: thin window shell composing the shared BluetoothPanel.
PopupBase {
    id: root

    popupName: "bluetooth"
    implicitWidth: 356
    implicitHeight: Math.min(540, panel.implicitHeight + 28)

    PopupSurface {
        animProgress: root.animProgress

        BluetoothPanel {
            id: panel
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 14
            active: root.open
        }
    }
}
