import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

WidgetFrame {
    id: root
    widgetId: "colormixer"
    title: "COLOR LAB"
    icon: "󰌁"
    minWidth: 235; minHeight: 168; maxWidth: 460; maxHeight: 340
    compactWidth: 284; compactHeight: 196; expandedWidth: 368; expandedHeight: 276

    readonly property var savedRgb: Config.getWidgetData("colormixer", { r: 70, g: 136, b: 223 })
    property int rVal: Math.max(0, Math.min(255, Number(savedRgb && savedRgb.r !== undefined ? savedRgb.r : 70)))
    property int gVal: Math.max(0, Math.min(255, Number(savedRgb && savedRgb.g !== undefined ? savedRgb.g : 136)))
    property int bVal: Math.max(0, Math.min(255, Number(savedRgb && savedRgb.b !== undefined ? savedRgb.b : 223)))

    function persistRgb() {
        Config.setWidgetData("colormixer", { r: root.rVal, g: root.gVal, b: root.bVal, hex: root.hexStr.toUpperCase() });
    }

    readonly property color mixedColor: Qt.rgba(rVal / 255.0, gVal / 255.0, bVal / 255.0, 1.0)
    readonly property string hexStr: "#" + rVal.toString(16).padStart(2, "0") + gVal.toString(16).padStart(2, "0") + bVal.toString(16).padStart(2, "0")
    readonly property real relLum: {
        function lin(c) { const s = c / 255.0; return s <= 0.03928 ? s / 12.92 : Math.pow((s + 0.055) / 1.055, 2.4); }
        return 0.2126 * lin(rVal) + 0.7152 * lin(gVal) + 0.0722 * lin(bVal);
    }
    readonly property real contrastWhite: (1.05) / (relLum + 0.05)
    readonly property real contrastBlack: (relLum + 0.05) / 0.05

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        Rectangle {
            Layout.fillWidth: true
            height: 44; radius: 6
            color: root.mixedColor
            border.width: 1; border.color: Theme.outline_variant

            RowLayout {
                anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10
                Text {
                    text: root.hexStr.toUpperCase()
                    color: root.contrastWhite >= root.contrastBlack ? "#ffffff" : "#000000"
                    font.family: Theme.fontFamily; font.pixelSize: 14; font.bold: true
                }
                Item { Layout.fillWidth: true }
                Text {
                    text: "W " + root.contrastWhite.toFixed(1) + ":1 · B " + root.contrastBlack.toFixed(1) + ":1"
                    color: root.contrastWhite >= root.contrastBlack ? "#ffffff" : "#000000"
                    font.family: Theme.fontFamily; font.pixelSize: 9
                }
            }
            MouseArea {
                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                onClicked: { Quickshell.execDetached(["wl-copy", "--", root.hexStr.toUpperCase()]); Notify.status("Copied " + root.hexStr.toUpperCase()); }
            }
        }

        Repeater {
            model: 3
            delegate: RowLayout {
                id: chRow
                required property int index
                readonly property string chKey: index === 0 ? "R" : (index === 1 ? "G" : "B")
                readonly property color chCol: index === 0 ? Theme.error : (index === 1 ? Theme.success : Theme.primary)
                readonly property int chVal: index === 0 ? root.rVal : (index === 1 ? root.gVal : root.bVal)
                Layout.fillWidth: true
                spacing: 8

                Text { Layout.preferredWidth: 14; text: chRow.chKey; color: chRow.chCol; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true }

                Item {
                    id: slTrack
                    Layout.fillWidth: true; height: 20
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 5; radius: 2; color: Theme.surface_variant
                        Rectangle { width: parent.width * (chRow.chVal / 255.0); height: parent.height; radius: 2; color: chRow.chCol }
                    }
                    Rectangle {
                        width: 10; height: 10; radius: 5
                        anchors.verticalCenter: parent.verticalCenter
                        x: Math.max(0, Math.min(parent.width - width, parent.width * (chRow.chVal / 255.0) - width / 2))
                        color: chRow.chCol
                        border.width: 1; border.color: Theme.foreground
                    }
                    MouseArea {
                        anchors.fill: parent; preventStealing: true; cursorShape: Qt.PointingHandCursor
                        function setAt(px) {
                            const nv = Math.max(0, Math.min(255, Math.round((px / Math.max(1, slTrack.width)) * 255)));
                            if (chRow.index === 0) root.rVal = nv;
                            else if (chRow.index === 1) root.gVal = nv;
                            else root.bVal = nv;
                        }
                        onPressed: (m) => setAt(m.x)
                        onPositionChanged: (m) => { if (pressed) setAt(m.x); }
                        onReleased: root.persistRgb()
                    }
                }

                Text { Layout.preferredWidth: 26; horizontalAlignment: Text.AlignRight; text: String(chRow.chVal); color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 10 }
            }
        }
    }
}
