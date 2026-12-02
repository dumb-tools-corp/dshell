import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

WidgetFrame {
    id: root
    widgetId: "life"
    title: "CONWAY'S LIFE"
    icon: "󰕮"
    minWidth: 225; minHeight: 200; maxWidth: 480; maxHeight: 440
    compactWidth: 276; compactHeight: 240; expandedWidth: 360; expandedHeight: 320

    readonly property int speedMs: {
        const d = Config.desktopWidgetData && Config.desktopWidgetData["life_cfg"];
        return Math.max(80, Math.min(800, parseInt(d && d.speedMs) || 180));
    }

    readonly property int cols: 24
    readonly property int rows: 16
    property var grid: []
    property bool playing: true
    property int gen: 0

    function randomize() {
        const g = [];
        for (let i = 0; i < cols * rows; i++) g.push(Math.random() < 0.28 ? 1 : 0);
        grid = g;
        gen = 0;
        lifeCanvas.requestPaint();
    }

    function clearGrid() {
        const g = [];
        for (let i = 0; i < cols * rows; i++) g.push(0);
        grid = g;
        gen = 0;
        lifeCanvas.requestPaint();
    }

    function step() {
        if (grid.length !== cols * rows) { randomize(); return; }
        const next = new Array(cols * rows);
        for (let y = 0; y < rows; y++) {
            for (let x = 0; x < cols; x++) {
                let n = 0;
                for (let dy = -1; dy <= 1; dy++) {
                    for (let dx = -1; dx <= 1; dx++) {
                        if (dx === 0 && dy === 0) continue;
                        const nx = (x + dx + cols) % cols;
                        const ny = (y + dy + rows) % rows;
                        n += grid[ny * cols + nx];
                    }
                }
                const cur = grid[y * cols + x];
                next[y * cols + x] = (cur === 1) ? ((n === 2 || n === 3) ? 1 : 0) : (n === 3 ? 1 : 0);
            }
        }
        grid = next;
        gen++;
        lifeCanvas.requestPaint();
    }

    Timer { interval: root.speedMs; running: root.visible && root.isStackTop && root.playing && !ShellState.screenLocked; repeat: true; onTriggered: root.step() }
    Component.onCompleted: randomize()

    headerActions: [
        Text { anchors.verticalCenter: parent.verticalCenter; text: "G" + root.gen; color: Theme.outline; font.family: Theme.fontFamily; font.pixelSize: 9; rightPadding: 4 }
    ]

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 10
        spacing: 8

        Canvas {
            id: lifeCanvas
            Layout.fillWidth: true
            Layout.fillHeight: true
            onPaint: {
                const ctx = getContext("2d");
                ctx.clearRect(0, 0, width, height);
                const cw = width / root.cols, ch = height / root.rows;
                ctx.fillStyle = Theme.alpha(Theme.surface_variant, 0.55);
                ctx.fillRect(0, 0, width, height);
                ctx.fillStyle = Theme.primary;
                for (let y = 0; y < root.rows; y++) {
                    for (let x = 0; x < root.cols; x++) {
                        if (root.grid[y * root.cols + x]) {
                            ctx.fillRect(x * cw + 1, y * ch + 1, Math.max(1, cw - 2), Math.max(1, ch - 2));
                        }
                    }
                }
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.CrossCursor
                onClicked: (m) => {
                    const x = Math.max(0, Math.min(root.cols - 1, Math.floor(m.x / (width / root.cols))));
                    const y = Math.max(0, Math.min(root.rows - 1, Math.floor(m.y / (height / root.rows))));
                    const next = root.grid.slice();
                    next[y * root.cols + x] = next[y * root.cols + x] ? 0 : 1;
                    root.grid = next;
                    lifeCanvas.requestPaint();
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true; spacing: 5
            Rectangle {
                Layout.fillWidth: true; height: 24; radius: 4
                color: root.playing ? Theme.alpha(Theme.warning, 0.2) : Theme.alpha(Theme.primary, 0.2)
                border.width: 1; border.color: root.playing ? Theme.warning : Theme.primary
                Text { anchors.centerIn: parent; text: root.playing ? "Pause" : "Play"; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.playing = !root.playing }
            }
            Rectangle {
                width: 44; height: 24; radius: 4; color: stM.containsMouse ? Theme.surface_variant : "transparent"; border.width: 1; border.color: Theme.outline_variant
                Text { anchors.centerIn: parent; text: "Step"; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 9 }
                MouseArea { id: stM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.step() }
            }
            Rectangle {
                width: 50; height: 24; radius: 4; color: rnM.containsMouse ? Theme.surface_variant : "transparent"; border.width: 1; border.color: Theme.outline_variant
                Text { anchors.centerIn: parent; text: "Seed"; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 9 }
                MouseArea { id: rnM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.randomize() }
            }
            Rectangle {
                width: 44; height: 24; radius: 4; color: clM.containsMouse ? Theme.surface_variant : "transparent"; border.width: 1; border.color: Theme.outline_variant
                Text { anchors.centerIn: parent; text: "Clr"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 9 }
                MouseArea { id: clM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.clearGrid() }
            }
        }
    }
}
