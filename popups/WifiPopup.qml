import QtQuick
import ".."
import "./panels"

// Bar Wi-Fi popup: thin window shell composing the shared WifiPanel.
PopupBase {
    id: root

    popupName: "wifi"
    implicitWidth: 368
    implicitHeight: Math.min(600, panel.implicitHeight + 28)
    escapeCloses: !panel.hasPrompt

    PopupSurface {
        animProgress: root.animProgress

        WifiPanel {
            id: panel
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 14
            active: root.open
        }
    }
}
