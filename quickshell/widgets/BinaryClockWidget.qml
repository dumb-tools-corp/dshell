import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

WidgetFrame {
    id: root
    widgetId: "binaryclock"
    title: "BINARY CLOCK"
    icon: "󰨊"
    minWidth: 220; minHeight: 144; maxWidth: 420; maxHeight: 300
    compactWidth: 264; compactHeight: 168; expandedWidth: 340; expandedHeight: 228

    property date now: new Date()
    readonly property var digits: [
        Math.floor(now.getHours() / 10), now.getHours() % 10,
        Math.floor(now.getMinutes() / 10), now.getMinutes() % 10,
        Math.floor(now.getSeconds() / 10), now.getSeconds() % 10
    ]

    Timer { interval: 1000; running: root.visible && !ShellState.screenLocked; repeat: true; onTriggered: root.now = new Date() }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 8

            Repeater {
                model: 6
                delegate: ColumnLayout {
                    id: bCol
                    required property int index
                    readonly property int val: root.digits[index]
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 5

                    Repeater {
                        model: [3, 2, 1, 0]
                        delegate: Rectangle {
                            required property int modelData
                            readonly property bool lit: ((bCol.val >> modelData) & 1) === 1
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            radius: 4
                            color: lit ? (bCol.index < 2 ? Theme.primary : (bCol.index < 4 ? Theme.color6 : Theme.secondary))
                                       : Theme.alpha(Theme.surface_variant, 0.55)
                            border.width: 1
                            border.color: lit ? "transparent" : Theme.outline_variant
                        }
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Text { text: "H H · M M · S S"; color: Theme.outline; font.family: Theme.fontFamily; font.pixelSize: 9 }
            Item { Layout.fillWidth: true }
            Text { text: Qt.formatTime(root.now, "HH:mm:ss"); color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 11; font.bold: true }
        }
    }
}
