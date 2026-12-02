import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import ".."

WidgetFrame {
    id: root
    widgetId: "uptime"
    title: "SYSTEM UPTIME"
    icon: "󰌢"
    minWidth: 225; minHeight: 136; maxWidth: 440; maxHeight: 300
    compactWidth: 276; compactHeight: 156; expandedWidth: 360; expandedHeight: 232

    property string upStr: "…"
    property string kernel: "…"
    property string loadAvg: "…"
    property string pkgCount: "…"

    Process {
        id: infoProc
        command: ["sh", "-c", "printf '%s|%s|%s|%s\n' \"$(awk '{d=int($1/86400);h=int(($1%86400)/3600);m=int(($1%3600)/60); if(d>0) printf \"%dd %dh %dm\",d,h,m; else printf \"%dh %dm\",h,m}' /proc/uptime)\" \"$(uname -r)\" \"$(awk '{print $1, $2, $3}' /proc/loadavg)\" \"$(pacman -Qq 2>/dev/null | wc -l)\""]
        stdout: StdioCollector {
            onStreamFinished: {
                const p = text.trim().split("|");
                if (p.length >= 4) {
                    root.upStr = p[0];
                    root.kernel = p[1];
                    root.loadAvg = p[2];
                    root.pkgCount = p[3].trim();
                }
            }
        }
    }

    Timer { interval: 30000; running: root.visible && !ShellState.screenLocked; repeat: true; onTriggered: if (!infoProc.running) infoProc.running = true }
    Component.onCompleted: infoProc.running = true

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 7

        RowLayout {
            Layout.fillWidth: true
            Text { text: root.upStr; color: Theme.primary; font.family: Theme.fontFamily; font.pixelSize: 20; font.bold: true }
            Item { Layout.fillWidth: true }
            Text { text: "ARCH LINUX"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true }
        }

        Rectangle { Layout.fillWidth: true; height: 1; color: Theme.outline_variant }

        RowLayout {
            Layout.fillWidth: true
            Text { text: "Kernel"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 10 }
            Item { Layout.fillWidth: true }
            Text { text: root.kernel; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true }
        }
        RowLayout {
            Layout.fillWidth: true
            Text { text: "Load (1/5/15m)"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 10 }
            Item { Layout.fillWidth: true }
            Text { text: root.loadAvg; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10 }
        }
        RowLayout {
            Layout.fillWidth: true
            Text { text: "Packages"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 10 }
            Item { Layout.fillWidth: true }
            Text { text: root.pkgCount + " pacman"; color: Theme.success; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true }
        }
    }
}
