import QtQuick
import Quickshell
import ".."
import "./panels"

// Bar Bluetooth popup: fixed-height Wayland layer shell with GPU-animated PopupSurface.
PopupBase {
    id: root

    popupName: "bluetooth"
    implicitWidth: 356
    implicitHeight: 540

    mask: Region {
        item: surfaceCard
    }

    PopupSurface {
        id: surfaceCard
        animProgress: root.animProgress
        surfaceHeight: Math.min(540, Math.max(120, panel.implicitHeight + 28))
        animateHeight: root.open && root._animShown
        clip: true

        Flickable {
            anchors.fill: parent
            anchors.margins: 14
            contentWidth: width
            contentHeight: panel.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            interactive: contentHeight > height

            BluetoothPanel {
                id: panel
                width: parent.width
                active: root.open
            }
        }
    }
}
