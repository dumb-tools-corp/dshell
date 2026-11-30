import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

WidgetFrame {
    id: root
    widgetId: "worldday"
    title: "TIMEZONE OVERLAP"
    icon: "󰖈"
    minWidth: 250; minHeight: 150; maxWidth: 480; maxHeight: 340
    compactWidth: 300; compactHeight: 176; expandedWidth: 396; expandedHeight: 260

    property date now: new Date()
    readonly property var cities: [
        { name: "Local",  offset: -now.getTimezoneOffset() / 60 },
        { name: "UTC",    offset: 0 },
        { name: "London", offset: 0 },
        { name: "NY",     offset: -5 },
        { name: "Tokyo",  offset: 9 }
    ]

    function cityHour(offset) {
        let h = (now.getUTCHours() + offset) % 24;
        if (h < 0) h += 24;
        return Math.floor(h);
    }

    Timer { interval: 60000; running: root.visible; repeat: true; onTriggered: root.now = new Date() }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 10
        spacing: 6

        Repeater {
            model: root.cities
            delegate: RowLayout {
                id: tzRow
                required property var modelData
                readonly property int hr: root.cityHour(modelData.offset)
                readonly property bool workHours: hr >= 9 && hr < 17
                Layout.fillWidth: true
                spacing: 6

                Text {
                    Layout.preferredWidth: 46
                    text: tzRow.modelData.name
                    color: tzRow.workHours ? Theme.foreground : Theme.on_surface_variant
                    font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: tzRow.workHours
                }

                // 24-hour visual strip (8 blocks of 3h)
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Repeater {
                        model: 8
                        delegate: Rectangle {
                            required property int index
                            readonly property int blockStart: index * 3
                            readonly property bool isCur: tzRow.hr >= blockStart && tzRow.hr < blockStart + 3
                            readonly property bool isWork: blockStart >= 9 && blockStart < 18
                            Layout.fillWidth: true
                            height: 12; radius: 2
                            color: isCur ? Theme.primary : (isWork ? Theme.alpha(Theme.success, 0.28) : Theme.alpha(Theme.surface_variant, 0.6))
                        }
                    }
                }

                Text {
                    Layout.preferredWidth: 36
                    horizontalAlignment: Text.AlignRight
                    text: String(tzRow.hr).padStart(2, "0") + ":" + String(root.now.getUTCMinutes()).padStart(2, "0")
                    color: tzRow.workHours ? Theme.primary : Theme.outline
                    font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: tzRow.workHours
                }
            }
        }
    }
}
