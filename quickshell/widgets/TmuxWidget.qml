import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import ".."

WidgetFrame {
    id: root
    widgetId: "tmux"
    title: "TMUX SESSIONS"
    icon: ""
    minWidth: 225; minHeight: 140; maxWidth: 440; maxHeight: 340
    compactWidth: 280; compactHeight: 164; expandedWidth: 364; expandedHeight: 260

    property var sessions: []

    Process {
        id: tmProc
        command: ["sh", "-c", "tmux list-sessions -F '#{session_name}|#{session_windows}|#{session_attached}' 2>/dev/null || true"]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.trim().length > 0 ? text.trim().split("\n") : [];
                const out = [];
                for (let i = 0; i < lines.length; i++) {
                    const p = lines[i].split("|");
                    if (p[0]) out.push({ name: p[0], wins: p[1] || "1", attached: (parseInt(p[2]) || 0) > 0 });
                }
                root.sessions = out;
            }
        }
    }

    Timer { interval: 6000; running: root.visible && root.isStackTop; repeat: true; onTriggered: if (!tmProc.running) tmProc.running = true }
    Component.onCompleted: tmProc.running = true

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 10
        spacing: 5

        Text {
            visible: root.sessions.length === 0
            Layout.fillWidth: true; Layout.fillHeight: true
            horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
            text: "No active tmux sessions"
            color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall
        }

        ListView {
            visible: root.sessions.length > 0
            Layout.fillWidth: true; Layout.fillHeight: true
            clip: true; spacing: 4
            model: root.sessions
            delegate: Rectangle {
                id: tRow
                required property var modelData
                width: ListView.view.width; height: 30; radius: 4
                color: tmM.containsMouse ? Theme.alpha(Theme.primary, 0.18) : Theme.alpha(Theme.surface_variant, 0.55)
                border.width: 1; border.color: modelData.attached ? Theme.primary : Theme.outline_variant

                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8; spacing: 8
                    Rectangle { width: 6; height: 6; radius: 3; color: tRow.modelData.attached ? Theme.success : Theme.outline }
                    Text { Layout.fillWidth: true; text: tRow.modelData.name; elide: Text.ElideRight; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true }
                    Text { text: tRow.modelData.wins + "w"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 9 }
                }
                MouseArea {
                    id: tmM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: Quickshell.execDetached([Config.terminalCmd || "ghostty", "-e", "tmux", "attach-session", "-t", tRow.modelData.name])
                }
            }
        }
    }
}
