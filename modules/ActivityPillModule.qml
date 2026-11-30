import QtQuick
import Quickshell
import ".."

// Contextual "Now Active" Pill in the Bar.
// Completely hidden (0px) when idle; appears dynamically when screen recording,
// scrolling capture, a Focus/Presentation/Night context mode, Pomodoro/QuickTimer,
// or an active PipeWire microphone stream is running.
Row {
    id: root

    property var parentBar: null
    property color fgColor: Theme.foreground
    property color hoverColor: Theme.alpha(Theme.foreground, 0.08)
    property bool textHalo: false
    property color haloColor: "transparent"

    spacing: 5
    visible: Config.showActivityPill && ShellState.hasActivity
    height: Theme.barHeight

    // 1. Active Screen Recording / GIF Conversion Pill
    Rectangle {
        visible: ShellState.recording || ShellState.recordingConverting
        anchors.verticalCenter: parent.verticalCenter
        width: recRow.implicitWidth + 14
        height: Math.max(18, Theme.barHeight - 4)
        radius: Config.cornerRadius
        color: Theme.alpha(Theme.error, recM.containsMouse ? 0.34 : 0.22)
        border.width: 1
        border.color: Theme.alpha(Theme.error, 0.72)

        Row {
            id: recRow
            anchors.centerIn: parent
            spacing: 5

            Rectangle {
                width: 6; height: 6; radius: Config.cornerRadius
                anchors.verticalCenter: parent.verticalCenter
                color: Theme.error
                SequentialAnimation on opacity {
                    running: ShellState.recording
                    loops: Animation.Infinite
                    NumberAnimation { to: 0.2; duration: 550 }
                    NumberAnimation { to: 1.0; duration: 550 }
                }
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: ShellState.recordingConverting
                    ? "GIF…"
                    : ((ShellState.recordingMode === "gif" ? "GIF " : "REC ") + ShellState.formatMMSS(ShellState.recordingSeconds))
                color: Theme.error
                font.family: Theme.fontFamily
                font.pixelSize: Math.max(9, Theme.fontSizeSmall - 1)
                font.bold: true
            }
        }

        MouseArea {
            id: recM
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: if (ShellState.recording) ShellState.stopRecordingRequested()
        }
    }

    // 2. Active Scrolling Screenshot Pill
    Rectangle {
        visible: ShellState.scrollCapturing
        anchors.verticalCenter: parent.verticalCenter
        width: scrRow.implicitWidth + 14
        height: Math.max(18, Theme.barHeight - 4)
        radius: Config.cornerRadius
        color: Theme.alpha(Theme.primary, scrM.containsMouse ? 0.34 : 0.22)
        border.width: 1
        border.color: Theme.alpha(Theme.primary, 0.72)

        Row {
            id: scrRow
            anchors.centerIn: parent
            spacing: 5
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "󰹑"
                color: Theme.primary
                font.family: Theme.fontFamily; font.pixelSize: 11
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "Scroll " + ShellState.scrollFrames + "f"
                color: root.fgColor
                font.family: Theme.fontFamily
                font.pixelSize: Math.max(9, Theme.fontSizeSmall - 1)
                font.bold: true
            }
        }

        MouseArea {
            id: scrM
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: Qt.PointingHandCursor
            onClicked: (m) => {
                if (m.button === Qt.RightButton) ShellState.cancelScrollRequested();
                else ShellState.finishScrollRequested();
            }
        }
    }

    // 3. Active Context Mode Pill (Focus / Present / Night)
    Rectangle {
        visible: ShellState.activeMode.length > 0
        anchors.verticalCenter: parent.verticalCenter
        width: modeRow.implicitWidth + 14
        height: Math.max(18, Theme.barHeight - 4)
        radius: Config.cornerRadius
        color: Theme.alpha(Theme.primary, modeM.containsMouse ? 0.32 : 0.18)
        border.width: 1
        border.color: Theme.alpha(Theme.primary, 0.55)

        Row {
            id: modeRow
            anchors.centerIn: parent
            spacing: 4
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: FocusModes.getMeta(ShellState.activeMode).icon
                color: Theme.primary
                font.family: Theme.fontFamily; font.pixelSize: 11
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: FocusModes.getMeta(ShellState.activeMode).label
                color: root.fgColor
                font.family: Theme.fontFamily
                font.pixelSize: Math.max(9, Theme.fontSizeSmall - 1)
                font.bold: true
                style: root.textHalo ? Text.Outline : Text.Normal
                styleColor: root.haloColor
            }
        }

        MouseArea {
            id: modeM
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: ShellState.exitModeRequested()
        }
    }

    // 4. Active Pomodoro / QuickTimer / Focus Timer Pill
    Rectangle {
        visible: ShellState.timerRunning
        anchors.verticalCenter: parent.verticalCenter
        width: tmrRow.implicitWidth + 12
        height: Math.max(18, Theme.barHeight - 4)
        radius: Config.cornerRadius
        color: Theme.alpha(Theme.surface_variant, tmrM.containsMouse ? 0.9 : 0.65)
        border.width: 1
        border.color: Theme.alpha(Theme.outline, 0.7)

        Row {
            id: tmrRow
            anchors.centerIn: parent
            spacing: 4
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "󰔟"
                color: Theme.primary
                font.family: Theme.fontFamily; font.pixelSize: 11
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: ShellState.formatMMSS(ShellState.timerRemainingSecs)
                color: root.fgColor
                font.family: Theme.fontFamily
                font.pixelSize: Math.max(9, Theme.fontSizeSmall - 1)
                font.bold: true
            }
        }

        MouseArea {
            id: tmrM
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                if (ShellState.timerSource === "focus") {
                    ShellState.clearTimerIfSource("focus");
                } else {
                    ShellState.toggleTimerRequested();
                }
            }
        }
    }

    // 5. Live Microphone Privacy Indicator (PipeWire active input stream)
    Rectangle {
        visible: ShellState.micInUse
        anchors.verticalCenter: parent.verticalCenter
        width: micRow.implicitWidth + 10
        height: Math.max(18, Theme.barHeight - 4)
        radius: Config.cornerRadius
        color: Theme.alpha(Theme.warning, 0.18)
        border.width: 1
        border.color: Theme.alpha(Theme.warning, 0.65)

        Row {
            id: micRow
            anchors.centerIn: parent
            spacing: 4
            Rectangle {
                width: 5; height: 5; radius: Config.cornerRadius
                anchors.verticalCenter: parent.verticalCenter
                color: Theme.warning
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "󰍬"
                color: Theme.warning
                font.family: Theme.fontFamily
                font.pixelSize: 11
            }
        }
    }
}
