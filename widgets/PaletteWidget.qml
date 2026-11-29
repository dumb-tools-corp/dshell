import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

WidgetFrame {
    id: root

    widgetId: "palette"
    title: "PALETTE"
    icon: "󰏘"
    minWidth: 230
    minHeight: 136
    maxWidth: 480
    maxHeight: 320
    compactWidth: 286
    compactHeight: 154
    expandedWidth: 380
    expandedHeight: 246

    property string lastCopied: ""

    readonly property var swatches: [
        { name: "Primary",   col: Theme.primary },
        { name: "Secondary", col: Theme.secondary },
        { name: "Success",   col: Theme.success },
        { name: "Warning",   col: Theme.warning },
        { name: "Error",     col: Theme.error },
        { name: "Cyan",      col: Theme.color6 },
        { name: "Surface",   col: Theme.surface },
        { name: "Variant",   col: Theme.surface_variant },
        { name: "Outline",   col: Theme.outline },
        { name: "Text",      col: Theme.foreground }
    ]

    headerActions: [
        Rectangle {
            width: modeT.implicitWidth + 10; height: 18; radius: 3; anchors.verticalCenter: parent.verticalCenter
            color: mM.containsMouse ? Theme.alpha(Theme.primary, 0.2) : Theme.alpha(Theme.surface_variant, 0.7)
            Text { id: modeT; anchors.centerIn: parent; text: Theme.isDark ? "Dark" : "Light"; color: Theme.primary; font.family: Theme.fontFamily; font.pixelSize: 9 }
            MouseArea { id: mM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Theme.toggleMode() }
        }
    ]

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        GridLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            columns: 5
            columnSpacing: 6
            rowSpacing: 6

            Repeater {
                model: root.swatches
                delegate: Rectangle {
                    id: sw
                    required property var modelData
                    readonly property string hex: String(modelData.col).toUpperCase()
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: 4
                    color: modelData.col
                    border.width: 1
                    border.color: swM.containsMouse ? Theme.foreground : Theme.outline_variant

                    Text {
                        visible: root.expanded || root.isTall
                        anchors.bottom: parent.bottom; anchors.horizontalCenter: parent.horizontalCenter; anchors.bottomMargin: 3
                        text: sw.modelData.name.slice(0, 4)
                        color: Theme.foreground
                        style: Text.Outline; styleColor: Theme.background
                        font.family: Theme.fontFamily; font.pixelSize: 8
                    }

                    MouseArea {
                        id: swM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.lastCopied = sw.modelData.name + " " + sw.hex;
                            Quickshell.execDetached(["wl-copy", sw.hex]);
                            Notify.status("Copied " + sw.hex);
                        }
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Text {
                Layout.fillWidth: true
                text: root.lastCopied.length > 0 ? ("Copied: " + root.lastCopied) : "Click any swatch to copy hex"
                elide: Text.ElideRight; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 10
            }
            Text {
                text: "󰸉 Wall"
                color: Theme.primary; font.family: Theme.fontFamily; font.pixelSize: 10
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Quickshell.execDetached(["quickshell", "ipc", "call", "wallpaper", "toggle"]) }
            }
        }
    }
}
