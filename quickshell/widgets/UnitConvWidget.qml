import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

WidgetFrame {
    id: root
    widgetId: "unitconv"
    title: "UNIT CONVERTER"
    icon: "󰑡"
    minWidth: 230; minHeight: 152; maxWidth: 440; maxHeight: 320
    compactWidth: 280; compactHeight: 176; expandedWidth: 364; expandedHeight: 252

    property int modeIdx: 0 // 0=Temp, 1=Dist, 2=Weight, 3=Data
    property real val: 22

    readonly property var modes: [
        { name: "Temp",   uA: "°C",  uB: "°F",  step: 1,   def: 22 },
        { name: "Dist",   uA: "km",  uB: "mi",  step: 5,   def: 10 },
        { name: "Mass",   uA: "kg",  uB: "lb",  step: 1,   def: 70 },
        { name: "Data",   uA: "GB",  uB: "GiB", step: 16,  def: 64 }
    ]
    readonly property var cur: modes[modeIdx]
    readonly property real converted: {
        if (modeIdx === 0) return val * 9.0 / 5.0 + 32.0;
        if (modeIdx === 1) return val * 0.621371;
        if (modeIdx === 2) return val * 2.20462;
        return val * 0.931323;
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        RowLayout {
            Layout.fillWidth: true; spacing: 4
            Repeater {
                model: root.modes
                delegate: Rectangle {
                    id: tBtn
                    required property var modelData
                    required property int index
                    readonly property bool sel: root.modeIdx === index
                    Layout.fillWidth: true; height: 22; radius: 4
                    color: sel ? Theme.primary : Theme.alpha(Theme.surface_variant, 0.7)
                    Text { anchors.centerIn: parent; text: tBtn.modelData.name; color: tBtn.sel ? Theme.on_primary : Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: tBtn.sel }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { root.modeIdx = tBtn.index; root.val = tBtn.modelData.def; } }
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true; Layout.fillHeight: true; radius: 6
            color: Theme.alpha(Theme.surface_variant, 0.6); border.width: 1; border.color: Theme.outline_variant
            RowLayout {
                anchors.fill: parent; anchors.margins: 10; spacing: 8
                Column {
                    Layout.fillWidth: true
                    Text { text: root.val.toFixed(1) + " " + root.cur.uA; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 16; font.bold: true }
                    Text { text: "INPUT"; color: Theme.outline; font.family: Theme.fontFamily; font.pixelSize: 8 }
                }
                Text { text: "→"; color: Theme.primary; font.family: Theme.fontFamily; font.pixelSize: 16; font.bold: true }
                Column {
                    Layout.fillWidth: true
                    Text { anchors.right: parent.right; text: root.converted.toFixed(1) + " " + root.cur.uB; color: Theme.primary; font.family: Theme.fontFamily; font.pixelSize: 16; font.bold: true }
                    Text { anchors.right: parent.right; text: "RESULT"; color: Theme.outline; font.family: Theme.fontFamily; font.pixelSize: 8 }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true; spacing: 6
            Repeater {
                model: [-10, -1, 1, 10]
                delegate: Rectangle {
                    id: nB
                    required property int modelData
                    readonly property real d: modelData * root.cur.step
                    Layout.fillWidth: true; height: 24; radius: 4
                    color: nM.containsMouse ? Theme.primary : Theme.alpha(Theme.surface_variant, 0.7)
                    border.width: 1; border.color: Theme.outline_variant
                    Text { anchors.centerIn: parent; text: (nB.d > 0 ? "+" : "") + nB.d; color: nM.containsMouse ? Theme.on_primary : Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true }
                    MouseArea { id: nM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.val += nB.d }
                }
            }
        }
    }
}
