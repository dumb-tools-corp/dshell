import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

WidgetFrame {
    id: root
    widgetId: "mini2048"
    title: "MINI 2048"
    icon: "󰓾"
    minWidth: 230; minHeight: 260; maxWidth: 420; maxHeight: 460
    compactWidth: 268; compactHeight: 298; expandedWidth: 336; expandedHeight: 368

    property var board: [0,0,0,0, 0,0,0,0, 0,0,0,0, 0,0,0,0]
    property int score: 0
    property bool gameOver: false
    property bool won2048: false
    property int best: parseInt(Config.getWidgetData("mini2048_best", 0)) || 0

    wantsKeyboardFocus: keyScope.activeFocus || boardHover.hovered
    function releaseFocus() { keyScope.focus = false; }

    function canMove(b) {
        for (let i = 0; i < 16; i++) {
            if (b[i] === 0) return true;
            const r = Math.floor(i / 4), c = i % 4;
            if (c < 3 && b[i] === b[i + 1]) return true;
            if (r < 3 && b[i] === b[i + 4]) return true;
        }
        return false;
    }

    function persistBoard() {
        Config.setWidgetData("mini2048_state", { board: root.board, score: root.score });
    }

    function addTile(b) {
        const empty = [];
        for (let i = 0; i < 16; i++) if (b[i] === 0) empty.push(i);
        if (empty.length === 0) return;
        const pick = empty[Math.floor(Math.random() * empty.length)];
        b[pick] = Math.random() < 0.9 ? 2 : 4;
    }

    function newGame() {
        const b = new Array(16).fill(0);
        addTile(b); addTile(b);
        board = b;
        score = 0;
        gameOver = false;
        won2048 = false;
        persistBoard();
    }

    function slideLine(line) {
        const nz = line.filter(v => v !== 0);
        const out = [];
        let gained = 0;
        for (let i = 0; i < nz.length; i++) {
            if (i + 1 < nz.length && nz[i] === nz[i + 1]) {
                const m = nz[i] * 2;
                out.push(m);
                gained += m;
                i++;
            } else {
                out.push(nz[i]);
            }
        }
        while (out.length < 4) out.push(0);
        return { line: out, gained: gained };
    }

    function move(dir) {
        const b = board.slice();
        let changed = false;
        let gained = 0;
        for (let i = 0; i < 4; i++) {
            const idxs = [];
            for (let j = 0; j < 4; j++) {
                if (dir === "L") idxs.push(i * 4 + j);
                else if (dir === "R") idxs.push(i * 4 + (3 - j));
                else if (dir === "U") idxs.push(j * 4 + i);
                else idxs.push((3 - j) * 4 + i);
            }
            const orig = idxs.map(k => b[k]);
            const res = slideLine(orig);
            gained += res.gained;
            for (let j = 0; j < 4; j++) {
                if (b[idxs[j]] !== res.line[j]) changed = true;
                b[idxs[j]] = res.line[j];
            }
        }
        if (changed) {
            score += gained;
            if (score > best) { best = score; Config.setWidgetData("mini2048_best", best); }
            addTile(b);
            board = b;
            for (let i = 0; i < 16; i++) if (b[i] >= 2048) { won2048 = true; break; }
            gameOver = !canMove(b);
            persistBoard();
        } else {
            gameOver = !canMove(b);
        }
    }

    function tileColor(v) {
        if (v === 0) return Theme.alpha(Theme.surface_variant, 0.5);
        if (v <= 4) return Theme.alpha(Theme.primary, 0.22);
        if (v <= 16) return Theme.alpha(Theme.color6, 0.35);
        if (v <= 64) return Theme.alpha(Theme.secondary, 0.45);
        if (v <= 256) return Theme.alpha(Theme.warning, 0.55);
        return Theme.primary;
    }

    Component.onCompleted: {
        const saved = Config.getWidgetData("mini2048_state", null);
        if (saved && Array.isArray(saved.board) && saved.board.length === 16) {
            board = saved.board.slice();
            score = Math.max(0, Number(saved.score) || 0);
            gameOver = !canMove(board);
        } else {
            newGame();
        }
    }

    headerActions: [
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: (keyScope.activeFocus ? "⌨ " : "") + root.score + " / " + root.best
            color: keyScope.activeFocus ? Theme.success : Theme.primary
            font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true; rightPadding: 4
        }
    ]

    FocusScope {
        id: keyScope
        anchors.fill: parent

        HoverHandler { id: boardHover }

        Keys.onPressed: (ev) => {
            if (ev.key === Qt.Key_Left || ev.key === Qt.Key_A || ev.key === Qt.Key_H) {
                root.move("L"); ev.accepted = true;
            } else if (ev.key === Qt.Key_Right || ev.key === Qt.Key_D || ev.key === Qt.Key_L) {
                root.move("R"); ev.accepted = true;
            } else if (ev.key === Qt.Key_Up || ev.key === Qt.Key_W || ev.key === Qt.Key_K) {
                root.move("U"); ev.accepted = true;
            } else if (ev.key === Qt.Key_Down || ev.key === Qt.Key_S || ev.key === Qt.Key_J) {
                root.move("D"); ev.accepted = true;
            } else if (ev.key === Qt.Key_R) {
                root.newGame(); ev.accepted = true;
            } else if (ev.key === Qt.Key_Escape) {
                keyScope.focus = false; ev.accepted = true;
            }
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 10
            spacing: 6

            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                color: "transparent"
                radius: 4
                border.width: keyScope.activeFocus ? 1.5 : 0
                border.color: Theme.primary

                GridLayout {
                    anchors.fill: parent
                    anchors.margins: keyScope.activeFocus ? 3 : 0
                    columns: 4
                    columnSpacing: 4
                    rowSpacing: 4

                    Repeater {
                        model: 16
                        delegate: Rectangle {
                            id: tile
                            required property int index
                            readonly property int val: root.board[index] || 0
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            radius: 4
                            color: root.tileColor(val)
                            border.width: 1; border.color: val > 0 ? Theme.outline : Theme.outline_variant
                            Text {
                                anchors.centerIn: parent
                                visible: tile.val > 0
                                text: String(tile.val)
                                color: Theme.foreground
                                font.family: Theme.fontFamily
                                font.pixelSize: tile.val >= 1024 ? 11 : (tile.val >= 128 ? 13 : 15)
                                font.bold: true
                            }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: keyScope.forceActiveFocus() }
                        }
                    }
                }

                Rectangle {
                    visible: root.gameOver
                    anchors.centerIn: parent
                    width: g2048Col.implicitWidth + 24
                    height: g2048Col.implicitHeight + 16
                    radius: Config.cornerRadius
                    color: Theme.alpha(Theme.surface, 0.94)
                    border.width: 1; border.color: root.won2048 ? Theme.success : Theme.error
                    Column {
                        id: g2048Col; anchors.centerIn: parent; spacing: 2
                        Text { anchors.horizontalCenter: parent.horizontalCenter; text: root.won2048 ? "2048! NO MOVES" : "GAME OVER"; color: root.won2048 ? Theme.success : Theme.error; font.family: Theme.fontFamily; font.pixelSize: 11; font.bold: true }
                        Text { anchors.horizontalCenter: parent.horizontalCenter; text: "Click to start new game"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 9 }
                    }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { keyScope.forceActiveFocus(); root.newGame(); } }
                }
            }

            RowLayout {
                Layout.fillWidth: true; spacing: 4
                Rectangle {
                    width: 44; height: 24; radius: 4; color: ngM.containsMouse ? Theme.surface_variant : "transparent"; border.width: 1; border.color: Theme.outline_variant
                    Text { anchors.centerIn: parent; text: "New"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 9 }
                    MouseArea { id: ngM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { keyScope.forceActiveFocus(); root.newGame(); } }
                }
                Repeater {
                    model: [{ g: "←", d: "L" }, { g: "↑", d: "U" }, { g: "↓", d: "D" }, { g: "→", d: "R" }]
                    delegate: Rectangle {
                        id: mB
                        required property var modelData
                        Layout.fillWidth: true; height: 24; radius: 4
                        color: mM.containsMouse ? Theme.primary : Theme.surface_variant; border.width: 1; border.color: Theme.outline_variant
                        Text { anchors.centerIn: parent; text: mB.modelData.g; color: mM.containsMouse ? Theme.on_primary : Theme.foreground; font.bold: true }
                        MouseArea { id: mM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { keyScope.forceActiveFocus(); root.move(mB.modelData.d); } }
                    }
                }
            }
        }
    }
}
