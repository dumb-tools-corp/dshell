import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import ".."

// Sleek bottom-right Color Picker (Eyedropper) result popover.
// Displays the picked swatch, click-to-copy #HEX / rgb() / oklch() values,
// recent swatches history, and a 1-click "Pick Again" trigger.
PanelWindow {
    id: colorWin

    property var targetScreen: null
    property var pickedColor: ({ hex: "#FFFFFF", rgb: "rgb(255, 255, 255)", oklch: "oklch(100% 0 0)" })
    property var recentColors: []

    signal copyRequested(string value, string label)
    signal selectSwatch(var entry)
    signal pickAgainRequested()
    signal dismissed()
    signal hoverChanged(bool hovered)

    screen: targetScreen || (Quickshell.screens.length > 0 ? Quickshell.screens[0] : null)
    anchors { bottom: true; right: true }
    margins.bottom: 18
    margins.right: 18
    implicitWidth: 308
    implicitHeight: col.implicitHeight + 22
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-color-toast"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    HoverHandler {
        onHoveredChanged: colorWin.hoverChanged(hovered)
    }

    Rectangle {
        id: card
        anchors.fill: parent
        radius: Theme.popupRadius
        color: Theme.alpha(Theme.surface, 0.96)
        border.width: Theme.popupBorderWidth
        border.color: Theme.popupBorderColor

        ColumnLayout {
            id: col
            anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
            anchors.margins: 11
            spacing: 8

            // Header
            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                Text {
                    text: "󰈊 Color Picked"
                    color: Theme.foreground
                    font.family: Theme.fontFamily; font.pixelSize: 11; font.bold: true
                    Layout.fillWidth: true
                }
                Rectangle {
                    implicitWidth: paRow.implicitWidth + 10
                    height: 22
                    radius: Config.cornerRadius
                    color: paM.containsMouse ? Theme.primary : Theme.surface_variant
                    border.width: 1; border.color: Theme.outline_variant
                    Row {
                        id: paRow; anchors.centerIn: parent; spacing: 4
                        Text { text: "󰈊"; font.family: Theme.fontFamily; font.pixelSize: 10; color: paM.containsMouse ? Theme.on_primary : Theme.foreground }
                        Text { text: "Pick"; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true; color: paM.containsMouse ? Theme.on_primary : Theme.foreground }
                    }
                    MouseArea {
                        id: paM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: colorWin.pickAgainRequested()
                    }
                }
                Rectangle {
                    width: 22; height: 22; radius: Config.cornerRadius
                    color: clM.containsMouse ? Theme.surface_variant : "transparent"
                    Text { anchors.centerIn: parent; text: "󰅖"; font.family: Theme.fontFamily; font.pixelSize: 11; color: Theme.on_surface_variant }
                    MouseArea { id: clM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: colorWin.dismissed() }
                }
            }

            // Large swatch + format rows
            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                Rectangle {
                    Layout.preferredWidth: 56
                    Layout.preferredHeight: 82
                    radius: Config.cornerRadius
                    color: String(colorWin.pickedColor.hex || "#888888")
                    border.width: 1
                    border.color: Theme.outline
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4

                    Repeater {
                        model: [
                            { tag: "HEX",   val: String(colorWin.pickedColor.hex || "") },
                            { tag: "RGB",   val: String(colorWin.pickedColor.rgb || "") },
                            { tag: "OKLCH", val: String(colorWin.pickedColor.oklch || "") }
                        ]
                        delegate: Rectangle {
                            id: fmtRow
                            required property var modelData
                            Layout.fillWidth: true
                            height: 24
                            radius: Config.cornerRadius
                            color: fM.containsMouse ? Theme.alpha(Theme.primary, 0.20) : Theme.alpha(Theme.surface_variant, 0.72)
                            border.width: 1
                            border.color: fM.containsMouse ? Theme.primary : Theme.outline_variant

                            RowLayout {
                                anchors.fill: parent; anchors.leftMargin: 7; anchors.rightMargin: 7; spacing: 6
                                Text {
                                    text: fmtRow.modelData.tag
                                    color: Theme.on_surface_variant
                                    font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true
                                    Layout.preferredWidth: 36
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: fmtRow.modelData.val
                                    elide: Text.ElideRight
                                    color: Theme.foreground
                                    font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true
                                }
                                Text {
                                    text: "󰆏"
                                    color: fM.containsMouse ? Theme.primary : Theme.outline
                                    font.family: Theme.fontFamily; font.pixelSize: 10
                                }
                            }

                            MouseArea {
                                id: fM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: colorWin.copyRequested(fmtRow.modelData.val, fmtRow.modelData.tag)
                            }
                        }
                    }
                }
            }

            // Recent swatches strip
            ColumnLayout {
                visible: colorWin.recentColors && colorWin.recentColors.length > 0
                Layout.fillWidth: true
                spacing: 4

                Text {
                    text: "RECENT SWATCHES"
                    color: Theme.on_surface_variant
                    font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true
                }

                Row {
                    spacing: 5
                    Repeater {
                        model: colorWin.recentColors ? colorWin.recentColors.slice(0, 10) : []
                        delegate: Rectangle {
                            id: sw
                            required property var modelData
                            readonly property bool active: String(modelData.hex || "") === String(colorWin.pickedColor.hex || "")
                            width: 22; height: 22; radius: Config.cornerRadius
                            color: String(modelData.hex || "#888888")
                            border.width: active ? 2 : 1
                            border.color: active ? Theme.primary : Theme.outline
                            MouseArea {
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    colorWin.selectSwatch(sw.modelData);
                                    colorWin.copyRequested(String(sw.modelData.hex || ""), "HEX");
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
