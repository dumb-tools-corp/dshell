import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

WidgetFrame {
    id: root

    widgetId: "yearprogress"
    title: "PROGRESS"
    icon: "󰃰"
    minWidth: 230
    minHeight: 142
    maxWidth: 460
    maxHeight: 300
    compactWidth: 276
    compactHeight: 158
    expandedWidth: 348
    expandedHeight: 232

    property date now: new Date()

    function metrics(d) {
        const dayPct = ((d.getHours() * 3600 + d.getMinutes() * 60 + d.getSeconds()) / 86400) * 100;
        const dow = (d.getDay() + 6) % 7; // Mon=0
        const weekPct = ((dow + dayPct / 100) / 7) * 100;
        const daysInMonth = new Date(d.getFullYear(), d.getMonth() + 1, 0).getDate();
        const monthPct = (((d.getDate() - 1) + dayPct / 100) / daysInMonth) * 100;
        const yStart = new Date(d.getFullYear(), 0, 1);
        const yEnd = new Date(d.getFullYear() + 1, 0, 1);
        const yearPct = ((d.getTime() - yStart.getTime()) / (yEnd.getTime() - yStart.getTime())) * 100;
        const daysLeft = Math.ceil((yEnd.getTime() - d.getTime()) / 86400000);
        return {
            daysLeft: daysLeft,
            bars: [
                { label: "Day",   pct: dayPct,   col: Theme.primary },
                { label: "Week",  pct: weekPct,  col: Theme.secondary },
                { label: "Month", pct: monthPct, col: Theme.color6 },
                { label: "Year " + d.getFullYear(), pct: yearPct, col: Theme.success }
            ]
        };
    }

    readonly property var m: metrics(now)

    Timer { interval: 60000; running: root.visible; repeat: true; onTriggered: root.now = new Date() }

    headerActions: [
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: root.m.daysLeft + "d left"
            color: Theme.outline; font.family: Theme.fontFamily; font.pixelSize: 9; rightPadding: 4
        }
    ]

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 7

        Repeater {
            model: root.m.bars
            delegate: ColumnLayout {
                required property var modelData
                Layout.fillWidth: true; spacing: 2
                RowLayout {
                    Layout.fillWidth: true
                    Text { text: parent.parent.modelData.label; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall }
                    Item { Layout.fillWidth: true }
                    Text { text: parent.parent.modelData.pct.toFixed(1) + "%"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true }
                }
                Rectangle {
                    Layout.fillWidth: true; height: 5; radius: 2.5; color: Theme.surface_variant
                    Rectangle {
                        width: parent.width * Math.max(0.01, Math.min(1, parent.parent.modelData.pct / 100.0))
                        height: parent.height; radius: 2.5; color: parent.parent.modelData.col
                    }
                }
            }
        }
    }
}
