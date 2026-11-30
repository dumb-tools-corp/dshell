import QtQuick
import QtQuick.Layouts
import ".."

// Unified panel header with optional Back navigation (when embedded in SettingsPopup),
// icon, title/subtitle, and a trailing slot for toggles, scan buttons, or status readouts.
RowLayout {
    id: root

    property bool showBack: false
    property string glyph: ""
    property color glyphColor: Theme.primary
    property int glyphSize: 18
    property string title: ""
    property int titleSize: Theme.fontSize
    property string subtitle: ""
    default property alias trailing: trailingRow.data

    signal backClicked()

    Layout.fillWidth: true
    spacing: 10

    IconButton {
        visible: root.showBack
        glyph: "󰅁"
        onClicked: root.backClicked()
    }

    Text {
        visible: root.glyph.length > 0
        text: root.glyph
        font.family: Theme.fontFamily
        font.pixelSize: root.glyphSize
        color: root.glyphColor
        Layout.alignment: Qt.AlignVCenter
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 2

        Text {
            Layout.fillWidth: true
            text: root.title
            elide: Text.ElideRight
            font.family: Theme.fontFamily
            font.pixelSize: root.titleSize
            font.bold: true
            color: Theme.foreground
        }

        Text {
            visible: root.subtitle.length > 0
            Layout.fillWidth: true
            text: root.subtitle
            elide: Text.ElideRight
            font.family: Theme.fontFamily
            font.pixelSize: 10
            font.letterSpacing: 1.4
            color: Theme.on_surface_variant
        }
    }

    RowLayout {
        id: trailingRow
        spacing: 6
        Layout.alignment: Qt.AlignVCenter
    }
}
