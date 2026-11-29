import QtQuick
import Quickshell
import Quickshell.Io
import ".."

// Lightweight dsearch indexing/OCR status indicator for Bar.qml.
// Backed by `dsearch status --json`; left-click pauses/resumes heavy ML indexing.
Rectangle {
    id: root

    property var parentBar: null
    readonly property string dsearchBin: "dsearch"
    readonly property string stateDir: Quickshell.env("HOME") + "/.local/state/dsearch"
    readonly property string pauseFile: stateDir + "/ml.paused"

    property bool daemonRunning: true
    property bool paused: false
    property string pauseReason: ""
    property int queuedCount: 0
    property bool activeWork: false

    function refreshStatus() {
        if (statusProc.running) return;
        statusProc.running = true;
    }

    function togglePause() {
        if (paused && pauseReason === "manual_pause") {
            Quickshell.execDetached(["rm", "-f", pauseFile]);
            paused = false;
            pauseReason = "";
            Notify.dsearch("dsearch Indexing", "Background OCR & embeddings resumed", "low", "dsearch-pause");
        } else if (!paused) {
            Quickshell.execDetached(["sh", "-c", "mkdir -p \"$1\" && printf '1\\n' > \"$2\"", "_", stateDir, pauseFile]);
            paused = true;
            pauseReason = "manual_pause";
            Notify.dsearch("dsearch Indexing", "Background OCR & embeddings paused", "low", "dsearch-pause");
        } else {
            // Auto-paused by battery/CPU load; toggling writes manual override or clears it.
            Quickshell.execDetached(["sh", "-c", "if [ -f \"$2\" ]; then rm -f \"$2\"; else mkdir -p \"$1\" && printf '1\\n' > \"$2\"; fi", "_", stateDir, pauseFile]);
            Notify.dsearch("dsearch Indexing", "Auto-paused (" + pauseReason + ")", "low", "dsearch-pause");
        }
        resyncTimer.restart();
    }

    Process {
        id: statusProc
        command: [root.dsearchBin, "status", "--json"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const data = JSON.parse(text || "{}");
                    const daemon = data.daemon || ({});
                    const queues = data.queues || ({});
                    const pause = data.pause || ({});
                    root.daemonRunning = !!daemon.running;
                    root.paused = !!pause.paused;
                    root.pauseReason = String(pause.reason || "");
                    root.queuedCount = (Number(queues.ocr_queued) || 0)
                                     + (Number(queues.ocr_processing) || 0)
                                     + (Number(queues.pdf_queued) || 0)
                                     + (Number(queues.pdf_processing) || 0)
                                     + (Number(queues.embedding_pending) || 0);
                    root.activeWork = !!queues.image_sync_running
                                   || (Number(queues.ocr_processing) || 0) > 0
                                   || (Number(queues.pdf_processing) || 0) > 0
                                   || (Number(queues.active_workers) || 0) > 0;
                } catch (e) {}
            }
        }
    }

    Timer {
        interval: 12000
        repeat: true
        running: true
        triggeredOnStart: true
        onTriggered: root.refreshStatus()
    }

    Timer {
        id: resyncTimer
        interval: 400
        repeat: false
        onTriggered: root.refreshStatus()
    }

    // Watch ml.paused changes externally (e.g. from web UI or CLI)
    FileView {
        path: root.pauseFile
        watchChanges: true
        printErrors: false
        onFileChanged: root.refreshStatus()
        onLoaded: root.refreshStatus()
        onLoadFailed: root.refreshStatus()
    }

    readonly property bool isHovered: hoverHandler.hovered && (!parentBar || parentBar.pointerInsideBar)

    height: Theme.barHeight
    implicitWidth: Math.max(Theme.moduleWidth, statusRow.implicitWidth + 10)
    width: implicitWidth
    color: isHovered ? Theme.alpha(Theme.foreground, 0.08) : "transparent"
    radius: Theme.moduleRadius

    Row {
        id: statusRow
        anchors.centerIn: parent
        spacing: 4

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: !root.daemonRunning ? "󰀦"
                : (root.paused ? "󰏤"
                : (root.activeWork || root.queuedCount > 0 ? "󰑓" : "󰍉"))
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSize
            font.bold: true
            color: !root.daemonRunning ? Theme.error
                 : (root.paused ? Theme.warning
                 : (root.activeWork || root.queuedCount > 0 ? Theme.primary : Theme.color7))
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            visible: root.daemonRunning && !root.paused && root.queuedCount > 0
            text: String(root.queuedCount)
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            font.bold: true
            color: Theme.primary
        }
    }

    HoverHandler {
        id: hoverHandler
        cursorShape: Qt.PointingHandCursor
        onHoveredChanged: if (hovered) root.refreshStatus()
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: false
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: (ev) => {
            if (root.parentBar) root.parentBar.activePopup = "";
            if (ev.button === Qt.RightButton) {
                Quickshell.execDetached(["qs", "ipc", "call", "launcher", "toggle", "files"]);
            } else {
                root.togglePause();
            }
        }
    }
}
