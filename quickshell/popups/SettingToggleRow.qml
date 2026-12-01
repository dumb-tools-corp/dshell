import QtQuick
import QtQuick.Layouts
import ".."

// Settings toggle row with title, optional helper subtitle, and right-aligned ToggleSwitch.
RowLayout {
    id: root

    property string title: ""
    property string subtitle: ""
    property bool checked: false
    signal toggled()

    Layout.fillWidth: true
    spacing: 12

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

    ToggleSwitch {
        checked: root.checked
        onToggled: root.toggled()
    }
}
