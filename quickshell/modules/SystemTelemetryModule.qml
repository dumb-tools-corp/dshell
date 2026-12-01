import QtQuick
import Quickshell
import Quickshell.Io
import ".."

// Opt-in compact CPU / RAM / Temp telemetry pill for the top bar.
// Zero polling when disabled (Config.showSystemTelemetry === false).
// Hover shows top 3 resource-heavy processes; left-click launches btop.
Item {
    id: root

    property var parentBar: null
    property color fgColor: Theme.foreground
    property color mutedColor: Theme.color7
    property color hoverColor: Theme.alpha(Theme.foreground, 0.08)
    property bool textHalo: false
    property color haloColor: "transparent"

    property int cpuPct: 0
    property int ramPct: 0
    property string ramDetail: ""
    property int tempC: -1
    property var topProcs: []
    property double _prevTotal: 0
    property double _prevIdle: 0

    implicitWidth: visible ? (pillBg.width + 8) : 0
    height: Theme.barHeight

    readonly property string tooltipText: {
        let head = "CPU " + root.cpuPct + "%  ·  RAM " + root.ramPct + "%";
        if (root.ramDetail.length > 0) head += " (" + root.ramDetail + ")";
        if (root.tempC > 0) head += "  ·  " + root.tempC + "°C";
        let body = "";
        if (root.topProcs.length > 0) {
            body = "\nTop processes:";
            for (let i = 0; i < root.topProcs.length; i++) {
                body += "\n" + (i + 1) + ". " + root.topProcs[i];
            }
        }
        return head + body + "\nClick to open btop";
    }

    function pollStats() {
        if (!root.visible || statProc.running) return;
        statProc.running = true;
    }

    function pollTopProcs() {
        if (!root.visible || procListProc.running) return;
        procListProc.running = true;
    }

    Process {
        id: statProc
        command: ["sh", "-c",
            "head -n1 /proc/stat; " +
            "awk '/^MemTotal:|^MemAvailable:/{print $1, $2}' /proc/meminfo; " +
            "t=''; for z in /sys/class/thermal/thermal_zone*; do " +
            "  [ -r \"$z/temp\" ] || continue; " +
            "  ty=$(cat \"$z/type\" 2>/dev/null); v=$(cat \"$z/temp\" 2>/dev/null); " +
            "  case \"$ty\" in x86_pkg_temp|k10temp*|coretemp*|Tctl*) t=\"$v\"; break;; esac; " +
            "  [ -z \"$t\" ] && t=\"$v\"; " +
            "done; echo \"TEMP $t\""
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = String(text || "").trim().split("\n");
                let memTotal = 0, memAvail = 0;
                for (let i = 0; i < lines.length; i++) {
                    const line = lines[i].trim();
                    if (line.startsWith("cpu ")) {
                        const nums = line.split(/\s+/).slice(1).map(Number);
                        if (nums.length >= 4) {
                            const idle = (nums[3] || 0) + (nums[4] || 0);
                            let total = 0;
                            for (let k = 0; k < nums.length; k++) total += (nums[k] || 0);
                            if (root._prevTotal > 0 && total > root._prevTotal) {
                                const dt = total - root._prevTotal;
                                const di = idle - root._prevIdle;
                                root.cpuPct = Math.max(0, Math.min(100, Math.round(((dt - di) / dt) * 100)));
                            }
                            root._prevTotal = total;
                            root._prevIdle = idle;
                        }
                    } else if (line.startsWith("MemTotal:")) {
                        memTotal = Number(line.split(/\s+/)[1]) || 0;
                    } else if (line.startsWith("MemAvailable:")) {
                        memAvail = Number(line.split(/\s+/)[1]) || 0;
                    } else if (line.startsWith("TEMP")) {
                        const raw = Number(line.split(/\s+/)[1]) || 0;
                        root.tempC = raw > 1000 ? Math.round(raw / 1000) : (raw > 0 ? Math.round(raw) : -1);
                    }
                }
                if (memTotal > 0) {
                    const usedKb = Math.max(0, memTotal - memAvail);
                    root.ramPct = Math.max(0, Math.min(100, Math.round((usedKb / memTotal) * 100)));
                    const usedG = (usedKb / 1048576).toFixed(1);
                    const totalG = (memTotal / 1048576).toFixed(0);
                    root.ramDetail = usedG + "/" + totalG + "G";
                }
                if (hoverMouse.containsMouse && root.parentBar) {
                    root.parentBar.updateTooltip(root, root.tooltipText);
                }
            }
        }
    }

    Process {
        id: procListProc
        command: ["sh", "-c", "ps -eo comm=,%cpu=,%mem= --sort=-%cpu | head -n 3"]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = String(text || "").trim().split("\n").filter(l => l.trim().length > 0);
                const out = [];
                for (let i = 0; i < lines.length; i++) {
                    const p = lines[i].trim().split(/\s+/);
                    if (p.length >= 3) {
                        const mem = p.pop();
                        const cpu = p.pop();
                        const name = p.join(" ");
                        out.push(name + " — " + cpu + "% CPU · " + mem + "% RAM");
                    }
                }
                root.topProcs = out;
                if (hoverMouse.containsMouse && root.parentBar) {
                    root.parentBar.updateTooltip(root, root.tooltipText);
                }
            }
        }
    }

    Timer {
        interval: 3000
        repeat: true
        running: root.visible
        triggeredOnStart: true
        onTriggered: {
            root.pollStats();
            if (hoverMouse.containsMouse) root.pollTopProcs();
        }
    }

    Rectangle {
        id: pillBg
        anchors.centerIn: parent
        width: pillRow.implicitWidth + 12
        height: Math.max(18, Theme.barHeight - 4)
        radius: Config.cornerRadius
        color: hoverMouse.containsMouse ? root.hoverColor : Theme.alpha(Theme.surface_variant, 0.35)
        border.width: 1
        border.color: hoverMouse.containsMouse ? Theme.alpha(Theme.primary, 0.55) : Theme.alpha(Theme.outline_variant, 0.45)

        Behavior on color { ColorAnimation { duration: 140 } }

        Row {
            id: pillRow
            anchors.centerIn: parent
            spacing: 7

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "󰻠 " + root.cpuPct + "%"
                color: root.cpuPct >= 85 ? Theme.error : (root.cpuPct >= 65 ? Theme.warning : root.fgColor)
                font.family: Theme.fontFamily
                font.pixelSize: Math.max(9, Theme.fontSizeSmall - 1)
                font.bold: root.cpuPct >= 75
                style: root.textHalo ? Text.Raised : Text.Normal
                styleColor: root.haloColor
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "󰍛 " + root.ramPct + "%"
                color: root.ramPct >= 88 ? Theme.error : root.fgColor
                font.family: Theme.fontFamily
                font.pixelSize: Math.max(9, Theme.fontSizeSmall - 1)
                style: root.textHalo ? Text.Raised : Text.Normal
                styleColor: root.haloColor
            }

            Text {
                visible: root.tempC > 0
                anchors.verticalCenter: parent.verticalCenter
                text: "󰔏 " + root.tempC + "°"
                color: root.tempC >= 82 ? Theme.error : (root.tempC >= 70 ? Theme.warning : root.mutedColor)
                font.family: Theme.fontFamily
                font.pixelSize: Math.max(9, Theme.fontSizeSmall - 1)
                style: root.textHalo ? Text.Raised : Text.Normal
                styleColor: root.haloColor
            }
        }

        MouseArea {
            id: hoverMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onEntered: {
                root.pollTopProcs();
                if (root.parentBar) root.parentBar.showTooltip(root, root.tooltipText);
            }
            onExited: {
                if (root.parentBar) root.parentBar.hideTooltip(root);
            }
            onClicked: {
                if (root.parentBar) {
                    root.parentBar.hideTooltip(root);
                    root.parentBar.activePopup = "";
                }
                const term = String(Config.terminalCmd || "ghostty").trim() || "ghostty";
                Quickshell.execDetached([term, "-e", "btop"]);
            }
        }
    }
}
