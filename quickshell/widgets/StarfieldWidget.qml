import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

WidgetFrame {
    id: root
    widgetId: "starfield"
    title: "STARFIELD"
    icon: "󰓎"
    minWidth: 220; minHeight: 156; maxWidth: 520; maxHeight: 400
    compactWidth: 276; compactHeight: 184; expandedWidth: 372; expandedHeight: 272

    readonly property real warpSpeed: {
        const d = Config.desktopWidgetData && Config.desktopWidgetData["starfield_cfg"];
        return Math.max(1, Math.min(10, parseInt(d && d.speed) || 4)) * 0.008;
    }

    property bool active: true
    property var stars: []

    function initStars() {
        const arr = [];
        for (let i = 0; i < 65; i++) {
            arr.push({ x: (Math.random() - 0.5) * 2, y: (Math.random() - 0.5) * 2, z: Math.random() });
        }
        stars = arr;
    }

    Timer {
        interval: 40
        running: root.visible && root.isStackTop && root.active && !ShellState.screenLocked
        repeat: true
        onTriggered: {
            if (root.stars.length === 0) root.initStars();
            for (let i = 0; i < root.stars.length; i++) {
                root.stars[i].z -= root.warpSpeed;
                if (root.stars[i].z <= 0.02) {
                    root.stars[i].x = (Math.random() - 0.5) * 2;
                    root.stars[i].y = (Math.random() - 0.5) * 2;
                    root.stars[i].z = 1.0;
                }
            }
            starCanvas.requestPaint();
        }
    }

    Component.onCompleted: initStars()

    headerActions: [
        Rectangle {
            width: 22; height: 20; radius: 3; anchors.verticalCenter: parent.verticalCenter
            color: pM.containsMouse ? Theme.surface_variant : "transparent"
            Text { anchors.centerIn: parent; text: root.active ? "󰏤" : "󰐊"; color: Theme.primary; font.family: Theme.fontFamily; font.pixelSize: 11 }
            MouseArea { id: pM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.active = !root.active }
        }
    ]

    Canvas {
        id: starCanvas
        anchors.fill: parent
        anchors.margins: 8
        onPaint: {
            const ctx = getContext("2d");
            ctx.fillStyle = Theme.alpha(Theme.background, 0.35);
            ctx.fillRect(0, 0, width, height);
            const cx = width / 2, cy = height / 2;
            for (let i = 0; i < root.stars.length; i++) {
                const s = root.stars[i];
                const sx = cx + (s.x / s.z) * cx;
                const sy = cy + (s.y / s.z) * cy;
                const sz = Math.max(1, (1 - s.z) * 3.2);
                ctx.fillStyle = (i % 3 === 0) ? Theme.primary : Theme.foreground;
                ctx.fillRect(sx, sy, sz, sz);
            }
        }
    }
}
