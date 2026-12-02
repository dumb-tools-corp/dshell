import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import ".."

WidgetFrame {
    id: root
    widgetId: "ram"
    title: "MEMORY & SWAP"
    icon: "󰘚"
    minWidth: 220; minHeight: 140; maxWidth: 460; maxHeight: 340
    compactWidth: 272; compactHeight: 164; expandedWidth: 356; expandedHeight: 244

    property real memTotalGb: 0
    property real memUsedGb: 0
    property real memCachedGb: 0
    property real swapTotalGb: 0
    property real swapUsedGb: 0
    readonly property real memPct: memTotalGb > 0 ? Math.min(1, memUsedGb / memTotalGb) : 0
    readonly property real swapPct: swapTotalGb > 0 ? Math.min(1, swapUsedGb / swapTotalGb) : 0

    Process {
        id: memProc
        command: ["sh", "-c", "awk '/MemTotal:|MemAvailable:|Cached:|SwapTotal:|SwapFree:/ {print $1,$2}' /proc/meminfo"]
        stdout: StdioCollector {
            onStreamFinished: {
                const m = {};
                const lines = text.trim().split("\n");
                for (let i = 0; i < lines.length; i++) {
                    const p = lines[i].trim().split(/\s+/);
                    if (p.length >= 2) m[p[0]] = parseFloat(p[1]) || 0;
                }
                const mt = (m["MemTotal:"] || 0) / 1048576.0;
                const ma = (m["MemAvailable:"] || 0) / 1048576.0;
                const mc = (m["Cached:"] || 0) / 1048576.0;
                const st = (m["SwapTotal:"] || 0) / 1048576.0;
                const sf = (m["SwapFree:"] || 0) / 1048576.0;
                root.memTotalGb = mt;
                root.memUsedGb = Math.max(0, mt - ma);
                root.memCachedGb = mc;
                root.swapTotalGb = st;
                root.swapUsedGb = Math.max(0, st - sf);
                donut.requestPaint();
            }
        }
    }

    Timer { interval: 3000; running: root.visible && root.isStackTop; repeat: true; onTriggered: if (!memProc.running) memProc.running = true }
    Component.onCompleted: memProc.running = true

    RowLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 12

        Item {
            Layout.preferredWidth: 84
            Layout.preferredHeight: 84
            Layout.alignment: Qt.AlignVCenter

            Canvas {
                id: donut
                anchors.fill: parent
                onPaint: {
                    const ctx = getContext("2d");
                    ctx.clearRect(0, 0, width, height);
                    const cx = width / 2, cy = height / 2, r = width / 2 - 7;
                    ctx.lineWidth = 7; ctx.lineCap = "round";
                    ctx.strokeStyle = Theme.outline_variant;
                    ctx.beginPath(); ctx.arc(cx, cy, r, 0, Math.PI * 2); ctx.stroke();

                    ctx.strokeStyle = root.memPct > 0.85 ? Theme.error : (root.memPct > 0.7 ? Theme.warning : Theme.primary);
                    ctx.beginPath(); ctx.arc(cx, cy, r, -Math.PI / 2, -Math.PI / 2 + Math.PI * 2 * root.memPct); ctx.stroke();
                }
            }

            Column {
                anchors.centerIn: parent
                Text { anchors.horizontalCenter: parent.horizontalCenter; text: Math.round(root.memPct * 100) + "%"; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 15; font.bold: true }
                Text { anchors.horizontalCenter: parent.horizontalCenter; text: "RAM"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 9 }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 6

            RowLayout {
                Layout.fillWidth: true
                Text { text: "Used"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 10 }
                Item { Layout.fillWidth: true }
                Text { text: root.memUsedGb.toFixed(1) + " / " + root.memTotalGb.toFixed(1) + " GiB"; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true }
            }
            RowLayout {
                Layout.fillWidth: true
                Text { text: "Cached"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 10 }
                Item { Layout.fillWidth: true }
                Text { text: root.memCachedGb.toFixed(1) + " GiB"; color: Theme.color6; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true }
            }
            RowLayout {
                Layout.fillWidth: true
                Text { text: "Swap"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 10 }
                Item { Layout.fillWidth: true }
                Text { text: root.swapTotalGb > 0 ? (root.swapUsedGb.toFixed(1) + " / " + root.swapTotalGb.toFixed(1) + " GiB") : "None"; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10 }
            }
            Rectangle {
                visible: root.swapTotalGb > 0
                Layout.fillWidth: true; height: 4; radius: 2; color: Theme.surface_variant
                Rectangle { width: parent.width * root.swapPct; height: parent.height; radius: 2; color: Theme.secondary }
            }
        }
    }
}
