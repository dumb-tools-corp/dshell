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
        return (d && typeof d === "object")
            ? d
            : ({ focus: 25, shortBreak: 5, longBreak: 15, longBreakInterval: 4, autoStartBreak: false, autoStartFocus: false });
    }
    readonly property int longBreakInterval: Math.max(1, Math.min(12, Math.round(Number(cfgPomo.longBreakInterval) || 4)))
    readonly property bool autoStartBreak: !!cfgPomo.autoStartBreak
    readonly property bool autoStartFocus: !!cfgPomo.autoStartFocus
    readonly property var presets: [
        { label: "Focus", secs: Math.max(1, Number(cfgPomo.focus) || 25) * 60 },
        { label: "Short", secs: Math.max(1, Number(cfgPomo.shortBreak) || 5) * 60 },
        { label: "Long",  secs: Math.max(1, Number(cfgPomo.longBreak) || 15) * 60 }
    ]
    property int totalSecs: 25 * 60
    property int remainingSecs: 25 * 60
    property double endTimeMs: 0
    property bool running: false
    property int sessionsDone: 0
    property bool _restored: false

    function presetSecs(idx) {
        const list = root.presets;
        if (!Array.isArray(list) || list.length === 0) return 25 * 60;
        const clamped = Math.max(0, Math.min(list.length - 1, idx));
        return list[clamped].secs;
    }

    function presetLabel(idx) {
        const list = root.presets;
        if (!Array.isArray(list) || list.length === 0) return "Focus";
        const clamped = Math.max(0, Math.min(list.length - 1, idx));
        return list[clamped].label;
    }

    function nextModeAfter(completedIdx, completedSessions) {
        if (completedIdx === 0) {
            return (completedSessions > 0 && (completedSessions % root.longBreakInterval) === 0) ? 2 : 1;
        }
        return 0;
    }

    function persistState(immediate) {
        if (!root._restored) return;
        RuntimeState.set("pomodoro", {
            running: root.running,
            modeIdx: root.modeIdx,
            totalSecs: root.totalSecs,
            remainingSecs: root.remainingSecs,
            endTimeMs: root.running ? root.endTimeMs : 0,
            sessionsDone: root.sessionsDone
        }, !!immediate);
    }

    function restoreState() {
        if (!RuntimeState.isLoaded || root._restored) return;
        const saved = RuntimeState.get("pomodoro", null);
        if (saved && typeof saved === "object") {
            const idx = Math.max(0, Math.min(2, Number(saved.modeIdx) || 0));
            root.modeIdx = idx;
            root.sessionsDone = Math.max(0, Number(saved.sessionsDone) || 0);
            root.totalSecs = Math.max(1, Number(saved.totalSecs) || presetSecs(idx));
            if (saved.running && Number(saved.endTimeMs) > 0) {
                const left = Math.ceil((Number(saved.endTimeMs) - Date.now()) / 1000);
                if (left > 0) {
                    root.remainingSecs = left;
                    root.endTimeMs = Number(saved.endTimeMs);
                    root.running = true;
                } else {
                    if (idx === 0) root.sessionsDone++;
                    root.running = false;
                    root.endTimeMs = 0;
                    const nextIdx = root.nextModeAfter(idx, root.sessionsDone);
                    root.modeIdx = nextIdx;
                    root.totalSecs = presetSecs(nextIdx);
                    root.remainingSecs = root.totalSecs;
                }
            } else {
                root.running = false;
                root.endTimeMs = 0;
                const rem = Number(saved.remainingSecs);
                root.remainingSecs = (rem > 0 && rem <= root.totalSecs) ? rem : root.totalSecs;
            }
        } else {
            root.totalSecs = presetSecs(root.modeIdx);
            root.remainingSecs = root.totalSecs;
        }
        root._restored = true;
        root.syncShellTimer();
        root.persistState(false);
    }

    function toggleRunning() {
        if (root.running) {
            root.running = false;
            root.endTimeMs = 0;
        } else {
            if (root.remainingSecs <= 0) root.remainingSecs = root.totalSecs;
            root.endTimeMs = Date.now() + root.remainingSecs * 1000;
            root.running = true;
        }
        root.persistState(true);
    }

    function selectPreset(idx, autoStart) {
        const clamped = Math.max(0, Math.min(2, Number(idx) || 0));
        modeIdx = clamped;
        totalSecs = presetSecs(clamped);
        remainingSecs = totalSecs;
        if (autoStart) {
            endTimeMs = Date.now() + totalSecs * 1000;
            running = true;
        } else {
            running = false;
            endTimeMs = 0;
        }
        root.syncShellTimer();
        root.persistState(true);
    }

    function completeCurrentPhase(manualSkip) {
        const finishedIdx = root.modeIdx;
        root.running = false;
        root.endTimeMs = 0;
        if (finishedIdx === 0 && !manualSkip) root.sessionsDone++;
        const nextIdx = root.nextModeAfter(finishedIdx, root.sessionsDone);
        const shouldAuto = !manualSkip && (nextIdx === 0 ? root.autoStartFocus : root.autoStartBreak);
        if (!manualSkip) {
            const nextName = root.presetLabel(nextIdx) + (nextIdx === 0 ? "" : " Break");
            Notify.status(
                "Pomodoro: " + root.presetLabel(finishedIdx) + " complete!"
                + (shouldAuto ? (" Starting " + nextName) : (" Next: " + nextName))
            );
        }
        root.selectPreset(nextIdx, shouldAuto);
    }

    onCfgPomoChanged: {
        if (root._restored && !root.running && root.remainingSecs === root.totalSecs) {
            root.totalSecs = presetSecs(root.modeIdx);
            root.remainingSecs = root.totalSecs;
        }
    }

    function fmtTime(s) {
        const m = Math.floor(s / 60);
        const r = s % 60;
        return String(m).padStart(2, "0") + ":" + String(r).padStart(2, "0");
    }

    function syncShellTimer() {
        if (root.running) {
            ShellState.timerSource = "pomodoro";
            ShellState.timerLabel = root.presetLabel(root.modeIdx);
            ShellState.timerTotalSecs = root.totalSecs;
            ShellState.timerRemainingSecs = root.remainingSecs;
            ShellState.timerRunning = true;
        } else {
            ShellState.clearTimerIfSource("pomodoro");
        }
    }

    onRunningChanged: syncShellTimer()
    Component.onCompleted: restoreState()
    Component.onDestruction: {
        root.persistState(true);
        ShellState.clearTimerIfSource("pomodoro");
    }

    Connections {
        target: RuntimeState
        function onIsLoadedChanged() { if (RuntimeState.isLoaded) root.restoreState(); }
    }

    Connections {
        target: ShellState
        function onToggleTimerRequested() {
            if (ShellState.timerSource === "pomodoro") root.toggleRunning();
        }
    }

    Timer {
        interval: 1000
        running: root.visible && root.running
        repeat: true
        onTriggered: {
            const left = root.endTimeMs > 0
                ? Math.max(0, Math.ceil((root.endTimeMs - Date.now()) / 1000))
                : Math.max(0, root.remainingSecs - 1);
            if (left > 0) {
                root.remainingSecs = left;
                ShellState.timerRemainingSecs = left;
            } else {
                root.completeCurrentPhase(false);
            }
        }
    }

    headerActions: [
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: (root.sessionsDone % root.longBreakInterval) + "/" + root.longBreakInterval + " · " + root.sessionsDone + " done"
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
                    onClicked: root.toggleRunning()
                }
            }

            Rectangle {
                width: 28; height: 28; radius: 4
                color: skipM.containsMouse ? Theme.surface_variant : "transparent"
                Text {
                    anchors.centerIn: parent; text: "󰒭"
                    color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 14
                }
                MouseArea {
                    id: skipM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: root.completeCurrentPhase(true)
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
                    onClicked: root.selectPreset(root.modeIdx, false)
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
                        onClicked: root.selectPreset(parent.index, false)
                    }
                }
            }
        }

        Text {
            visible: root.expanded || root.isTall
            Layout.fillWidth: true
            elide: Text.ElideRight
            text: {
                const cyclePos = root.sessionsDone % root.longBreakInterval;
                const dots = "●".repeat(cyclePos) + "○".repeat(Math.max(0, root.longBreakInterval - cyclePos));
                const flags = [];
                if (root.autoStartBreak) flags.push("Auto-break");
                if (root.autoStartFocus) flags.push("Auto-focus");
                return "Cycle " + dots + (flags.length > 0 ? (" · " + flags.join(" · ")) : "");
            }
            color: Theme.on_surface_variant
            font.family: Theme.fontFamily; font.pixelSize: 10
        }
    }
}
