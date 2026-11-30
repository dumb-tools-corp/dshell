pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.Pipewire

// Lightweight shared reactive bus for live desktop activities
// (screen recording, scrolling capture, focus/pomodoro timers, context modes, privacy).
Singleton {
    id: root

    // ---- Screen recording state (driven by CaptureStudio) ----
    property bool recording: false
    property int recordingSeconds: 0
    property string recordingMode: "video" // "video" | "gif"
    property string recordingPath: ""
    property bool recordingConverting: false

    // ---- Scroll capture state (driven by CaptureStudio) ----
    property bool scrollCapturing: false
    property int scrollFrames: 0
    property int scrollHeight: 0
    property string scrollStatus: ""

    // ---- Active Pomodoro / QuickTimer state ----
    property bool timerRunning: false
    property string timerSource: "" // "pomodoro" | "quicktimer" | "focus"
    property string timerLabel: ""
    property int timerRemainingSecs: 0
    property int timerTotalSecs: 0

    // ---- Active Context Mode (driven by FocusModes) ----
    property string activeMode: "" // "" | "focus" | "presentation" | "night"

    // ---- Reference to NotificationDaemon (wired by shell.qml) ----
    property var notificationDaemon: null

    // ---- Signals for bar pill click actions ----
    signal stopRecordingRequested()
    signal finishScrollRequested()
    signal cancelScrollRequested()
    signal toggleTimerRequested()
    signal exitModeRequested()

    // ---- Live Privacy: active microphone recording streams via PipeWire ----
    readonly property var allPwNodes: (Pipewire.nodes && Pipewire.nodes.values) ? Pipewire.nodes.values : []
    readonly property var micStreams: {
        const out = [];
        for (let i = 0; i < allPwNodes.length; i++) {
            const n = allPwNodes[i];
            if (!n || !n.isStream || n.isSink) continue;
            // Recording streams are PipeWire streams that are not sinks (Stream/Input/Audio)
            const props = n.properties || ({});
            const mediaClass = String(props["media.class"] || "");
            if (mediaClass.indexOf("Stream/Input/Audio") === 0 || (n.audio && !n.isSink)) {
                // Ignore PipeWire's own loopback / monitor probes
                const appName = String(props["application.name"] || n.name || "");
                if (appName.toLowerCase().indexOf("quickshell") !== -1) continue;
                out.push(appName || "Microphone");
            }
        }
        return out;
    }
    readonly property bool micInUse: micStreams.length > 0

    // Built-in fallback timer used when Focus Mode starts a Pomodoro without the widget open
    Timer {
        id: internalFocusTimer
        interval: 1000
        repeat: true
        running: root.timerRunning && root.timerSource === "focus"
        onTriggered: {
            if (root.timerRemainingSecs > 1) {
                root.timerRemainingSecs--;
            } else {
                root.timerRemainingSecs = 0;
                root.timerRunning = false;
                root.timerSource = "";
                Notify.status("Focus session complete!");
            }
        }
    }

    function startFocusTimer(mins) {
        const secs = Math.max(60, Math.round((Number(mins) || 25) * 60));
        root.timerSource = "focus";
        root.timerLabel = "Focus";
        root.timerTotalSecs = secs;
        root.timerRemainingSecs = secs;
        root.timerRunning = true;
    }

    function clearTimerIfSource(src) {
        if (root.timerSource === src) {
            root.timerRunning = false;
            root.timerRemainingSecs = 0;
            root.timerTotalSecs = 0;
            root.timerLabel = "";
            root.timerSource = "";
        }
    }

    function formatMMSS(secs) {
        const s = Math.max(0, Math.floor(Number(secs) || 0));
        const m = Math.floor(s / 60);
        const r = s % 60;
        return String(m).padStart(2, "0") + ":" + String(r).padStart(2, "0");
    }

    readonly property bool hasActivity: recording || recordingConverting || scrollCapturing || timerRunning || activeMode.length > 0 || micInUse
}
