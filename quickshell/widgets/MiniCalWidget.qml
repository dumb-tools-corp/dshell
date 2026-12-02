import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

WidgetFrame {
    id: root

    widgetId: "minical"
    title: "CALENDAR"
    icon: "󰃭"
    minWidth: 236
    minHeight: 210
    maxWidth: 440
    maxHeight: 380
    compactWidth: 268
    compactHeight: 236
    expandedWidth: 332
    expandedHeight: 292

    property date today: new Date()
    property int viewYear: today.getFullYear()
    property int viewMonth: today.getMonth()
    readonly property var weekdays: ["M", "T", "W", "T", "F", "S", "S"]
    readonly property var monthNames: ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

    Timer {
        interval: 60000; running: root.visible; repeat: true
        onTriggered: {
            const d = new Date();
            if (d.getDate() !== root.today.getDate() || d.getMonth() !== root.today.getMonth()) {
                const wasCurrentMonth = (root.viewYear === root.today.getFullYear() && root.viewMonth === root.today.getMonth());
                root.today = d;
                if (wasCurrentMonth) {
                    root.viewYear = d.getFullYear();
                    root.viewMonth = d.getMonth();
                }
            }
        }
    }

    function shiftMonth(delta) {
        const d = new Date(viewYear, viewMonth + delta, 1);
        viewYear = d.getFullYear();
        viewMonth = d.getMonth();
    }

    function cells() {
        const first = new Date(viewYear, viewMonth, 1);
        const startOff = (first.getDay() + 6) % 7; // Mon=0
        const daysInCur = new Date(viewYear, viewMonth + 1, 0).getDate();
        const out = [];
        for (let i = 0; i < startOff; i++) out.push({ d: 0, isToday: false });
        for (let d = 1; d <= daysInCur; d++) {
            const isT = (viewYear === today.getFullYear() && viewMonth === today.getMonth() && d === today.getDate());
            out.push({ d: d, isToday: isT });
        }
        return out;
    }

    readonly property var dayCells: cells()

    headerActions: [
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: "‹"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 15; leftPadding: 4; rightPadding: 4
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.shiftMonth(-1) }
        },
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: root.monthNames[root.viewMonth] + " " + root.viewYear
            color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true
            MouseArea {
                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                onClicked: { root.viewYear = root.today.getFullYear(); root.viewMonth = root.today.getMonth(); }
            }
        },
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: "›"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 15; leftPadding: 4; rightPadding: 4
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.shiftMonth(1) }
        }
    ]

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 10
        spacing: 4

        GridLayout {
            Layout.fillWidth: true
            columns: 7; columnSpacing: 2
            Repeater {
                model: root.weekdays
                delegate: Text {
                    required property string modelData
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    text: modelData
                    color: Theme.outline; font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true
                }
            }
        }

        GridLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            columns: 7; columnSpacing: 2; rowSpacing: 2
            Repeater {
                model: root.dayCells
                delegate: Rectangle {
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: 3
                    color: modelData.isToday ? Theme.primary : "transparent"
                    Text {
                        anchors.centerIn: parent
                        text: parent.modelData.d > 0 ? String(parent.modelData.d) : ""
                        color: parent.modelData.isToday ? Theme.on_primary : Theme.foreground
                        font.family: Theme.fontFamily; font.pixelSize: root.expanded ? 11 : 10; font.bold: parent.modelData.isToday
                    }
                }
            }
        }
    }
}
