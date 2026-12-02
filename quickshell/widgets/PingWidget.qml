import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import ".."

WidgetFrame {
    id: root
    widgetId: "ping"
    title: "LATENCY"
    icon: "󰀂"
    minWidth: 220; minHeight: 132; maxWidth: 440; maxHeight: 300
    compactWidth: 272; compactHeight: 152; expandedWidth: 360; expandedHeight: 236

    readonly property var cfg: {
        const d = Config.desktopWidgetData && Config.desktopWidgetData["ping_cfg"];
        return (d && typeof d === "object") ? d : ({ host: "1.1.1.1", intervalSec: 5 });
    }
    readonly property string targetHost: String(cfg.host || "1.1.1.1").trim().replace(/[^a-zA-Z0-9.:_-]/g, "") || "1.1.1.1"
    readonly property int intervalMs: Math.max(2, parseInt(cfg.intervalSec) || 5) * 1000

    property bool probed: false
    property real lastMs: -1
    property var hist: []

    onTargetHostChanged: {
        probed = false;
        lastMs = -1;
        hist = [];
        pingCanvas.requestPaint();
        if (!pingProc.running) pingProc.running = true;
    }

    Process {
        id: pingProc
        command: ["ping", "-c", "1", "-W", "2", "--", root.targetHost]
        stdout: StdioCollector {
            onStreamFinished: {
                root.probed = true;
                const m = text.match(/time=([0-9.]+)/);
                const val = m ? parseFloat(m[1]) : -1;
                root.lastMs = val;
                const h = root.hist.slice(-24);
                h.push(val >= 0 ? val : 0);
                root.hist = h;
                pingCanvas.requestPaint();
            }
        }
    }

    Timer { interval: root.intervalMs; running: root.visible && root.isStackTop; repeat: true; onTriggered: if (!pingProc.running) pingProc.running = true }
    Component.onCompleted: pingProc.running = true

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 6

        RowLayout {
            Layout.fillWidth: true
            Text {
                text: !root.probed ? "Pinging…" : (root.lastMs >= 0 ? (root.lastMs.toFixed(1) + " ms") : "Offline")
                color: !root.probed ? Theme.on_surface_variant : (root.lastMs < 0 ? Theme.error : (root.lastMs > 120 ? Theme.warning : Theme.success))
                font.family: Theme.fontFamily; font.pixelSize: 20; font.bold: true
            }
            Item { Layout.fillWidth: true }
            Text { text: root.targetHost; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 10 }
        }

        Canvas {
            id: pingCanvas
            Layout.fillWidth: true
            Layout.fillHeight: true
            onPaint: {
                const ctx = getContext("2d");
                ctx.clearRect(0, 0, width, height);
                if (root.hist.length < 2) return;
                let mx = 20;
                for (let i = 0; i < root.hist.length; i++) mx = Math.max(mx, root.hist[i]);
                ctx.strokeStyle = Theme.primary; ctx.lineWidth = 2; ctx.beginPath();
                for (let i = 0; i < root.hist.length; i++) {
                    const x = (i / (root.hist.length - 1)) * width;
                    const y = height - 4 - (root.hist[i] / mx) * (height - 8);
                    if (i === 0) ctx.moveTo(x, y); else ctx.lineTo(x, y);
                }
                ctx.stroke();
            }
        }
    }
}
