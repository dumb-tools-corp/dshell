import QtQuick
import ".."
import "./panels"

// Bar Battery popup: thin window shell composing the shared BatteryPanel.
PopupBase {
    id: root

    popupName: "battery"
    implicitWidth: 382
    implicitHeight: Math.min(640, panel.implicitHeight + 32)

    PopupSurface {
        animProgress: root.animProgress

        BatteryPanel {
            id: panel
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 16
            active: root.open
        }
    }
}
