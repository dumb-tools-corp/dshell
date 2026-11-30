import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

WidgetFrame {
    id: root

    widgetId: "pomodoro"
    title: "POMODORO"
    icon: "󰔟"
    minWidth: 220
    minHeight: 132
    maxWidth: 440
    maxHeight: 300
    compactWidth: 260
    compactHeight: 146
    expandedWidth: 330
    expandedHeight: 228

    property int modeIdx: 0 // 0=Focus, 1=Short, 2=Long
    readonly property var cfgPomo: {
        const d = Config.desktopWidgetData && Config.desktopWidgetData["pomodoro_cfg"];
        return (d && typeof d === "object") ? d : ({ focus: 25, shortBreak: 5, longBreak: 15 });
    }
    readonly property var presets: [
        { label: "Focus", secs: Math.max(1, Number(cfgPomo.focus) || 25) * 60 },
        { label: "Short", secs: Math.max(1, Number(cfgPomo.shortBreak) || 5) * 60 },
        { label: "Long",  secs: Math.max(1, Number(cfgPomo.longBreak) || 15) * 60 }
    ]
    property int totalSecs: presets[0].secs
    property int remainingSecs: presets[0].secs
    onCfgPomoChanged: if (!running) selectPreset(modeIdx)
    property bool running: false
    property int sessionsDone: 0

    function selectPreset(idx) {
        modeIdx = idx;
        running = false;
        totalSecs = presets[idx].secs;
        remainingSecs = totalSecs;
    }

    function fmtTime(s) {
        const m = Math.floor(s / 60);
        const r = s % 60;
        return String(m).padStart(2, "0") + ":" + String(r).padStart(2, "0");
    }

    function syncShellTimer() {
        if (root.running) {
            ShellState.timerSource = "pomodoro";
            ShellState.timerLabel = root.presets[root.modeIdx].label;
            ShellState.timerTotalSecs = root.totalSecs;
            ShellState.timerRemainingSecs = root.remainingSecs;
            ShellState.timerRunning = true;
        } else {
            ShellState.clearTimerIfSource("pomodoro");
        }
    }

    onRunningChanged: syncShellTimer()
    Component.onDestruction: ShellState.clearTimerIfSource("pomodoro")

    Connections {
        target: ShellState
        function onToggleTimerRequested() {
            if (ShellState.timerSource === "pomodoro") root.running = !root.running;
        }
    }

    Timer {
        interval: 1000
        running: root.visible && root.running
        repeat: true
        onTriggered: {
            if (root.remainingSecs > 0) {
                root.remainingSecs--;
                ShellState.timerRemainingSecs = root.remainingSecs;
            } else {
                root.running = false;
                if (root.modeIdx === 0) root.sessionsDone++;
                Notify.status("Pomodoro: " + root.presets[root.modeIdx].label + " complete!");
                root.selectPreset(root.modeIdx === 0 ? 1 : 0);
            }
        }
    }

    headerActions: [
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: root.sessionsDone + " done"
            color: Theme.outline
            font.family: Theme.fontFamily
            font.pixelSize: 9
            rightPadding: 4
        }
    ]

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Text {
                text: root.fmtTime(root.remainingSecs)
                color: root.running ? Theme.primary : Theme.foreground
                font.family: Theme.fontFamily
                font.pixelSize: root.isCompact ? 28 : 34
                font.bold: true
            }

            Item { Layout.fillWidth: true }

            Rectangle {
                width: 30; height: 30; radius: 15
                color: playM.containsMouse ? Theme.primary : Theme.surface_variant
                border.width: 1; border.color: root.running ? Theme.primary : Theme.outline_variant
                Text {
                    anchors.centerIn: parent
                    text: root.running ? "󰏤" : "󰐊"
                    color: playM.containsMouse ? Theme.on_primary : Theme.foreground
                    font.family: Theme.fontFamily; font.pixelSize: 15
                }
                MouseArea {
                    id: playM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: root.running = !root.running
                }
            }

            Rectangle {
                width: 28; height: 28; radius: 4
                color: rstM.containsMouse ? Theme.surface_variant : "transparent"
                Text {
                    anchors.centerIn: parent; text: "󰑐"
                    color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 14
                }
                MouseArea {
                    id: rstM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: root.selectPreset(root.modeIdx)
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true; height: 5; radius: 2
            color: Theme.surface_variant
            Rectangle {
                width: parent.width * Math.max(0, Math.min(1, 1 - (root.remainingSecs / Math.max(1, root.totalSecs))))
                height: parent.height; radius: 2
                color: root.modeIdx === 0 ? Theme.primary : Theme.success
                Behavior on width { NumberAnimation { duration: 250 } }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            Repeater {
                model: root.presets
                delegate: Rectangle {
                    required property var modelData
                    required property int index
                    Layout.fillWidth: true
                    height: 24; radius: 3
                    color: root.modeIdx === index ? Theme.alpha(Theme.primary, 0.22) : Theme.alpha(Theme.surface_variant, 0.6)
                    border.width: 1
                    border.color: root.modeIdx === index ? Theme.primary : Theme.outline_variant
                    Text {
                        anchors.centerIn: parent
                        text: parent.modelData.label
                        color: root.modeIdx === index ? Theme.primary : Theme.on_surface_variant
                        font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: root.modeIdx === index
                    }
                    MouseArea {
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: root.selectPreset(parent.index)
                    }
                }
            }
        }

        Text {
            visible: root.expanded || root.isTall
            Layout.fillWidth: true
            text: "Session streak: " + (root.sessionsDone > 0 ? "● ".repeat(Math.min(8, root.sessionsDone)).trim() : "Ready to focus")
            color: Theme.on_surface_variant
            font.family: Theme.fontFamily; font.pixelSize: 10
        }
    }
}
