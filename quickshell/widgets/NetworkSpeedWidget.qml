import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import ".."

WidgetFrame {
    id: root

    widgetId: "network"
    title: "NETWORK"
    icon: "󰛳"
    minWidth: 230
    minHeight: 132
    maxWidth: 520
    maxHeight: 360
    compactWidth: 280
    compactHeight: 146
    expandedWidth: 364
    expandedHeight: 256

    property string iface: "—"
    property string ipAddr: "—"
    property real rxBps: 0
    property real txBps: 0
    property real prevRx: -1
    property real prevTx: -1
    property var rxHist: []
    property var txHist: []

    function fmtRate(bps) {
        if (bps >= 1048576) return (bps / 1048576).toFixed(2) + " MB/s";
        if (bps >= 1024) return (bps / 1024).toFixed(1) + " KB/s";
        return Math.round(bps) + " B/s";
    }

    readonly property string netCmd:
        "ifc=$(ip route show default 2>/dev/null | awk '{print $5; exit}'); " +
        "ip=$(ip -4 -o addr show dev \"$ifc\" 2>/dev/null | awk '{print $4}' | cut -d/ -f1 | head -n1); " +
        "line=$(grep \"^ *${ifc}:\" /proc/net/dev 2>/dev/null); " +
        "printf '%s\\n%s\\n%s\\n' \"${ifc:-none}\" \"${ip:-offline}\" \"$line\""

    Process {
        id: netProc
        command: ["sh", "-c", root.netCmd]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.split("\n");
                root.iface = (lines[0] || "none").trim();
                root.ipAddr = (lines[1] || "offline").trim();
                const parts = (lines[2] || "").replace(/^[^:]+:/, "").trim().split(/\s+/);
                if (parts.length >= 9) {
                    const rx = Number(parts[0]) || 0;
                    const tx = Number(parts[8]) || 0;
                    if (root.prevRx >= 0) {
                        root.rxBps = Math.max(0, (rx - root.prevRx) / 2.0);
                        root.txBps = Math.max(0, (tx - root.prevTx) / 2.0);
                    }
                    root.prevRx = rx;
                    root.prevTx = tx;
                    const rh = root.rxHist.slice(-31); rh.push(root.rxBps); root.rxHist = rh;
                    const th = root.txHist.slice(-31); th.push(root.txBps); root.txHist = th;
                    if (netGraph.visible) netGraph.requestPaint();
                }
            }
        }
    }

    Timer {
        interval: 2000
        running: root.visible && root.isStackTop
        repeat: true
        onTriggered: if (!netProc.running) netProc.running = true
    }
    Component.onCompleted: netProc.running = true

    headerActions: [
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: root.iface
            color: Theme.outline
            font.family: Theme.fontFamily; font.pixelSize: 9; rightPadding: 4
        }
    ]

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            spacing: 10
            Rectangle {
                Layout.fillWidth: true; height: 48; radius: 4
                color: Theme.alpha(Theme.surface_variant, 0.7)
                border.width: 1; border.color: Theme.outline_variant
                Column {
                    anchors.centerIn: parent; spacing: 2
                    Text { anchors.horizontalCenter: parent.horizontalCenter; text: "󰇚 DOWN"; color: Theme.primary; font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true }
                    Text { anchors.horizontalCenter: parent.horizontalCenter; text: root.fmtRate(root.rxBps); color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 13; font.bold: true }
                }
            }
            Rectangle {
                Layout.fillWidth: true; height: 48; radius: 4
                color: Theme.alpha(Theme.surface_variant, 0.7)
                border.width: 1; border.color: Theme.outline_variant
                Column {
                    anchors.centerIn: parent; spacing: 2
                    Text { anchors.horizontalCenter: parent.horizontalCenter; text: "󰕒 UP"; color: Theme.secondary; font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true }
                    Text { anchors.horizontalCenter: parent.horizontalCenter; text: root.fmtRate(root.txBps); color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 13; font.bold: true }
                }
            }
        }

        // Dual sparkline when expanded/tall
        Rectangle {
            visible: root.expanded || root.isTall
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: 3
            color: Theme.alpha(Theme.surface_variant, 0.65)
            border.width: 1; border.color: Theme.outline_variant
            clip: true

            Canvas {
                id: netGraph
                anchors.fill: parent; anchors.margins: 4
                onPaint: {
                    const ctx = getContext("2d");
                    ctx.reset();
                    const rh = root.rxHist, th = root.txHist;
                    if (!rh || rh.length < 2) return;
                    let peak = 1024;
                    for (let i = 0; i < rh.length; i++) peak = Math.max(peak, rh[i], th[i] || 0);
                    const step = width / Math.max(1, rh.length - 1);
                    const drawLine = (arr, col) => {
                        ctx.beginPath();
                        for (let i = 0; i < arr.length; i++) {
                            const x = i * step;
                            const y = height - (arr[i] / peak) * (height - 4) - 2;
                            if (i === 0) ctx.moveTo(x, y); else ctx.lineTo(x, y);
                        }
                        ctx.strokeStyle = String(col);
                        ctx.lineWidth = 1.6;
                        ctx.stroke();
                    };
                    drawLine(rh, Theme.primary);
                    drawLine(th, Theme.secondary);
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Text { text: "IP  " + root.ipAddr; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 10 }
            Item { Layout.fillWidth: true }
            Text {
                text: "Copy IP"
                color: Theme.primary; font.family: Theme.fontFamily; font.pixelSize: 10
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { Quickshell.execDetached(["wl-copy", root.ipAddr]); Notify.status("Copied IP: " + root.ipAddr); } }
            }
        }
    }
}
