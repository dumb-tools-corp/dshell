import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import ".."

WidgetFrame {
    id: root

    widgetId: "dsearch"
    title: "DSEARCH"
    icon: "󰍉"
    minWidth: 230
    minHeight: 136
    maxWidth: 480
    maxHeight: 340
    compactWidth: 286
    compactHeight: 152
    expandedWidth: 368
    expandedHeight: 256

    property bool checked: false
    property bool daemonRunning: false
    property bool paused: false
    property string pauseReason: ""
    property int ocrQ: 0
    property int pdfQ: 0
    property int embQ: 0
    property int activeWorkers: 0

    readonly property string pauseFile: Config.homeDir + "/.local/state/dsearch/ml.paused"

    function refresh() {
        if (!visible || stProc.running) return;
        stProc.running = true;
    }

    function togglePause() {
        if (paused) Quickshell.execDetached(["rm", "-f", pauseFile]);
        else Quickshell.execDetached(["sh", "-c", "mkdir -p \"$(dirname \"$1\")\" && printf '1\\n' > \"$1\"", "_", pauseFile]);
        resyncT.restart();
    }

    Process {
        id: stProc
        command: ["dsearch", "status", "--json"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.checked = true;
                try {
                    const raw = (text || "").trim();
                    if (!raw) throw new Error("empty");
                    const d = JSON.parse(raw);
                    const dm = d.daemon || ({});
                    const q = d.queues || ({});
                    const p = d.pause || ({});
                    root.daemonRunning = !!dm.running;
                    root.paused = !!p.paused;
                    root.pauseReason = String(p.reason || "");
                    root.ocrQ = (Number(q.ocr_queued) || 0) + (Number(q.ocr_processing) || 0);
                    root.pdfQ = (Number(q.pdf_queued) || 0) + (Number(q.pdf_processing) || 0);
                    root.embQ = Number(q.embedding_pending) || 0;
                    root.activeWorkers = Number(q.active_workers) || 0;
                } catch (e) {
                    root.daemonRunning = false;
                    root.paused = false;
                    root.pauseReason = "";
                    root.ocrQ = 0;
                    root.pdfQ = 0;
                    root.embQ = 0;
                    root.activeWorkers = 0;
                }
            }
        }
        onExited: (code) => {
            if (code !== 0) {
                root.checked = true;
                root.daemonRunning = false;
            }
        }
    }

    Timer { id: resyncT; interval: 450; repeat: false; onTriggered: root.refresh() }
    Timer { interval: 10000; running: root.visible && root.isStackTop; repeat: true; onTriggered: root.refresh() }
    Component.onCompleted: refresh()

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        RowLayout {
            Layout.fillWidth: true; spacing: 8
            Rectangle {
                width: 9; height: 9; radius: 4.5
                color: !root.checked ? Theme.outline : (!root.daemonRunning ? Theme.error : (root.paused ? Theme.warning : Theme.success))
            }
            Text {
                Layout.fillWidth: true
                text: !root.checked ? "Checking daemon…" : (!root.daemonRunning ? "Daemon offline" : (root.paused ? ("Paused (" + (root.pauseReason || "manual") + ")") : "Indexing healthy"))
                elide: Text.ElideRight; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true
            }
        }

        RowLayout {
            Layout.fillWidth: true; spacing: 6
            Repeater {
                model: [
                    { k: "OCR", v: root.ocrQ },
                    { k: "PDF", v: root.pdfQ },
                    { k: "EMB", v: root.embQ }
                ]
                delegate: Rectangle {
                    required property var modelData
                    Layout.fillWidth: true; height: 38; radius: 3
                    color: Theme.alpha(Theme.surface_variant, 0.72)
                    border.width: 1; border.color: Theme.outline_variant
                    Column {
                        anchors.centerIn: parent
                        Text { anchors.horizontalCenter: parent.horizontalCenter; text: String(parent.parent.modelData.v); color: Theme.primary; font.family: Theme.fontFamily; font.pixelSize: 13; font.bold: true }
                        Text { anchors.horizontalCenter: parent.horizontalCenter; text: parent.parent.modelData.k; color: Theme.outline; font.family: Theme.fontFamily; font.pixelSize: 9 }
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true; spacing: 6
            Rectangle {
                Layout.fillWidth: true; height: 26; radius: 3
                color: pBtn.containsMouse ? Theme.alpha(Theme.primary, 0.22) : Theme.surface_variant
                border.width: 1; border.color: Theme.outline_variant
                Text { anchors.centerIn: parent; text: root.paused ? "󰐊 Resume ML" : "󰏤 Pause ML"; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10 }
                MouseArea { id: pBtn; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.togglePause() }
            }
            Rectangle {
                Layout.fillWidth: true; height: 26; radius: 3
                color: sBtn.containsMouse ? Theme.alpha(Theme.primary, 0.22) : Theme.surface_variant
                border.width: 1; border.color: Theme.outline_variant
                Text { anchors.centerIn: parent; text: "󰍉 Search"; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10 }
                MouseArea { id: sBtn; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Quickshell.execDetached(["quickshell", "ipc", "call", "launcher", "toggle", "files"]) }
            }
        }

        Rectangle {
            visible: root.expanded || root.isTall
            Layout.fillWidth: true; height: 26; radius: 3
            color: wBtn.containsMouse ? Theme.alpha(Theme.secondary, 0.22) : Theme.alpha(Theme.surface_variant, 0.55)
            border.width: 1; border.color: Theme.outline_variant
            Text { anchors.centerIn: parent; text: "󰖟 Open Web UI (127.0.0.1:17891)"; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10 }
            MouseArea { id: wBtn; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Quickshell.execDetached(["xdg-open", "http://127.0.0.1:17891"]) }
        }
    }
}
