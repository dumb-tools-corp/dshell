import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import ".."

WidgetFrame {
    id: root
    widgetId: "diskio"
    title: "DISK I/O"
    icon: "󰋊"
    minWidth: 225; minHeight: 132; maxWidth: 460; maxHeight: 320
    compactWidth: 280; compactHeight: 150; expandedWidth: 364; expandedHeight: 244

    property real readMbps: 0
    property real writeMbps: 0
    property double prevReadSec: -1
    property double prevWriteSec: -1
    property var readHist: []
    property var writeHist: []

    Process {
        id: ioProc
        command: ["sh", "-c", "awk '$3 ~ /^(nvme[0-9]+n[0-9]+|sd[a-z]+|vd[a-z]+)$/ {r+=$6; w+=$10} END{printf \"%.0f %.0f\\n\", r, w}' /proc/diskstats"]
        stdout: StdioCollector {
            onStreamFinished: {
                const p = text.trim().split(/\s+/);
                if (p.length < 2) return;
                const r = parseFloat(p[0]) || 0;
                const w = parseFloat(p[1]) || 0;
                if (root.prevReadSec >= 0) {
                    const dr = Math.max(0, r - root.prevReadSec) * 512.0 / 1048576.0 / 2.0;
                    const dw = Math.max(0, w - root.prevWriteSec) * 512.0 / 1048576.0 / 2.0;
                    root.readMbps = dr;
                    root.writeMbps = dw;
                    const rh = root.readHist.slice(-29); rh.push(dr); root.readHist = rh;
                    const wh = root.writeHist.slice(-29); wh.push(dw); root.writeHist = wh;
                    ioCanvas.requestPaint();
                }
                root.prevReadSec = r;
                root.prevWriteSec = w;
            }
        }
    }

    Timer { interval: 2000; running: root.visible && root.isStackTop; repeat: true; onTriggered: if (!ioProc.running) ioProc.running = true }
    Component.onCompleted: ioProc.running = true

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 6

        RowLayout {
            Layout.fillWidth: true
            Text { text: "R " + root.readMbps.toFixed(1) + " MB/s"; color: Theme.primary; font.family: Theme.fontFamily; font.pixelSize: 12; font.bold: true }
            Item { Layout.fillWidth: true }
            Text { text: "W " + root.writeMbps.toFixed(1) + " MB/s"; color: Theme.secondary; font.family: Theme.fontFamily; font.pixelSize: 12; font.bold: true }
        }

        Canvas {
            id: ioCanvas
            Layout.fillWidth: true
            Layout.fillHeight: true
            onPaint: {
                const ctx = getContext("2d");
                ctx.clearRect(0, 0, width, height);
                let mx = 1.0;
                for (let i = 0; i < root.readHist.length; i++) mx = Math.max(mx, root.readHist[i], root.writeHist[i] || 0);
                function drawSeries(arr, col) {
                    if (arr.length < 2) return;
                    ctx.strokeStyle = col; ctx.lineWidth = 2; ctx.beginPath();
                    for (let i = 0; i < arr.length; i++) {
                        const x = (i / (arr.length - 1)) * width;
                        const y = height - 4 - (arr[i] / mx) * (height - 8);
                        if (i === 0) ctx.moveTo(x, y); else ctx.lineTo(x, y);
                    }
                    ctx.stroke();
                }
                drawSeries(root.readHist, Theme.primary);
                drawSeries(root.writeHist, Theme.secondary);
            }
        }
    }
}
