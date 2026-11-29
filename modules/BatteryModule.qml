import QtQuick
import Quickshell
import ".."

Rectangle {
    id: root

    property var parentBar: null
    property string popupName: "battery"

    readonly property bool isHovered: hoverHandler.hovered && (!parentBar || parentBar.pointerInsideBar)
    readonly property bool isActive: !!parentBar && parentBar.activePopup === popupName

    height: Theme.barHeight
    width: Theme.moduleWidth
    color: (isHovered || isActive)
           ? Theme.alpha(Theme.foreground, 0.08) : "transparent"
    radius: Theme.moduleRadius

    Text {
        id: batIcon
        anchors.centerIn: parent
        text: Battery.icon
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSize
        font.bold: true
        color: Battery.color
    }

    HoverHandler {
        id: hoverHandler
        cursorShape: Qt.PointingHandCursor
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: false

        onClicked: {
            if (root.parentBar) {
                root.parentBar.activePopup = (root.parentBar.activePopup === root.popupName ? "" : root.popupName);
            }
        }
    }
}
