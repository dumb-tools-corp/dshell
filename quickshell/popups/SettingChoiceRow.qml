import QtQuick
import QtQuick.Layouts
import ".."

// Settings segmented choice row with title, optional subtitle, and pill chips.
RowLayout {
    id: root

    property string title: ""
    property string subtitle: ""
    property var choices: []        // [{ label, value }]
    property var currentValue
    signal picked(var val)

    Layout.fillWidth: true
    spacing: 10

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 2

        Text {
            Layout.fillWidth: true
            text: root.title
            elide: Text.ElideRight
            color: Theme.foreground
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            font.bold: true
        }

        Text {
            visible: root.subtitle.length > 0
            Layout.fillWidth: true
            text: root.subtitle
            elide: Text.ElideRight
            color: Theme.on_surface_variant
            font.family: Theme.fontFamily
            font.pixelSize: 10
        }
    }

    Row {
        spacing: 4

        Repeater {
            model: root.choices
            delegate: Rectangle {
                id: chip
                required property var modelData
                readonly property bool sel: String(root.currentValue) === String(modelData.value)

                width: Math.max(38, lbl.implicitWidth + 14)
                height: 26
                radius: Config.cornerRadius
                activeFocusOnTab: true
                color: sel ? Theme.primary : ((chipM.containsMouse || activeFocus) ? Theme.surface_variant : Theme.surface)
                border.width: activeFocus ? 2 : 1
                border.color: (sel || activeFocus) ? Theme.primary : Theme.outline_variant

                Keys.onReturnPressed: root.picked(chip.modelData.value)
                Keys.onSpacePressed: root.picked(chip.modelData.value)

                Text {
                    id: lbl
                    anchors.centerIn: parent
                    text: chip.modelData.label
                    color: chip.sel ? Theme.on_primary : Theme.foreground
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    font.bold: chip.sel
                }

                MouseArea {
                    id: chipM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.picked(chip.modelData.value)
                }
            }
        }
    }
}
