import QtQuick
import Quickshell
import ".."
import "./panels"

// Bar Network popup: fixed-height Wayland layer shell with GPU-animated PopupSurface
// so live Wi-Fi scans and password prompts glide smoothly with zero resize jitter.
PopupBase {
    id: root

    popupName: "wifi"
    implicitWidth: 368
    implicitHeight: 620
    escapeCloses: !panel.hasPrompt

    mask: Region {
        item: surfaceCard
    }

    PopupSurface {
        id: surfaceCard
        animProgress: root.animProgress
        surfaceHeight: Math.min(620, Math.max(120, panel.implicitHeight + 28))
        animateHeight: root.open && root._animShown && !panel.qrAnimating
        clip: true

        Flickable {
            anchors.fill: parent
            anchors.margins: 14
            contentWidth: width
            contentHeight: panel.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            interactive: contentHeight > height

            WifiPanel {
                id: panel
                width: parent.width
                active: root.open
            }
        }
    }
}
