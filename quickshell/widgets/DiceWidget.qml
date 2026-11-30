import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

WidgetFrame {
    id: root

    widgetId: "dice"
    title: "DICE & COIN"
    icon: "󰇊"
    minWidth: 225
    minHeight: 138
    maxWidth: 460
    maxHeight: 320
    compactWidth: 272
    compactHeight: 154
    expandedWidth: 356
    expandedHeight: 244

    property string lastRoll: "Ready"
    property string lastDie: ""
    property var history: []

    readonly property var dice: [
        { label: "Coin", sides: 2 },
        { label: "d4",   sides: 4 },
        { label: "d6",   sides: 6 },
        { label: "d8",   sides: 8 },
        { label: "d12",  sides: 12 },
        { label: "d20",  sides: 20 },
        { label: "d100", sides: 100 }
    ]

    function roll(d) {
        const val = d.sides === 2
            ? (Math.random() < 0.5 ? "Heads" : "Tails")
            : String(1 + Math.floor(Math.random() * d.sides));
        lastDie = d.label;
        lastRoll = val;
        const h = history.slice();
        h.unshift(d.label + " → " + val);
        history = h.slice(0, 8);
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            Text {
                text: root.lastRoll
                color: Theme.primary
                font.family: Theme.fontFamily; font.pixelSize: 28; font.bold: true
            }
            Item { Layout.fillWidth: true }
            Text {
                text: root.lastDie.length > 0 ? ("Last: " + root.lastDie) : "Pick a die"
                color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 10
            }
        }

        Flow {
            Layout.fillWidth: true
            spacing: 5
            Repeater {
                model: root.dice
                delegate: Rectangle {
                    required property var modelData
                    width: dLbl.implicitWidth + 14
                    height: 24; radius: 3
                    color: dM.containsMouse ? Theme.primary : Theme.alpha(Theme.surface_variant, 0.75)
                    border.width: 1; border.color: dM.containsMouse ? Theme.primary : Theme.outline_variant
                    Text { id: dLbl; anchors.centerIn: parent; text: parent.modelData.label; color: dM.containsMouse ? Theme.on_primary : Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true }
                    MouseArea { id: dM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.roll(parent.modelData) }
                }
            }
        }

        Text {
            visible: (root.expanded || root.isTall) && root.history.length > 0
            Layout.fillWidth: true
            text: root.history.join("  ·  ")
            wrapMode: Text.Wrap
            color: Theme.outline; font.family: Theme.fontFamily; font.pixelSize: 9
        }
    }
}
