import QtQuick
import ".."
import "./panels"

// Bar Network popup: thin window shell composing the shared WifiPanel (Wired, VPN/Tailscale, Wi-Fi).
PopupBase {
    id: root

    popupName: "wifi"
    implicitWidth: 368
    implicitHeight: Math.min(620, panel.implicitHeight + 28)
    escapeCloses: !panel.hasPrompt

    PopupSurface {
        animProgress: root.animProgress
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
