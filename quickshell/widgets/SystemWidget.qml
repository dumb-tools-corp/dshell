import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import ".."

// Upgraded size-aware & expandable CPU / System Monitor widget:
// Live CPU %, per-core bars, Canvas CPU history sparkline, temperature, RAM, Disk, uptime, top processes.
WidgetFrame {
    id: root

    widgetId: "system"
    title: "SYSTEM"
    icon: "󰍛"
    minWidth: 230
    minHeight: 136
    maxWidth: 640
    maxHeight: 540
    compactWidth: 292
    compactHeight: 158
    expandedWidth: 368
    expandedHeight: 344

    property real cpuPercent: 0
    property var corePercents: []
    property var cpuHistory: []
    property var prevTotal: null
    property var prevCores: ({})

    property real memPercent: 0
    property string memText: "—"
    property real diskPercent: 0
    property string diskText: "—"
    property real tempC: -1
    property string loadText: "—"
    property string uptimeText: "—"
    property var topProcs: []

    readonly property bool showSparkline: expanded || isTall || isWide
    readonly property bool showDetails: expanded || height >= 250
    onShowDetailsChanged: {
        if (showDetails && root.visible && root.isStackTop && !ShellState.screenLocked && !statsProc.running) {
            statsProc.running = true;
        }
    }

    function formatBytes(bytes) {
        const b = Number(bytes) || 0;
        const gb = b / (1024 * 1024 * 1024);
        if (gb >= 1) return gb.toFixed(gb >= 10 ? 1 : 2) + "G";
        return Math.round(b / (1024 * 1024)) + "M";
    }

    function formatUptime(secs) {
        const s = Math.max(0, Math.floor(Number(secs) || 0));
        const d = Math.floor(s / 86400);
        const h = Math.floor((s % 86400) / 3600);
        const m = Math.floor((s % 3600) / 60);
        if (d > 0) return d + "d " + h + "h";
        if (h > 0) return h + "h " + m + "m";
        return m + "m";
    }

    function usageColor(pct) {
        if (pct >= 85) return Theme.error;
        if (pct >= 65) return Theme.warning;
        return Theme.primary;
    }

    function parseSample(raw) {
        const sections = String(raw || "").split("\n===SEP===\n");
        if (sections.length < 4) return;

        // 0: /proc/stat cpu lines
        const statLines = sections[0].trim().split("\n");
        const nextCores = [];
        for (let i = 0; i < statLines.length; i++) {
            const parts = statLines[i].trim().split(/\s+/);
            if (parts.length < 5 || !parts[0].startsWith("cpu")) continue;
            const key = parts[0];
            let total = 0;
            for (let j = 1; j < parts.length; j++) total += Number(parts[j]) || 0;
            const idle = (Number(parts[4]) || 0) + (Number(parts[5]) || 0);
            if (key === "cpu") {
                if (root.prevTotal) {
                    const dt = total - root.prevTotal.total;
                    const di = idle - root.prevTotal.idle;
                    if (dt > 0) root.cpuPercent = Math.max(0, Math.min(100, ((dt - di) / dt) * 100));
                }
                root.prevTotal = { total: total, idle: idle };
            } else {
                const prev = root.prevCores[key];
                let pct = 0;
                if (prev) {
                    const dt = total - prev.total;
                    const di = idle - prev.idle;
                    if (dt > 0) pct = Math.max(0, Math.min(100, ((dt - di) / dt) * 100));
                }
                root.prevCores[key] = { total: total, idle: idle };
                nextCores.push(pct);
            }
        }
        root.corePercents = nextCores;
        const hist = root.cpuHistory.slice(-35);
        hist.push(root.cpuPercent);
        root.cpuHistory = hist;
        if (sparklineCanvas.visible) sparklineCanvas.requestPaint();

        // 1: /proc/meminfo
        const memLines = sections[1].trim().split("\n");
        let memTotalKb = 0;
        let memAvailKb = 0;
        for (let i = 0; i < memLines.length; i++) {
            const m = /^(\w+):\s+(\d+)/.exec(memLines[i]);
            if (!m) continue;
            if (m[1] === "MemTotal") memTotalKb = Number(m[2]);
            else if (m[1] === "MemAvailable") memAvailKb = Number(m[2]);
        }
        if (memTotalKb > 0) {
            const usedKb = Math.max(0, memTotalKb - memAvailKb);
            root.memPercent = (usedKb / memTotalKb) * 100;
            root.memText = formatBytes(usedKb * 1024) + " / " + formatBytes(memTotalKb * 1024);
        }

        // 2: df /
        const dfParts = sections[2].trim().split(/\s+/);
        if (dfParts.length >= 4) {
            const totalB = Number(dfParts[1]) || 0;
            const usedB = Number(dfParts[2]) || 0;
            if (totalB > 0) {
                root.diskPercent = (usedB / totalB) * 100;
                root.diskText = formatBytes(usedB) + " / " + formatBytes(totalB);
            }
        }

        // 3: loadavg | uptime | temp
        const miscLines = sections[3].trim().split("\n");
        if (miscLines[0]) root.loadText = miscLines[0].trim();
        if (miscLines[1]) root.uptimeText = formatUptime(parseFloat(miscLines[1]));
        if (miscLines[2] !== undefined) {
            const rawTemp = parseFloat(miscLines[2]);
            if (!isNaN(rawTemp) && rawTemp > 0) {
                root.tempC = rawTemp > 1000 ? rawTemp / 1000.0 : rawTemp;
            } else {
                root.tempC = -1;
            }
        }

        // 4: optional top procs
        if (sections.length >= 5 && sections[4].trim().length > 0) {
            const procs = [];
            const plines = sections[4].trim().split("\n");
            for (let i = 0; i < plines.length; i++) {
                const m = /^(.+?)\s+([0-9.]+)\s+([0-9.]+)$/.exec(plines[i].trim());
                if (m) procs.push({ name: m[1].trim(), cpu: m[2], mem: m[3] });
            }
            root.topProcs = procs.slice(0, 4);
        }
    }

    readonly property string cpuTempSnippet:
        "t=''; " +
        "for d in /sys/class/hwmon/hwmon*; do " +
        "  [ -r \"$d/name\" ] || continue; " +
        "  case \"$(cat \"$d/name\" 2>/dev/null)\" in " +
        "    coretemp|k10temp|zenpower|zenergy|cpu_thermal|soc_thermal|cputemp) " +
        "      for lf in \"$d\"/temp*_label; do " +
        "        [ -r \"$lf\" ] || continue; " +
        "        case \"$(cat \"$lf\" 2>/dev/null)\" in " +
        "          'Package id 0'|Tctl|Tdie|*Package*|*CPU*) " +
        "            tf=\"${lf%_label}_input\"; " +
        "            [ -r \"$tf\" ] && t=$(cat \"$tf\" 2>/dev/null) && [ -n \"$t\" ] && [ \"$t\" -gt 0 ] 2>/dev/null && break 2 ;; " +
        "        esac; " +
        "      done; " +
        "      for tf in \"$d\"/temp1_input \"$d\"/temp*_input; do " +
        "        [ -r \"$tf\" ] && t=$(cat \"$tf\" 2>/dev/null) && [ -n \"$t\" ] && [ \"$t\" -gt 0 ] 2>/dev/null && break 2; " +
        "      done ;; " +
        "  esac; " +
        "done; " +
        "if [ -z \"$t\" ]; then " +
        "  for z in /sys/class/thermal/thermal_zone*; do " +
        "    [ -r \"$z/type\" ] && [ -r \"$z/temp\" ] || continue; " +
        "    case \"$(cat \"$z/type\" 2>/dev/null)\" in " +
        "      x86_pkg_temp|TCPU|TCPU_PCI|cpu-thermal|cpu_thermal|coretemp|k10temp|soc_thermal) " +
        "        t=$(cat \"$z/temp\" 2>/dev/null) && [ -n \"$t\" ] && [ \"$t\" -gt 0 ] 2>/dev/null && break ;; " +
        "    esac; " +
        "  done; " +
        "fi; " +
        "if [ -z \"$t\" ]; then " +
        "  for d in /sys/class/hwmon/hwmon*; do " +
        "    [ -r \"$d/name\" ] || continue; " +
        "    case \"$(cat \"$d/name\" 2>/dev/null)\" in " +
        "      acpitz|iwlwifi*|nvme|spd5118|BAT*|ucsi*|ACAD) continue ;; " +
        "    esac; " +
        "    [ -r \"$d/temp1_input\" ] && t=$(cat \"$d/temp1_input\" 2>/dev/null) && [ -n \"$t\" ] && [ \"$t\" -gt 0 ] 2>/dev/null && break; " +
        "  done; " +
        "fi; " +
        "printf '%s\\n' \"${t:-0}\""

    readonly property string sampleCmd:
        "grep '^cpu' /proc/stat; printf '\\n===SEP===\\n'; " +
        "grep -E '^(MemTotal|MemAvailable):' /proc/meminfo; printf '\\n===SEP===\\n'; " +
        "df -B1 / | tail -n 1; printf '\\n===SEP===\\n'; " +
        "cut -d' ' -f1-3 /proc/loadavg; cut -d' ' -f1 /proc/uptime; " +
        cpuTempSnippet +
        (root.showDetails ? "; printf '\\n===SEP===\\n'; ps -eo comm,%cpu,%mem --no-headers --sort=-%cpu | head -n 4" : "")

    Process {
        id: statsProc
        command: ["sh", "-c", root.sampleCmd]
        stdout: StdioCollector {
            onStreamFinished: root.parseSample(text)
        }
    }

    Timer {
        interval: 2500
        running: root.visible && root.isStackTop && !ShellState.screenLocked
        repeat: true
        onTriggered: if (!statsProc.running) statsProc.running = true
    }

    Component.onCompleted: statsProc.running = true

    // Temperature badge in header
    headerActions: [
        Text {
            visible: root.tempC > 0
            anchors.verticalCenter: parent.verticalCenter
            text: Math.round(root.tempC) + "°C"
            color: root.tempC >= 80 ? Theme.error : (root.tempC >= 65 ? Theme.warning : Theme.on_surface_variant)
            font.family: Theme.fontFamily
            font.pixelSize: 10
            font.bold: true
            rightPadding: 4
        }
    ]

    ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: 12
        anchors.rightMargin: 12
        anchors.topMargin: 8
        anchors.bottomMargin: 10
        spacing: 7

        // CPU meter row
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 3

            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                Text {
                    text: "󰻠"
                    color: root.usageColor(root.cpuPercent)
                    font.family: Theme.fontFamily
                    font.pixelSize: 14
                }
                Text {
                    text: "CPU"
                    color: Theme.foreground
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    font.bold: true
                }
                Item { Layout.fillWidth: true }
                Text {
                    visible: root.isWide && root.loadText !== "—"
                    text: "load " + root.loadText
                    color: Theme.outline
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                }
                Text {
                    text: Math.round(root.cpuPercent) + "%"
                    color: root.usageColor(root.cpuPercent)
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    font.bold: true
                }
            }

            Rectangle {
                Layout.fillWidth: true
                height: 5
                radius: 2
                color: Theme.surface_variant

                Rectangle {
                    width: Math.max(2, parent.width * Math.min(1, root.cpuPercent / 100))
                    height: parent.height
                    radius: 2
                    color: root.usageColor(root.cpuPercent)
                    Behavior on width { NumberAnimation { duration: 250; easing.type: Easing.OutQuad } }
                }
            }
        }

        // Live CPU history sparkline (visible when wide or expanded)
        Rectangle {
            visible: root.showSparkline
            Layout.fillWidth: true
            Layout.preferredHeight: root.showDetails ? 46 : 30
            radius: 3
            color: Theme.alpha(Theme.surface_variant, 0.7)
            border.width: 1
            border.color: Theme.alpha(Theme.outline_variant, 0.7)
            clip: true

            Canvas {
                id: sparklineCanvas
                anchors.fill: parent
                anchors.margins: 2
                onPaint: {
                    const ctx = getContext("2d");
                    ctx.reset();
                    const hist = root.cpuHistory;
                    if (!hist || hist.length < 2) return;
                    const w = width;
                    const h = height;
                    const step = w / Math.max(1, hist.length - 1);

                    // Area fill
                    ctx.beginPath();
                    ctx.moveTo(0, h);
                    for (let i = 0; i < hist.length; i++) {
                        const x = i * step;
                        const y = h - (Math.min(100, Math.max(0, hist[i])) / 100) * (h - 2) - 1;
                        ctx.lineTo(x, y);
                    }
                    ctx.lineTo(w, h);
                    ctx.closePath();
                    ctx.fillStyle = Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.22);
                    ctx.fill();

                    // Stroke line
                    ctx.beginPath();
                    for (let i = 0; i < hist.length; i++) {
                        const x = i * step;
                        const y = h - (Math.min(100, Math.max(0, hist[i])) / 100) * (h - 2) - 1;
                        if (i === 0) ctx.moveTo(x, y);
                        else ctx.lineTo(x, y);
                    }
                    ctx.strokeStyle = String(Theme.primary);
                    ctx.lineWidth = 1.6;
                    ctx.stroke();
                }
            }
        }

        // Memory meter row
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 3

            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                Text {
                    text: "󰍛"
                    color: Theme.secondary
                    font.family: Theme.fontFamily
                    font.pixelSize: 14
                }
                Text {
                    text: "RAM"
                    color: Theme.foreground
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    font.bold: true
                }
                Item { Layout.fillWidth: true }
                Text {
                    text: root.memText + " (" + Math.round(root.memPercent) + "%)"
                    color: Theme.on_surface_variant
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                }
            }

            Rectangle {
                Layout.fillWidth: true
                height: 5
                radius: 2
                color: Theme.surface_variant

                Rectangle {
                    width: Math.max(2, parent.width * Math.min(1, root.memPercent / 100))
                    height: parent.height
                    radius: 2
                    color: root.memPercent >= 85 ? Theme.error : Theme.secondary
                    Behavior on width { NumberAnimation { duration: 250; easing.type: Easing.OutQuad } }
                }
            }
        }

        // Disk / meter row
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 3

            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                Text {
                    text: "󰋊"
                    color: Theme.color6
                    font.family: Theme.fontFamily
                    font.pixelSize: 14
                }
                Text {
                    text: "Disk /"
                    color: Theme.foreground
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    font.bold: true
                }
                Item { Layout.fillWidth: true }
                Text {
                    text: root.diskText + " (" + Math.round(root.diskPercent) + "%)"
                    color: Theme.on_surface_variant
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                }
            }

            Rectangle {
                Layout.fillWidth: true
                height: 4
                radius: 2
                color: Theme.surface_variant

                Rectangle {
                    width: Math.max(2, parent.width * Math.min(1, root.diskPercent / 100))
                    height: parent.height
                    radius: 2
                    color: root.diskPercent >= 90 ? Theme.error : Theme.color6
                    Behavior on width { NumberAnimation { duration: 250; easing.type: Easing.OutQuad } }
                }
            }
        }

        // Expanded details: Per-core utilization grid + uptime + top processes
        ColumnLayout {
            visible: root.showDetails
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 6

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: Theme.outline_variant
            }

            // Per-core bars
            RowLayout {
                visible: root.corePercents.length > 0
                Layout.fillWidth: true
                spacing: 3
                Layout.preferredHeight: 28

                Repeater {
                    model: root.corePercents.slice(0, 16)
                    delegate: Rectangle {
                        required property real modelData
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: 2
                        color: Theme.surface_variant

                        Rectangle {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            height: Math.max(2, parent.height * Math.min(1, parent.modelData / 100))
                            radius: 2
                            color: root.usageColor(parent.modelData)
                            Behavior on height { NumberAnimation { duration: 250 } }
                        }
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                Text {
                    text: "TOP PROCESSES"
                    color: Theme.on_surface_variant
                    font.family: Theme.fontFamily
                    font.pixelSize: 9
                    font.bold: true
                    font.letterSpacing: 0.6
                }
                Item { Layout.fillWidth: true }
                Text {
                    text: "Up " + root.uptimeText
                    color: Theme.outline
                    font.family: Theme.fontFamily
                    font.pixelSize: 9
                }
            }

            Repeater {
                model: root.topProcs.slice(0, root.contentHeight > 300 ? 4 : 3)
                delegate: RowLayout {
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: 6
                    Text {
                        Layout.fillWidth: true
                        text: String(parent.modelData.name || "")
                        elide: Text.ElideRight
                        color: Theme.foreground
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                    }
                    Text {
                        text: String(parent.modelData.cpu || "0") + "% CPU"
                        color: Theme.primary
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                    }
                    Text {
                        visible: root.isWide
                        text: String(parent.modelData.mem || "0") + "% MEM"
                        color: Theme.on_surface_variant
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                    }
                }
            }

            Item { Layout.fillHeight: true }
        }
    }
}
