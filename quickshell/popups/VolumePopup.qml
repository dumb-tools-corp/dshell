import QtQuick
import ".."
import "./panels"

// Bar Audio popup: thin scrollable window shell composing the shared AudioPanel.
PopupBase {
    id: root

    popupName: "volume"
    implicitWidth: 356
    implicitHeight: Math.min(620, panel.implicitHeight + 28)

    PopupSurface {
        animProgress: root.animProgress

        Flickable {
            anchors.fill: parent
            anchors.margins: 14
            contentWidth: width
            contentHeight: panel.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            AudioPanel {
                id: panel
                width: parent.width
                onRequestDismiss: root.dismiss()
            }
        }
    }
}
