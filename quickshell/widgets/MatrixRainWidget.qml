import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

WidgetFrame {
    id: root
    widgetId: "matrixrain"
    title: "MATRIX RAIN"
    icon: "󰆍"
    minWidth: 215; minHeight: 170; maxWidth: 520; maxHeight: 460
    compactWidth: 268; compactHeight: 206; expandedWidth: 360; expandedHeight: 296

    readonly property int speedMs: {
        const d = Config.desktopWidgetData && Config.desktopWidgetData["matrixrain_cfg"];
        return Math.max(45, Math.min(200, parseInt(d && d.speedMs) || 85));
    }

    property bool active: true
    property var drops: []
    readonly property string charset: "01アイウエオカキクケコサシスセソタチツテトナニヌネノ"

    Timer {
        interval: root.speedMs
        running: root.visible && root.isStackTop && root.active && !ShellState.screenLocked
        repeat: true
        onTriggered: rainCanvas.requestPaint()
    }

    headerActions: [
        Rectangle {
            width: 22; height: 20; radius: 3; anchors.verticalCenter: parent.verticalCenter
            color: pM.containsMouse ? Theme.surface_variant : "transparent"
            Text { anchors.centerIn: parent; text: root.active ? "󰏤" : "󰐊"; color: Theme.primary; font.family: Theme.fontFamily; font.pixelSize: 11 }
            MouseArea { id: pM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.active = !root.active }
        }
    ]

    Canvas {
        id: rainCanvas
        anchors.fill: parent
        anchors.margins: 8

        onPaint: {
            const ctx = getContext("2d");
            const fontSize = 12;
            const cols = Math.max(4, Math.floor(width / fontSize));
            if (root.drops.length !== cols) {
                const arr = [];
                for (let i = 0; i < cols; i++) arr.push(Math.floor(Math.random() * 20));
                root.drops = arr;
                ctx.fillStyle = Theme.background;
                ctx.fillRect(0, 0, width, height);
            }

            ctx.fillStyle = Theme.alpha(Theme.background, 0.16);
            ctx.fillRect(0, 0, width, height);
            ctx.font = "bold " + fontSize + "px monospace";

            for (let i = 0; i < cols; i++) {
                const ch = root.charset[Math.floor(Math.random() * root.charset.length)];
                const y = root.drops[i] * fontSize;
                ctx.fillStyle = (Math.random() > 0.85) ? Theme.foreground : Theme.primary;
                ctx.fillText(ch, i * fontSize, y);
                if (y > height && Math.random() > 0.96) root.drops[i] = 0;
                else root.drops[i]++;
            }
        }
    }
}
