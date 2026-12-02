import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

WidgetFrame {
    id: root
    widgetId: "analog"
    title: "ANALOG CLOCK"
    icon: "󱑆"
    minWidth: 190; minHeight: 196; maxWidth: 420; maxHeight: 420
    compactWidth: 224; compactHeight: 228; expandedWidth: 300; expandedHeight: 304

    readonly property var cfg: {
        const d = Config.desktopWidgetData && Config.desktopWidgetData["analog_cfg"];
        return (d && typeof d === "object") ? d : ({ showSeconds: true, showNumerals: true });
    }
    readonly property bool showSeconds: cfg.showSeconds !== false
    readonly property bool showNumerals: cfg.showNumerals !== false

    property date now: new Date()

    Timer {
        interval: root.showSeconds ? 1000 : 15000
        running: root.visible && !ShellState.screenLocked
        repeat: true
        onTriggered: { root.now = new Date(); clockCanvas.requestPaint(); }
    }

    onShowSecondsChanged: clockCanvas.requestPaint()
    onShowNumeralsChanged: clockCanvas.requestPaint()

    Item {
        anchors.fill: parent
        anchors.margins: 12

        Canvas {
            id: clockCanvas
            anchors.centerIn: parent
            width: Math.max(96, Math.min(parent.width, parent.height))
            height: width

            onPaint: {
                const ctx = getContext("2d");
                ctx.clearRect(0, 0, width, height);
                const cx = width / 2, cy = height / 2, r = width / 2 - 6;

                ctx.strokeStyle = Theme.outline_variant;
                ctx.lineWidth = 1.5;
                ctx.beginPath(); ctx.arc(cx, cy, r, 0, Math.PI * 2); ctx.stroke();

                for (let i = 0; i < 60; i++) {
                    const ang = (i / 60) * Math.PI * 2 - Math.PI / 2;
                    const major = (i % 5 === 0);
                    const len = major ? 8 : 3;
                    ctx.strokeStyle = major ? Theme.foreground : Theme.outline;
                    ctx.lineWidth = major ? 2 : 1;
                    ctx.beginPath();
                    ctx.moveTo(cx + Math.cos(ang) * (r - len), cy + Math.sin(ang) * (r - len));
                    ctx.lineTo(cx + Math.cos(ang) * (r - 1), cy + Math.sin(ang) * (r - 1));
                    ctx.stroke();
                }

                if (root.showNumerals) {
                    ctx.fillStyle = Theme.on_surface_variant;
                    ctx.font = "bold 10px monospace";
                    ctx.textAlign = "center";
                    ctx.textBaseline = "middle";
                    const nums = [{ n: "12", a: -Math.PI/2 }, { n: "3", a: 0 }, { n: "6", a: Math.PI/2 }, { n: "9", a: Math.PI }];
                    for (let i = 0; i < nums.length; i++) {
                        ctx.fillText(nums[i].n, cx + Math.cos(nums[i].a) * (r - 19), cy + Math.sin(nums[i].a) * (r - 19));
                    }
                }

                const h = root.now.getHours() % 12;
                const m = root.now.getMinutes();
                const s = root.now.getSeconds();

                const hAng = ((h + m / 60) / 12) * Math.PI * 2 - Math.PI / 2;
                const mAng = ((m + s / 60) / 60) * Math.PI * 2 - Math.PI / 2;
                const sAng = (s / 60) * Math.PI * 2 - Math.PI / 2;

                ctx.lineCap = "round";
                ctx.strokeStyle = Theme.foreground;
                ctx.lineWidth = 3.2;
                ctx.beginPath(); ctx.moveTo(cx, cy); ctx.lineTo(cx + Math.cos(hAng) * (r * 0.50), cy + Math.sin(hAng) * (r * 0.50)); ctx.stroke();

                ctx.lineWidth = 2.2;
                ctx.beginPath(); ctx.moveTo(cx, cy); ctx.lineTo(cx + Math.cos(mAng) * (r * 0.74), cy + Math.sin(mAng) * (r * 0.74)); ctx.stroke();

                if (root.showSeconds) {
                    ctx.strokeStyle = Theme.primary;
                    ctx.lineWidth = 1.4;
                    ctx.beginPath();
                    ctx.moveTo(cx - Math.cos(sAng) * 10, cy - Math.sin(sAng) * 10);
                    ctx.lineTo(cx + Math.cos(sAng) * (r * 0.80), cy + Math.sin(sAng) * (r * 0.80));
                    ctx.stroke();
                }

                ctx.fillStyle = Theme.primary;
                ctx.beginPath(); ctx.arc(cx, cy, 3.5, 0, Math.PI * 2); ctx.fill();
            }
            Component.onCompleted: requestPaint()
        }
    }
}
