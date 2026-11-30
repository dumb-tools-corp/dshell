import QtQuick
import QtQuick.Layouts
import ".."

// Centered empty or disabled-radio placeholder shared by Wi-Fi and Bluetooth panels.
Item {
    id: root

    property string glyph: ""
    property string title: ""
    property string subtitle: ""

    Layout.fillWidth: true
    Layout.preferredHeight: 112

    Column {
        anchors.centerIn: parent
        spacing: 6

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.glyph
            font.family: Theme.fontFamily
            font.pixelSize: 30
            color: Theme.color7
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.title
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSize
            font.bold: true
            color: Theme.color7
        }

        Text {
            visible: root.subtitle.length > 0
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.subtitle
            font.family: Theme.fontFamily
            font.pixelSize: 10
            color: Theme.outline
        }
    }
}
