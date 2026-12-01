import QtQuick
import QtQuick.Layouts
import ".."

// Grouped settings card container shared across Launcher Settings and System Settings.
Rectangle {
    id: root

    default property alias content: innerCol.data
    property string heading: ""
    property string detail: ""

    Layout.fillWidth: true
    implicitHeight: outerCol.implicitHeight + 28
    radius: Config.cornerRadius
    color: Theme.alpha(Theme.surface_variant, 0.50)
    border.width: 1
    border.color: Theme.outline_variant

    ColumnLayout {
        id: outerCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 14
        spacing: 10

        RowLayout {
            visible: root.heading.length > 0
            Layout.fillWidth: true
            spacing: 8

            Text {
                Layout.fillWidth: true
                text: root.heading
                color: Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: 10
                font.bold: true
                font.letterSpacing: 0.8
            }

            Text {
                visible: root.detail.length > 0
                text: root.detail
                color: Theme.outline
                font.family: Theme.fontFamily
                font.pixelSize: 10
            }
        }

        ColumnLayout {
            id: innerCol
            Layout.fillWidth: true
            spacing: 10
        }
    }
}
