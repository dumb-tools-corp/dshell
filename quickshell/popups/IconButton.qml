import QtQuick
import ".."

Rectangle {
    id: root

    property string glyph: ""
    property bool active: false
    signal clicked()

    implicitWidth: 26
    implicitHeight: 26
    radius: Config.cornerRadius
    activeFocusOnTab: true
    color: (mouse.containsMouse || activeFocus) ? Theme.surface_variant : "transparent"
    border.color: activeFocus ? Theme.primary : Theme.outline_variant
    border.width: activeFocus ? 2 : 1

    Keys.onReturnPressed: root.clicked()
    Keys.onSpacePressed: root.clicked()

    Text {
        anchors.centerIn: parent
        text: root.glyph
        font.family: Theme.fontFamily
        font.pixelSize: 14
        color: root.active ? Theme.primary : Theme.foreground
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
