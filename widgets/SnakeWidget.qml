import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

WidgetFrame {
    id: root
    widgetId: "snake"
    title: "MINI SNAKE"
    icon: "󰊗"
    minWidth: 230; minHeight: 248; maxWidth: 420; maxHeight: 460
    compactWidth: 268; compactHeight: 286; expandedWidth: 340; expandedHeight: 364

    readonly property int gridN: 12
    property var snake: [{ x: 5, y: 6 }, { x: 4, y: 6 }, { x: 3, y: 6 }]
    property var food: ({ x: 8, y: 6 })
    property int dirX: 1
    property int dirY: 0
    property bool playing: false
    property bool gameOver: false
    property int score: 0
    property int best: parseInt(Config.getWidgetData("snake_best", 0)) || 0

    wantsKeyboardFocus: keyScope.activeFocus || boardHover.hovered
    function releaseFocus() { keyScope.focus = false; }

    function resetGame() {
        snake = [{ x: 5, y: 6 }, { x: 4, y: 6 }, { x: 3, y: 6 }];
        dirX = 1; dirY = 0;
        score = 0; gameOver = false; playing = true;
        spawnFood();
        board.requestPaint();
    }

    function spawnFood() {
        for (let tries = 0; tries < 50; tries++) {
            const fx = Math.floor(Math.random() * gridN);
            const fy = Math.floor(Math.random() * gridN);
            let hit = false;
            for (let i = 0; i < snake.length; i++) if (snake[i].x === fx && snake[i].y === fy) hit = true;
            if (!hit) { food = { x: fx, y: fy }; return; }
        }
    }

    function setDir(dx, dy) {
        if (dx === -dirX && dy === -dirY) return;
        dirX = dx; dirY = dy;
        if (!playing && !gameOver) playing = true;
    }

    function tick() {
        const head = { x: (snake[0].x + dirX + gridN) % gridN, y: (snake[0].y + dirY + gridN) % gridN };
        for (let i = 0; i < snake.length; i++) {
            if (snake[i].x === head.x && snake[i].y === head.y) {
                playing = false; gameOver = true; board.requestPaint(); return;
            }
        }
        const next = [head].concat(snake);
        if (head.x === food.x && head.y === food.y) {
            score++;
            if (score > best) { best = score; Config.setWidgetData("snake_best", best); }
            spawnFood();
        } else {
            next.pop();
        }
        snake = next;
        board.requestPaint();
    }

    Timer { interval: 185; running: root.visible && root.playing; repeat: true; onTriggered: root.tick() }

    headerActions: [
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: (keyScope.activeFocus ? "⌨ " : "") + root.score + " (Best " + root.best + ")"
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
                root.setDir(-1, 0); ev.accepted = true;
            } else if (ev.key === Qt.Key_Right || ev.key === Qt.Key_D || ev.key === Qt.Key_L) {
                root.setDir(1, 0); ev.accepted = true;
            } else if (ev.key === Qt.Key_Up || ev.key === Qt.Key_W || ev.key === Qt.Key_K) {
                root.setDir(0, -1); ev.accepted = true;
            } else if (ev.key === Qt.Key_Down || ev.key === Qt.Key_S || ev.key === Qt.Key_J) {
                root.setDir(0, 1); ev.accepted = true;
            } else if (ev.key === Qt.Key_Space || ev.key === Qt.Key_Return || ev.key === Qt.Key_Enter) {
                if (root.gameOver) root.resetGame(); else root.playing = !root.playing;
                ev.accepted = true;
            } else if (ev.key === Qt.Key_R) {
                root.resetGame(); ev.accepted = true;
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
                border.width: keyScope.activeFocus ? 1.5 : 1
                border.color: keyScope.activeFocus ? Theme.primary : Theme.outline_variant
                radius: 3

                Canvas {
                    id: board
                    anchors.fill: parent
                    anchors.margins: 1
                    onPaint: {
                        const ctx = getContext("2d");
                        ctx.clearRect(0, 0, width, height);
                        const cw = width / root.gridN, ch = height / root.gridN;
                        ctx.fillStyle = Theme.alpha(Theme.surface_variant, 0.55);
                        ctx.fillRect(0, 0, width, height);

                        ctx.fillStyle = Theme.error;
                        ctx.fillRect(root.food.x * cw + 2, root.food.y * ch + 2, Math.max(2, cw - 4), Math.max(2, ch - 4));

                        for (let i = 0; i < root.snake.length; i++) {
                            ctx.fillStyle = i === 0 ? Theme.primary : Theme.alpha(Theme.primary, 0.72);
                            ctx.fillRect(root.snake[i].x * cw + 1, root.snake[i].y * ch + 1, Math.max(2, cw - 2), Math.max(2, ch - 2));
                        }
                    }
                    Component.onCompleted: requestPaint()
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        keyScope.forceActiveFocus();
                        if (root.gameOver) root.resetGame();
                        else if (!root.playing) root.playing = true;
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true; spacing: 4
                Rectangle {
                    Layout.fillWidth: true; height: 24; radius: 4
                    color: Theme.alpha(Theme.primary, 0.2); border.width: 1; border.color: Theme.primary
                    Text { anchors.centerIn: parent; text: root.gameOver ? "Retry" : (root.playing ? "Pause" : "Play (WASD)"); color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true }
                    MouseArea {
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            keyScope.forceActiveFocus();
                            if (root.gameOver) root.resetGame(); else root.playing = !root.playing;
                        }
                    }
                }
                Repeater {
                    model: [{ g: "←", dx: -1, dy: 0 }, { g: "↑", dx: 0, dy: -1 }, { g: "↓", dx: 0, dy: 1 }, { g: "→", dx: 1, dy: 0 }]
                    delegate: Rectangle {
                        id: dB
                        required property var modelData
                        width: 26; height: 24; radius: 4
                        color: dM.containsMouse ? Theme.primary : Theme.surface_variant; border.width: 1; border.color: Theme.outline_variant
                        Text { anchors.centerIn: parent; text: dB.modelData.g; color: dM.containsMouse ? Theme.on_primary : Theme.foreground; font.bold: true }
                        MouseArea { id: dM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { keyScope.forceActiveFocus(); root.setDir(dB.modelData.dx, dB.modelData.dy); } }
                    }
                }
            }
        }
    }
}
