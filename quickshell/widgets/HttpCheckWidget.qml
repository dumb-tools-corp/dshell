import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import ".."

WidgetFrame {
    id: root
    widgetId: "httpcheck"
    title: "ENDPOINTS"
    icon: "󰖟"
    minWidth: 235; minHeight: 150; maxWidth: 480; maxHeight: 360
    compactWidth: 296; compactHeight: 176; expandedWidth: 396; expandedHeight: 276

    readonly property var cfg: {
        const d = Config.desktopWidgetData && Config.desktopWidgetData["httpcheck_cfg"];
        return (d && typeof d === "object") ? d : ({ urls: "https://github.com, https://archlinux.org, https://1.1.1.1", intervalSec: 60 });
    }
    readonly property var urls: {
        const raw = String(cfg.urls || "https://github.com, https://archlinux.org");
        return raw.split(",").map(s => s.trim()).filter(s => s.length > 0).slice(0, 6);
    }
    onUrlsChanged: refresh()
    readonly property int intervalMs: Math.max(10, parseInt(cfg.intervalSec) || 60) * 1000

    property var results: []
    property bool checking: false

    function isValidHttpUrl(u) {
        return /^https?:\/\/[^\s\t\r\n]+$/i.test(String(u || "").trim());
    }

    function refresh() {
        const validUrls = urls.filter(u => isValidHttpUrl(u));
        if (chkProc.running || validUrls.length === 0) return;
        checking = true;
        const script =
            "tab=$(printf '\\t'); " +
            "{ i=0; for u in \"$@\"; do " +
            "  (res=$(curl -o /dev/null -s -m 4 -w '%{http_code}\\t%{time_total}' -- \"$u\" 2>/dev/null); " +
            "   [ -z \"$res\" ] && res=\"000${tab}0\"; " +
            "   printf '%d\\t%s\\t%s\\n' \"$i\" \"$u\" \"$res\") & " +
            "  i=$((i + 1)); " +
            "done; wait; } | sort -n -t \"$tab\" -k1,1";
        chkProc.command = ["sh", "-c", script, "_"].concat(validUrls);
        chkProc.running = true;
    }

    Process {
        id: chkProc
        stdout: StdioCollector {
            onStreamFinished: {
                root.checking = false;
                const lines = text.trim().length > 0 ? text.trim().split("\n") : [];
                const out = [];
                for (let i = 0; i < lines.length; i++) {
                    const p = lines[i].split("\t");
                    if (p.length >= 4) {
                        const url = p[1];
                        const code = parseInt(p[2]) || 0;
                        const ms = Math.round((parseFloat(p[3]) || 0) * 1000);
                        const label = url.replace(/^https?:\/\//, "").replace(/\/$/, "");
                        out.push({ url: url, label: label, code: code, ms: ms });
                    }
                }
                root.results = out;
            }
        }
        onExited: root.checking = false
    }

    Timer { interval: root.intervalMs; running: root.visible && root.isStackTop && !ShellState.screenLocked; repeat: true; onTriggered: root.refresh() }
    Component.onCompleted: refresh()

    headerActions: [
        Rectangle {
            width: 20; height: 20; radius: 3; anchors.verticalCenter: parent.verticalCenter
            color: rfM.containsMouse ? Theme.surface_variant : "transparent"
            Text { anchors.centerIn: parent; text: "󰑐"; color: root.checking ? Theme.primary : Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 11 }
            MouseArea { id: rfM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.refresh() }
        }
    ]

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 10
        spacing: 5

        Text {
            visible: root.results.length === 0
            Layout.fillWidth: true; Layout.fillHeight: true
            horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
            text: root.checking ? "Checking endpoints…" : "No endpoints configured"
            color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall
        }

        ListView {
            visible: root.results.length > 0
            Layout.fillWidth: true; Layout.fillHeight: true
            clip: true; spacing: 4
            model: root.results
            delegate: Rectangle {
                id: eRow
                required property var modelData
                readonly property color stCol: modelData.code >= 200 && modelData.code < 400 ? Theme.success : (modelData.code >= 400 ? Theme.warning : Theme.error)
                width: ListView.view.width; height: 30; radius: 4
                color: Theme.alpha(Theme.surface_variant, 0.55)
                border.width: 1; border.color: Theme.outline_variant

                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8; spacing: 8
                    Rectangle { width: 7; height: 7; radius: 3.5; color: eRow.stCol }
                    Text { Layout.fillWidth: true; text: eRow.modelData.label; elide: Text.ElideRight; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10 }
                    Text { text: eRow.modelData.code > 0 ? String(eRow.modelData.code) : "ERR"; color: eRow.stCol; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true }
                    Text { text: eRow.modelData.ms + "ms"; color: Theme.outline; font.family: Theme.fontFamily; font.pixelSize: 9 }
                }
                MouseArea {
                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (root.isValidHttpUrl(eRow.modelData.url))
                            Quickshell.execDetached(["xdg-open", eRow.modelData.url]);
                    }
                }
            }
        }
    }
}
