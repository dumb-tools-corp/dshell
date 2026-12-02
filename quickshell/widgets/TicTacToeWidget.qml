import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

WidgetFrame {
    id: root
    widgetId: "tictactoe"
    title: "TIC-TAC-TOE"
    icon: "󰅖"
    minWidth: 210; minHeight: 230; maxWidth: 380; maxHeight: 400
    compactWidth: 248; compactHeight: 264; expandedWidth: 312; expandedHeight: 328

    property var cells: ["", "", "", "", "", "", "", "", ""]
    property string status: "Your turn (X)"
    property bool finished: false
    property int wins: {
        const s = Config.getWidgetData("tictactoe_stats", null);
        return (s && typeof s === "object") ? (Number(s.wins) || 0) : 0;
    }
    property int losses: {
        const s = Config.getWidgetData("tictactoe_stats", null);
        return (s && typeof s === "object") ? (Number(s.losses) || 0) : 0;
    }
    property int draws: {
        const s = Config.getWidgetData("tictactoe_stats", null);
        return (s && typeof s === "object") ? (Number(s.draws) || 0) : 0;
    }
    property int cursorIdx: 4

    function saveStats() {
        Config.setWidgetData("tictactoe_stats", { wins: wins, draws: draws, losses: losses });
    }

    wantsKeyboardFocus: keyScope.activeFocus || boardHover.hovered
    function releaseFocus() { keyScope.focus = false; }

    readonly property var lines: [[0,1,2],[3,4,5],[6,7,8],[0,3,6],[1,4,7],[2,5,8],[0,4,8],[2,4,6]]

    function winnerOf(b) {
        for (let i = 0; i < lines.length; i++) {
            const [a, c, d] = lines[i];
            if (b[a] && b[a] === b[c] && b[a] === b[d]) return b[a];
        }
        return b.indexOf("") < 0 ? "D" : "";
    }

    function play(idx) {
        if (finished || cells[idx] !== "") return;
        cursorIdx = idx;
        const b = cells.slice();
        b[idx] = "X";
        let w = winnerOf(b);
        if (!w) {
            let move = -1;
            for (const sym of ["O", "X"]) {
                for (let i = 0; i < 9 && move < 0; i++) {
                    if (b[i] === "") {
                        b[i] = sym;
                        if (winnerOf(b) === sym) move = i;
                        b[i] = "";
                    }
                }
            }
            if (move < 0 && b[4] === "") move = 4;
            if (move < 0) {
                const pref = [0, 2, 6, 8, 1, 3, 5, 7];
                for (let i = 0; i < pref.length; i++) if (b[pref[i]] === "") { move = pref[i]; break; }
            }
            if (move >= 0) b[move] = "O";
            w = winnerOf(b);
        }
        cells = b;
        if (w === "X") { wins++; status = "You won!"; finished = true; saveStats(); }
        else if (w === "O") { losses++; status = "AI won!"; finished = true; saveStats(); }
        else if (w === "D") { draws++; status = "Draw!"; finished = true; saveStats(); }
        else status = "Your turn (X)";
    }

    function resetBoard() {
        cells = ["", "", "", "", "", "", "", "", ""];
        finished = false;
        status = "Your turn (X)";
    }

    headerActions: [
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: (keyScope.activeFocus ? "⌨ " : "") + root.wins + "W·" + root.draws + "D·" + root.losses + "L"
            color: keyScope.activeFocus ? Theme.success : Theme.outline
            font.family: Theme.fontFamily; font.pixelSize: 9; rightPadding: 4
        }
    ]

    FocusScope {
        id: keyScope
        anchors.fill: parent

        HoverHandler { id: boardHover }

        Keys.onPressed: (ev) => {
            if (ev.key >= Qt.Key_1 && ev.key <= Qt.Key_9) {
                root.play(ev.key - Qt.Key_1); ev.accepted = true;
            } else if (ev.key === Qt.Key_Left || ev.key === Qt.Key_A || ev.key === Qt.Key_H) {
                const r = Math.floor(root.cursorIdx / 3), c = (root.cursorIdx % 3 + 2) % 3;
                root.cursorIdx = r * 3 + c; ev.accepted = true;
            } else if (ev.key === Qt.Key_Right || ev.key === Qt.Key_D || ev.key === Qt.Key_L) {
                const r = Math.floor(root.cursorIdx / 3), c = (root.cursorIdx % 3 + 1) % 3;
                root.cursorIdx = r * 3 + c; ev.accepted = true;
            } else if (ev.key === Qt.Key_Up || ev.key === Qt.Key_W || ev.key === Qt.Key_K) {
                root.cursorIdx = (root.cursorIdx + 6) % 9; ev.accepted = true;
            } else if (ev.key === Qt.Key_Down || ev.key === Qt.Key_S || ev.key === Qt.Key_J) {
                root.cursorIdx = (root.cursorIdx + 3) % 9; ev.accepted = true;
            } else if (ev.key === Qt.Key_Space || ev.key === Qt.Key_Return || ev.key === Qt.Key_Enter) {
                if (root.finished) root.resetBoard(); else root.play(root.cursorIdx);
                ev.accepted = true;
            } else if (ev.key === Qt.Key_R) {
                root.resetBoard(); ev.accepted = true;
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
                columns: 3
                columnSpacing: 5
                rowSpacing: 5

                Repeater {
                    model: 9
                    delegate: Rectangle {
                        id: tCell
                        required property int index
                        readonly property string sym: root.cells[index]
                        readonly property bool isCur: keyScope.activeFocus && root.cursorIdx === index
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: 4
                        color: sym === "X" ? Theme.alpha(Theme.primary, 0.18) : (sym === "O" ? Theme.alpha(Theme.secondary, 0.18) : Theme.alpha(Theme.surface_variant, 0.65))
                        border.width: isCur ? 2 : 1
                        border.color: isCur ? Theme.foreground : (sym === "X" ? Theme.primary : (sym === "O" ? Theme.secondary : Theme.outline_variant))

                        Text {
                            visible: keyScope.activeFocus && tCell.sym === ""
                            anchors.top: parent.top; anchors.left: parent.left; anchors.margins: 4
                            text: String(tCell.index + 1)
                            color: Theme.outline; font.family: Theme.fontFamily; font.pixelSize: 8
                        }

                        Text {
                            anchors.centerIn: parent
                            text: tCell.sym
                            color: tCell.sym === "X" ? Theme.primary : Theme.secondary
                            font.family: Theme.fontFamily; font.pixelSize: 22; font.bold: true
                        }
                        MouseArea {
                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onClicked: { keyScope.forceActiveFocus(); root.play(tCell.index); }
                        }
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                Text { Layout.fillWidth: true; text: root.status; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true }
                Rectangle {
                    width: 64; height: 22; radius: 4; color: rM.containsMouse ? Theme.primary : Theme.surface_variant; border.width: 1; border.color: Theme.outline_variant
                    Text { anchors.centerIn: parent; text: "New (R)"; color: rM.containsMouse ? Theme.on_primary : Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true }
                    MouseArea { id: rM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { keyScope.forceActiveFocus(); root.resetBoard(); } }
                }
            }
        }
    }
}
