import QtQuick
import ".."

Rectangle {
    id: root

    property bool checked: false
    property bool interactive: true
    signal toggled()

    implicitWidth: 44
    implicitHeight: 22
    radius: Config.cornerRadius
    activeFocusOnTab: root.interactive
    color: checked ? Theme.primary : Theme.outline_variant
    border.color: (checked || activeFocus) ? Theme.primary : Theme.outline
    border.width: activeFocus ? 2 : 1
    opacity: interactive ? 1.0 : 0.45

    Keys.onReturnPressed: if (root.interactive) root.toggled()
    Keys.onSpacePressed: if (root.interactive) root.toggled()

    Behavior on color { ColorAnimation { duration: 120 } }

    Rectangle {
        width: 16
        height: 16
        radius: Config.cornerRadius
        anchors.verticalCenter: parent.verticalCenter
        x: root.checked ? root.width - width - 3 : 3
        color: root.checked ? Theme.on_primary : Theme.on_surface_variant

        Behavior on x { NumberAnimation { duration: 120; easing.type: Easing.InOutQuad } }
    }

    MouseArea {
        anchors.fill: parent
        enabled: root.interactive
        cursorShape: Qt.PointingHandCursor
        onClicked: root.toggled()
    }
}
