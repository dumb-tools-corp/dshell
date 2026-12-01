import QtQuick
import Quickshell
import ".."
import "./panels"

// Bar Audio popup: fixed-height Wayland layer shell with GPU-animated PopupSurface.
PopupBase {
    id: root

    popupName: "volume"
    implicitWidth: 356
    implicitHeight: 620

    mask: Region {
        item: surfaceCard
    }

    PopupSurface {
        id: surfaceCard
        animProgress: root.animProgress
        surfaceHeight: Math.min(620, Math.max(120, panel.implicitHeight + 28))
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

            AudioPanel {
                id: panel
                width: parent.width
                onRequestDismiss: root.dismiss()
            }
        }
    }
}
