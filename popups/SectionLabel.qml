import QtQuick
import QtQuick.Layouts
import ".."

// Tracked uppercase section header with optional right-aligned metadata label.
RowLayout {
    id: root

    property string title: ""
    property string detail: ""
    property color detailColor: Theme.outline
    property int maxDetailWidth: 190

    Layout.fillWidth: true
    spacing: 8

    Text {
        text: root.title
        font.family: Theme.fontFamily
        font.pixelSize: 10
        font.bold: true
        font.letterSpacing: 1.2
        color: Theme.on_surface_variant
    }

    Item { Layout.fillWidth: true }

    Text {
        visible: root.detail.length > 0
        text: root.detail
        elide: Text.ElideRight
        Layout.maximumWidth: root.maxDetailWidth
        font.family: Theme.fontFamily
        font.pixelSize: 10
        color: root.detailColor
    }
}
