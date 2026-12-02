import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

WidgetFrame {
    id: root
    widgetId: "simon"
    title: "PATTERN MEMORY"
    icon: "󰋄"
    minWidth: 210; minHeight: 220; maxWidth: 380; maxHeight: 380
    compactWidth: 248; compactHeight: 254; expandedWidth: 312; expandedHeight: 316

    readonly property var padColors: [Theme.primary, Theme.success, Theme.warning, Theme.error]
    readonly property var padKeys: ["1 / Q", "2 / W", "3 / A", "4 / S"]
    property var sequence: []
    property int showIdx: -1
    property int activePad: -1
    property int inputIdx: 0
    property bool showing: false
    property string statusText: "Press Start or Space"
    property int bestLvl: parseInt(Config.getWidgetData("simon_best", 0)) || 0

    wantsKeyboardFocus: keyScope.activeFocus || boardHover.hovered
    function releaseFocus() { keyScope.focus = false; }

    function startGame() {
        roundDelay.stop();
        playTimer.stop();
        flashClear.stop();
        activePad = -1;
        sequence = [];
        nextRound();
    }

    function nextRound() {
        const next = sequence.slice();
        next.push(Math.floor(Math.random() * 4));
        sequence = next;
        inputIdx = 0;
        showIdx = 0;
        showing = true;
        statusText = "Watch (" + sequence.length + ")";
        playTimer.restart();
    }

    function pressPad(idx) {
        if (showing || sequence.length === 0) return;
        activePad = idx;
        flashClear.restart();
        if (idx === sequence[inputIdx]) {
            inputIdx++;
            if (inputIdx >= sequence.length) {
                if (sequence.length > bestLvl) {
                    bestLvl = sequence.length;
                    Config.setWidgetData("simon_best", bestLvl);
                }
                statusText = "Nice!";
                roundDelay.restart();
            }
        } else {
            statusText = "Missed at lvl " + sequence.length;
            sequence = [];
        }
    }

    Timer {
        id: playTimer
        interval: 520
        repeat: true
        onTriggered: {
            if (root.showIdx >= root.sequence.length) {
                stop();
                root.activePad = -1;
                root.showing = false;
                root.statusText = "Your turn!";
                return;
            }
            root.activePad = root.sequence[root.showIdx];
            root.showIdx++;
            flashClear.restart();
        }
    }

    Timer { id: flashClear; interval: 260; repeat: false; onTriggered: root.activePad = -1 }
    Timer { id: roundDelay; interval: 650; repeat: false; onTriggered: root.nextRound() }

    headerActions: [
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: (keyScope.activeFocus ? "⌨ " : "") + "Best " + root.bestLvl
            color: keyScope.activeFocus ? Theme.success : Theme.primary
            font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true; rightPadding: 4
        }
    ]

    FocusScope {
        id: keyScope
        anchors.fill: parent

        HoverHandler { id: boardHover }

        Keys.onPressed: (ev) => {
            if (ev.key === Qt.Key_1 || ev.key === Qt.Key_Q || ev.key === Qt.Key_Up) {
                root.pressPad(0); ev.accepted = true;
            } else if (ev.key === Qt.Key_2 || ev.key === Qt.Key_W || ev.key === Qt.Key_Right) {
                root.pressPad(1); ev.accepted = true;
            } else if (ev.key === Qt.Key_3 || ev.key === Qt.Key_A || ev.key === Qt.Key_Left) {
                root.pressPad(2); ev.accepted = true;
            } else if (ev.key === Qt.Key_4 || ev.key === Qt.Key_S || ev.key === Qt.Key_Down) {
                root.pressPad(3); ev.accepted = true;
            } else if (ev.key === Qt.Key_Space || ev.key === Qt.Key_Return || ev.key === Qt.Key_Enter || ev.key === Qt.Key_R) {
                if (root.sequence.length === 0) root.startGame();
                ev.accepted = true;
            } else if (ev.key === Qt.Key_Escape) {
                keyScope.focus = false; ev.accepted = true;
            }
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 10
            spacing: 8

            GridLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                columns: 2
                columnSpacing: 8
                rowSpacing: 8

                Repeater {
                    model: 4
                    delegate: Rectangle {
                        id: pad
                        required property int index
                        readonly property bool lit: root.activePad === index
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: 8
                        color: lit ? root.padColors[index] : Theme.alpha(root.padColors[index], 0.22)
                        border.width: 2
                        border.color: lit ? Theme.foreground : Theme.alpha(root.padColors[index], 0.65)
                        Behavior on color { ColorAnimation { duration: 90 } }

                        Text {
                            anchors.centerIn: parent
                            visible: keyScope.activeFocus || boardHover.hovered
                            text: root.padKeys[pad.index]
                            color: pad.lit ? Theme.on_primary : Theme.alpha(Theme.foreground, 0.72)
                            font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true
                        }

                        MouseArea {
                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onClicked: { keyScope.forceActiveFocus(); root.pressPad(pad.index); }
                        }
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                Text { Layout.fillWidth: true; text: root.statusText; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true }
                Rectangle {
                    width: 64; height: 24; radius: 4; color: stM.containsMouse ? Theme.primary : Theme.alpha(Theme.primary, 0.2); border.width: 1; border.color: Theme.primary
                    Text { anchors.centerIn: parent; text: "Start"; color: stM.containsMouse ? Theme.on_primary : Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true }
                    MouseArea { id: stM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { keyScope.forceActiveFocus(); root.startGame(); } }
                }
            }
        }
    }
}
