import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

WidgetFrame {
    id: root
    widgetId: "focusscore"
    title: "DEEP WORK"
    icon: "󰄬"
    minWidth: 230; minHeight: 156; maxWidth: 460; maxHeight: 340
    compactWidth: 286; compactHeight: 184; expandedWidth: 376; expandedHeight: 274

    readonly property int dailyGoal: {
        const d = Config.desktopWidgetData && Config.desktopWidgetData["focusscore_cfg"];
        return Math.max(15, parseInt(d && d.dailyGoal) || 120);
    }

    property date currentDate: new Date()
    property bool running: false
    property int sessionSecs: 0
    property var logMap: {
        const saved = Config.getWidgetData("focusscore_log", null);
        return (saved && typeof saved === "object") ? saved : ({});
    }

    function dayKey(offsetDays) {
        const d = new Date(root.currentDate.getTime() + offsetDays * 86400000);
        return Qt.formatDate(d, "yyyy-MM-dd");
    }

    Timer {
        interval: 60000; running: root.visible; repeat: true
        onTriggered: {
            const d = new Date();
            if (d.getDate() !== root.currentDate.getDate() || d.getMonth() !== root.currentDate.getMonth()) root.currentDate = d;
        }
    }

    function addMinute() {
        const k = dayKey(0);
        const next = Object.assign({}, logMap);
        next[k] = (Number(next[k]) || 0) + 1;
        logMap = next;
        Config.setWidgetData("focusscore_log", next);
    }

    readonly property int todayMins: Number(logMap[dayKey(0)]) || 0

    Timer {
        interval: 1000
        running: root.visible && root.running
        repeat: true
        onTriggered: {
            root.sessionSecs++;
            if (root.sessionSecs % 60 === 0) root.addMinute();
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            Column {
                Text {
                    text: root.todayMins + "m / " + root.dailyGoal + "m"
                    color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 15; font.bold: true
                }
                Text {
                    text: root.running ? ("Session: " + Math.floor(root.sessionSecs / 60) + "m " + (root.sessionSecs % 60) + "s") : "Today's deep work"
                    color: root.running ? Theme.primary : Theme.on_surface_variant
                    font.family: Theme.fontFamily; font.pixelSize: 9
                }
            }
            Item { Layout.fillWidth: true }
            Rectangle {
                width: 68; height: 28; radius: 4
                color: root.running ? Theme.alpha(Theme.error, 0.22) : Theme.alpha(Theme.primary, 0.22)
                border.width: 1; border.color: root.running ? Theme.error : Theme.primary
                Text { anchors.centerIn: parent; text: root.running ? "Pause" : "Focus"; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.running = !root.running }
            }
        }

        // 7-day bar chart
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 6

            Repeater {
                model: [-6, -5, -4, -3, -2, -1, 0]
                delegate: ColumnLayout {
                    id: barCol
                    required property int modelData
                    readonly property int mins: Number(root.logMap[root.dayKey(modelData)]) || 0
                    readonly property real ratio: Math.min(1, mins / root.dailyGoal)
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 3

                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Rectangle {
                            anchors.fill: parent; radius: 3; color: Theme.alpha(Theme.surface_variant, 0.55)
                            Rectangle {
                                anchors.bottom: parent.bottom; anchors.left: parent.left; anchors.right: parent.right
                                height: Math.max(3, parent.height * barCol.ratio)
                                radius: 3
                                color: barCol.modelData === 0 ? Theme.primary : Theme.alpha(Theme.primary, 0.55)
                            }
                        }
                    }

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: Qt.formatDate(new Date(root.currentDate.getTime() + barCol.modelData * 86400000), "ddd").slice(0, 2)
                        color: barCol.modelData === 0 ? Theme.primary : Theme.outline
                        font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: barCol.modelData === 0
                    }
                }
            }
        }
    }
}
