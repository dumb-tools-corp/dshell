import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

WidgetFrame {
    id: root
    widgetId: "baseconv"
    title: "BIT & BASE CALC"
    icon: "󰘦"
    minWidth: 245; minHeight: 152; maxWidth: 460; maxHeight: 320
    compactWidth: 296; compactHeight: 174; expandedWidth: 384; expandedHeight: 248

    property int val: 42

    function toggleBit(bitIdx) {
        val = (val ^ (1 << bitIdx)) & 255;
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        // 8-bit interactive toggle strip
        RowLayout {
            Layout.fillWidth: true
            spacing: 4
            Repeater {
                model: [7, 6, 5, 4, 3, 2, 1, 0]
                delegate: Rectangle {
                    id: bitCell
                    required property int modelData
                    readonly property bool on: ((root.val >> modelData) & 1) === 1
                    Layout.fillWidth: true; height: 36; radius: 4
                    color: on ? Theme.primary : Theme.alpha(Theme.surface_variant, 0.7)
                    border.width: 1; border.color: on ? Theme.primary : Theme.outline_variant
                    Column {
                        anchors.centerIn: parent
                        Text { anchors.horizontalCenter: parent.horizontalCenter; text: bitCell.on ? "1" : "0"; color: bitCell.on ? Theme.on_primary : Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 13; font.bold: true }
                        Text { anchors.horizontalCenter: parent.horizontalCenter; text: String(1 << bitCell.modelData); color: bitCell.on ? Theme.alpha(Theme.on_primary, 0.8) : Theme.outline; font.family: Theme.fontFamily; font.pixelSize: 7 }
                    }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.toggleBit(bitCell.modelData) }
                }
            }
        }

        GridLayout {
            Layout.fillWidth: true
            columns: 2
            columnSpacing: 6
            rowSpacing: 5

            Repeater {
                model: [
                    { k: "DEC", v: String(root.val) },
                    { k: "HEX", v: "0x" + root.val.toString(16).toUpperCase().padStart(2, "0") },
                    { k: "OCT", v: "0o" + root.val.toString(8).padStart(3, "0") },
                    { k: "BIN", v: root.val.toString(2).padStart(8, "0") }
                ]
                delegate: Rectangle {
                    id: baseBox
                    required property var modelData
                    Layout.fillWidth: true; height: 28; radius: 4
                    color: bM.containsMouse ? Theme.alpha(Theme.primary, 0.16) : Theme.alpha(Theme.surface_variant, 0.58)
                    border.width: 1; border.color: Theme.outline_variant
                    RowLayout {
                        anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8
                        Text { text: baseBox.modelData.k; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true }
                        Item { Layout.fillWidth: true }
                        Text { text: baseBox.modelData.v; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 11; font.bold: true }
                    }
                    MouseArea {
                        id: bM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: { Quickshell.execDetached(["wl-copy", baseBox.modelData.v]); Notify.status("Copied " + baseBox.modelData.v); }
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true; spacing: 6
            Repeater {
                model: [{ l: "<<", fn: "shl" }, { l: ">>", fn: "shr" }, { l: "~INV", fn: "inv" }, { l: "CLR", fn: "clr" }]
                delegate: Rectangle {
                    id: opB
                    required property var modelData
                    Layout.fillWidth: true; height: 22; radius: 3
                    color: opM.containsMouse ? Theme.surface_variant : "transparent"; border.width: 1; border.color: Theme.outline_variant
                    Text { anchors.centerIn: parent; text: opB.modelData.l; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true }
                    MouseArea {
                        id: opM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (opB.modelData.fn === "shl") root.val = (root.val << 1) & 255;
                            else if (opB.modelData.fn === "shr") root.val = (root.val >> 1) & 255;
                            else if (opB.modelData.fn === "inv") root.val = (~root.val) & 255;
                            else root.val = 0;
                        }
                    }
                }
            }
        }
    }
}
