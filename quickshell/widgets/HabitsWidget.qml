import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

WidgetFrame {
    id: root

    widgetId: "habits"
    title: "HABITS"
    icon: "󰔚"
    minWidth: 235
    minHeight: 156
    maxWidth: 500
    maxHeight: 380
    compactWidth: 292
    compactHeight: 186
    expandedWidth: 390
    expandedHeight: 280

    readonly property var habitNames: {
        const saved = Config.desktopWidgetData && Config.desktopWidgetData["habits_names"];
        if (Array.isArray(saved) && saved.length > 0) return saved;
        return ["Hydrate", "Deep Work", "Read", "Exercise", "Stretch"];
    }
    property date currentDate: new Date()
    property var log: {
        const saved = Config.getWidgetData("habits", null);
        return (saved && typeof saved === "object") ? saved : ({});
    }

    function dayKey(offsetDays) {
        const d = new Date(root.currentDate.getTime() + offsetDays * 86400000);
        return d.getFullYear() + "-" + String(d.getMonth() + 1).padStart(2, "0") + "-" + String(d.getDate()).padStart(2, "0");
    }

    Timer {
        interval: 60000; running: root.visible; repeat: true
        onTriggered: {
            const d = new Date();
            if (d.getDate() !== root.currentDate.getDate() || d.getMonth() !== root.currentDate.getMonth()) root.currentDate = d;
        }
    }

    function isChecked(habit, key) {
        return !!(log[habit] && log[habit][key]);
    }

    function toggleToday(habit) {
        const k = dayKey(0);
        const next = Object.assign({}, log);
        const row = Object.assign({}, next[habit] || {});
        row[k] = !row[k];
        next[habit] = row;
        log = next;
        Config.setWidgetData("habits", next);
    }

    function streak(habit) {
        let s = 0;
        for (let i = 0; i < 30; i++) {
            if (isChecked(habit, dayKey(-i))) s++;
            else break;
        }
        return s;
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 10
        spacing: 6

        Repeater {
            model: root.habitNames
            delegate: Rectangle {
                id: hRow
                required property string modelData
                readonly property bool todayDone: root.isChecked(modelData, root.dayKey(0))
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 3
                color: todayDone ? Theme.alpha(Theme.success, 0.14) : Theme.alpha(Theme.surface_variant, 0.55)
                border.width: 1
                border.color: todayDone ? Theme.alpha(Theme.success, 0.55) : Theme.outline_variant

                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8; spacing: 8

                    Text {
                        text: hRow.todayDone ? "󰄲" : "󰄱"
                        color: hRow.todayDone ? Theme.success : Theme.on_surface_variant
                        font.family: Theme.fontFamily; font.pixelSize: 14
                    }

                    Text {
                        Layout.fillWidth: true
                        text: hRow.modelData
                        color: Theme.foreground
                        font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall
                        elide: Text.ElideRight
                    }

                    // Last 7 days dot trail
                    Row {
                        visible: root.contentWidth >= 245
                        spacing: 3
                        Repeater {
                            model: [-6, -5, -4, -3, -2, -1, 0]
                            delegate: Rectangle {
                                required property int modelData
                                readonly property bool hit: root.isChecked(hRow.modelData, root.dayKey(modelData))
                                width: 7; height: 7; radius: 3.5
                                color: hit ? Theme.success : Theme.outline_variant
                            }
                        }
                    }

                    Text {
                        visible: root.expanded || root.isWide
                        text: root.streak(hRow.modelData) + "d"
                        color: Theme.primary
                        font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.toggleToday(hRow.modelData)
                }
            }
        }
    }
}
