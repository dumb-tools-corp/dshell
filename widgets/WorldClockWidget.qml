import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

WidgetFrame {
    id: root

    widgetId: "worldclock"
    title: "WORLD CLOCKS"
    icon: "󰥔"
    minWidth: 230
    minHeight: 146
    maxWidth: 480
    maxHeight: 360
    compactWidth: 280
    compactHeight: 168
    expandedWidth: 360
    expandedHeight: 274

    property date now: new Date()
    readonly property var zones: [
        { city: "UTC",       offset: 0 },
        { city: "London",    offset: 0 },
        { city: "New York",  offset: -5 },
        { city: "Tokyo",     offset: 9 },
        { city: "Sydney",    offset: 11 },
        { city: "San Fran",  offset: -8 }
    ]

    function timeAtOffset(d, hrs) {
        const utcMs = d.getTime() + d.getTimezoneOffset() * 60000;
        const t = new Date(utcMs + hrs * 3600000);
        return {
            hm: String(t.getHours()).padStart(2, "0") + ":" + String(t.getMinutes()).padStart(2, "0"),
            isDay: t.getHours() >= 6 && t.getHours() < 19,
            off: (hrs >= 0 ? "+" : "") + hrs
        };
    }

    Timer { interval: 15000; running: root.visible; repeat: true; onTriggered: root.now = new Date() }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 10
        spacing: 5

        Repeater {
            model: root.zones.slice(0, (root.expanded || root.isTall) ? 6 : 3)
            delegate: Rectangle {
                required property var modelData
                readonly property var info: root.timeAtOffset(root.now, modelData.offset)
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 3
                color: Theme.alpha(Theme.surface_variant, 0.58)
                border.width: 1; border.color: Theme.alpha(Theme.outline_variant, 0.7)

                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10; spacing: 8
                    Text {
                        text: parent.parent.info.isDay ? "󰖙" : "󰖔"
                        color: parent.parent.info.isDay ? Theme.warning : Theme.primary
                        font.family: Theme.fontFamily; font.pixelSize: 13
                    }
                    Text {
                        Layout.fillWidth: true
                        text: parent.parent.modelData.city
                        color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall
                    }
                    Text {
                        visible: root.isWide
                        text: "UTC" + parent.parent.info.off
                        color: Theme.outline; font.family: Theme.fontFamily; font.pixelSize: 9
                    }
                    Text {
                        text: parent.parent.info.hm
                        color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSize; font.bold: true
                    }
                }
            }
        }
    }
}
