import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

WidgetFrame {
    id: root
    widgetId: "mood"
    title: "MOOD JOURNAL"
    icon: "󰞅"
    minWidth: 230; minHeight: 140; maxWidth: 440; maxHeight: 300
    compactWidth: 280; compactHeight: 162; expandedWidth: 364; expandedHeight: 236

    readonly property var moods: [
        { score: 5, glyph: "󰱫", label: "Great", c: Theme.success },
        { score: 4, glyph: "󰞅", label: "Good",  c: Theme.color6 },
        { score: 3, glyph: "󰀨", label: "Okay",  c: Theme.primary },
        { score: 2, glyph: "󰞌", label: "Low",   c: Theme.warning },
        { score: 1, glyph: "󰱶", label: "Rough", c: Theme.error }
    ]

    property date currentDate: new Date()
    property var logMap: {
        const saved = Config.getWidgetData("mood_log", null);
        return (saved && typeof saved === "object") ? saved : ({});
    }

    function dayKey(offset) {
        return Qt.formatDate(new Date(root.currentDate.getTime() + offset * 86400000), "yyyy-MM-dd");
    }

    Timer {
        interval: 60000; running: root.visible; repeat: true
        onTriggered: {
            const d = new Date();
            if (d.getDate() !== root.currentDate.getDate() || d.getMonth() !== root.currentDate.getMonth()) root.currentDate = d;
        }
    }

    readonly property int todayScore: Number(logMap[dayKey(0)]) || 0

    function pickMood(score) {
        const next = Object.assign({}, logMap);
        next[dayKey(0)] = score;
        logMap = next;
        Config.setWidgetData("mood_log", next);
    }

    function colorFor(score) {
        for (let i = 0; i < moods.length; i++) if (moods[i].score === score) return moods[i].c;
        return Theme.alpha(Theme.outline_variant, 0.65);
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            Repeater {
                model: root.moods
                delegate: Rectangle {
                    id: mBtn
                    required property var modelData
                    readonly property bool sel: root.todayScore === modelData.score
                    Layout.fillWidth: true; height: 42; radius: 6
                    color: sel ? Theme.alpha(modelData.c, 0.25) : Theme.alpha(Theme.surface_variant, 0.6)
                    border.width: 1; border.color: sel ? modelData.c : Theme.outline_variant
                    Column {
                        anchors.centerIn: parent; spacing: 2
                        Text { anchors.horizontalCenter: parent.horizontalCenter; text: mBtn.modelData.glyph; color: mBtn.sel ? mBtn.modelData.c : Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 16 }
                        Text { anchors.horizontalCenter: parent.horizontalCenter; text: mBtn.modelData.label; color: mBtn.sel ? mBtn.modelData.c : Theme.outline; font.family: Theme.fontFamily; font.pixelSize: 8 }
                    }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.pickMood(mBtn.modelData.score) }
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 4
            Text { text: "LAST 14 DAYS"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true }
            RowLayout {
                Layout.fillWidth: true
                spacing: 4
                Repeater {
                    model: 14
                    delegate: Rectangle {
                        required property int index
                        readonly property int score: Number(root.logMap[root.dayKey(index - 13)]) || 0
                        Layout.fillWidth: true
                        height: 16; radius: 3
                        color: root.colorFor(score)
                    }
                }
            }
        }
    }
}
