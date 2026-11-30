import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

WidgetFrame {
    id: root
    widgetId: "moon"
    title: "MOON PHASE"
    icon: "󰖔"
    minWidth: 215; minHeight: 150; maxWidth: 420; maxHeight: 320
    compactWidth: 256; compactHeight: 176; expandedWidth: 332; expandedHeight: 244

    // Synodic month calculation relative to known new moon (2000-01-06 18:14 UTC)
    property date now: new Date()
    readonly property real synodicDays: 29.53058867
    readonly property real cyclePhase: {
        const refMs = Date.UTC(2000, 0, 6, 18, 14, 0);
        const days = (now.getTime() - refMs) / 86400000.0;
        let p = (days % synodicDays) / synodicDays;
        if (p < 0) p += 1;
        return p; // 0=New, 0.5=Full
    }
    readonly property int illumination: Math.round((1 - Math.cos(cyclePhase * Math.PI * 2)) / 2 * 100)
    readonly property int daysToFull: {
        let diff = 0.5 - cyclePhase;
        if (diff < 0) diff += 1;
        return Math.round(diff * synodicDays);
    }
    readonly property string phaseName: {
        const p = cyclePhase;
        if (p < 0.03 || p > 0.97) return "New Moon";
        if (p < 0.22) return "Waxing Crescent";
        if (p < 0.28) return "First Quarter";
        if (p < 0.47) return "Waxing Gibbous";
        if (p < 0.53) return "Full Moon";
        if (p < 0.72) return "Waning Gibbous";
        if (p < 0.78) return "Last Quarter";
        return "Waning Crescent";
    }

    Timer { interval: 3600000; running: root.visible; repeat: true; onTriggered: { root.now = new Date(); moonCanvas.requestPaint(); } }

    RowLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 12

        Canvas {
            id: moonCanvas
            Layout.preferredWidth: 82
            Layout.preferredHeight: 82
            Layout.alignment: Qt.AlignVCenter
            onPaint: {
                const ctx = getContext("2d");
                ctx.clearRect(0, 0, width, height);
                const cx = width / 2, cy = height / 2, r = width / 2 - 4;
                const p = root.cyclePhase;

                // Dark disc
                ctx.fillStyle = Theme.surface_variant;
                ctx.beginPath(); ctx.arc(cx, cy, r, 0, Math.PI * 2); ctx.fill();

                // Illuminated half + terminator ellipse
                ctx.save();
                ctx.beginPath(); ctx.arc(cx, cy, r, 0, Math.PI * 2); ctx.clip();

                ctx.fillStyle = Theme.foreground;
                if (p < 0.5) {
                    // Waxing: right side lit
                    ctx.fillRect(cx, cy - r, r, r * 2);
                } else {
                    // Waning: left side lit
                    ctx.fillRect(cx - r, cy - r, r, r * 2);
                }

                const k = Math.cos(p * Math.PI * 2); // +1 new, 0 quarter, -1 full
                ctx.fillStyle = k > 0 ? Theme.surface_variant : Theme.foreground;
                ctx.beginPath();
                ctx.ellipse(cx - Math.abs(k) * r, cy - r, Math.abs(k) * r * 2, r * 2);
                ctx.fill();
                ctx.restore();

                ctx.strokeStyle = Theme.outline;
                ctx.lineWidth = 1.5;
                ctx.beginPath(); ctx.arc(cx, cy, r, 0, Math.PI * 2); ctx.stroke();
            }
            Component.onCompleted: requestPaint()
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 4

            Text {
                Layout.fillWidth: true
                text: root.phaseName
                elide: Text.ElideRight
                color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 13; font.bold: true
            }
            Text {
                text: root.illumination + "% illuminated"
                color: Theme.primary; font.family: Theme.fontFamily; font.pixelSize: 11; font.bold: true
            }
            Text {
                text: root.daysToFull === 0 ? "Full Moon tonight" : ("Full Moon in " + root.daysToFull + "d")
                color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 10
            }
            Text {
                text: "Day " + Math.round(root.cyclePhase * root.synodicDays) + " of 29.5"
                color: Theme.outline; font.family: Theme.fontFamily; font.pixelSize: 9
            }
        }
    }
}
