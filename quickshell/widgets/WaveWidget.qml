import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

WidgetFrame {
    id: root
    widgetId: "waveart"
    title: "HARMONIC WAVE"
    icon: "󰺢"
    minWidth: 225; minHeight: 150; maxWidth: 520; maxHeight: 380
    compactWidth: 280; compactHeight: 176; expandedWidth: 376; expandedHeight: 264

    readonly property string waveMode: {
        const d = Config.desktopWidgetData && Config.desktopWidgetData["waveart_cfg"];
        return (d && d.mode) ? String(d.mode) : "Harmonic";
    }
    onWaveModeChanged: waveCanvas.requestPaint()

    property bool active: true
    property real phase: 0

    Timer {
        interval: 45
        running: root.visible && root.isStackTop && root.active && !ShellState.screenLocked
        repeat: true
        onTriggered: { root.phase += 0.09; waveCanvas.requestPaint(); }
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
        id: waveCanvas
        anchors.fill: parent
        anchors.margins: 10

        onPaint: {
            const ctx = getContext("2d");
            ctx.clearRect(0, 0, width, height);
            const mid = height / 2;

            if (root.waveMode === "Lissajous") {
                const rx = width * 0.42, ry = height * 0.42;
                ctx.strokeStyle = Theme.primary; ctx.lineWidth = 2; ctx.beginPath();
                for (let i = 0; i <= 240; i++) {
                    const t = (i / 240) * Math.PI * 2;
                    const x = width / 2 + Math.sin(3 * t + root.phase) * rx;
                    const y = mid + Math.sin(2 * t) * ry;
                    if (i === 0) ctx.moveTo(x, y); else ctx.lineTo(x, y);
                }
                ctx.stroke();
                return;
            }

            if (root.waveMode === "Pulse") {
                const bars = 24;
                const bw = width / bars;
                for (let i = 0; i < bars; i++) {
                    const amp = Math.abs(Math.sin(root.phase + i * 0.42) * Math.cos(root.phase * 0.6 - i * 0.2));
                    const bh = Math.max(4, amp * (height - 12));
                    ctx.fillStyle = (i % 2 === 0) ? Theme.primary : Theme.secondary;
                    ctx.fillRect(i * bw + 2, mid - bh / 2, Math.max(2, bw - 4), bh);
                }
                return;
            }

            // Harmonic multi-wave
            const cols = [Theme.primary, Theme.secondary, Theme.color6];
            for (let w = 0; w < 3; w++) {
                ctx.strokeStyle = cols[w];
                ctx.lineWidth = w === 0 ? 2.2 : 1.3;
                ctx.beginPath();
                for (let x = 0; x <= width; x += 3) {
                    const nx = x / Math.max(1, width);
                    const env = Math.sin(nx * Math.PI);
                    const y = mid + Math.sin(nx * (6 + w * 3) + root.phase * (1 + w * 0.35)) * (height * 0.34) * env;
                    if (x === 0) ctx.moveTo(x, y); else ctx.lineTo(x, y);
                }
                ctx.stroke();
            }
        }
        Component.onCompleted: requestPaint()
    }
}
