import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

WidgetFrame {
    id: root
    widgetId: "dayarc"
    title: "WAKING DAY"
    icon: "󰖛"
    minWidth: 220; minHeight: 140; maxWidth: 440; maxHeight: 300
    compactWidth: 268; compactHeight: 160; expandedWidth: 344; expandedHeight: 228

    readonly property var cfg: {
        const d = Config.desktopWidgetData && Config.desktopWidgetData["dayarc_cfg"];
        return (d && typeof d === "object") ? d : ({ wakeHour: 7, sleepHour: 23 });
    }
    readonly property int wakeH: {
        const v = (cfg.wakeHour !== undefined && cfg.wakeHour !== null && cfg.wakeHour !== "") ? parseInt(cfg.wakeHour) : 7;
        return Math.max(0, Math.min(14, isNaN(v) ? 7 : v));
    }
    readonly property int sleepH: {
        const v = (cfg.sleepHour !== undefined && cfg.sleepHour !== null && cfg.sleepHour !== "") ? parseInt(cfg.sleepHour) : 23;
        return Math.max(wakeH + 4, Math.min(24, isNaN(v) ? 23 : v));
    }

    property date now: new Date()
    readonly property real curHour: now.getHours() + now.getMinutes() / 60.0
    readonly property real pct: Math.max(0, Math.min(1, (curHour - wakeH) / (sleepH - wakeH)))
    readonly property int remMinutes: Math.max(0, Math.round((sleepH - curHour) * 60))

    Timer { interval: 30000; running: root.visible && root.isStackTop; repeat: true; onTriggered: { root.now = new Date(); arcC.requestPaint(); } }
    onPctChanged: arcC.requestPaint()

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 6

        Canvas {
            id: arcC
            Layout.fillWidth: true
            Layout.fillHeight: true
            onPaint: {
                const ctx = getContext("2d");
                ctx.clearRect(0, 0, width, height);
                const r = Math.max(28, Math.min(width / 2 - 14, height - 16));
                const cx = width / 2, cy = height - 8;
                ctx.lineWidth = 7; ctx.lineCap = "round";

                ctx.strokeStyle = Theme.outline_variant;
                ctx.beginPath(); ctx.arc(cx, cy, r, Math.PI, Math.PI * 2); ctx.stroke();

                ctx.strokeStyle = root.pct > 0.85 ? Theme.warning : Theme.primary;
                ctx.beginPath(); ctx.arc(cx, cy, r, Math.PI, Math.PI + Math.PI * root.pct); ctx.stroke();

                const ang = Math.PI + Math.PI * root.pct;
                ctx.fillStyle = Theme.foreground;
                ctx.beginPath(); ctx.arc(cx + Math.cos(ang) * r, cy + Math.sin(ang) * r, 4.5, 0, Math.PI * 2); ctx.fill();
            }
            Component.onCompleted: requestPaint()
        }

        RowLayout {
            Layout.fillWidth: true
            Text { text: String(root.wakeH).padStart(2, "0") + ":00"; color: Theme.outline; font.family: Theme.fontFamily; font.pixelSize: 9 }
            Item { Layout.fillWidth: true }
            Text {
                text: root.remMinutes > 0
                    ? (Math.floor(root.remMinutes / 60) + "h " + (root.remMinutes % 60) + "m left (" + Math.round(root.pct * 100) + "%)")
                    : "Wind down"
                color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true
            }
            Item { Layout.fillWidth: true }
            Text { text: String(root.sleepH).padStart(2, "0") + ":00"; color: Theme.outline; font.family: Theme.fontFamily; font.pixelSize: 9 }
        }
    }
}
