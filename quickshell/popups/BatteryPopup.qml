import QtQuick
import Quickshell
import ".."
import "./panels"

// Bar Battery popup: fixed-height Wayland layer shell with GPU-animated PopupSurface.
PopupBase {
    id: root

    popupName: "battery"
    implicitWidth: 382
    implicitHeight: 640

    mask: Region {
        item: surfaceCard
    }

    PopupSurface {
        id: surfaceCard
        animProgress: root.animProgress
        surfaceHeight: Math.min(640, Math.max(160, panel.implicitHeight + 32))
        animateHeight: root.open && root._animShown
        clip: true

        Flickable {
            anchors.fill: parent
            anchors.margins: 16
            contentWidth: width
            contentHeight: panel.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            interactive: contentHeight > height

            BatteryPanel {
                id: panel
                width: parent.width
                active: root.open
            }
        }
    }
}
