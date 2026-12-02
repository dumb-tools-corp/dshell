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
    property string recordingPath: ""
    property bool recordCountdownActive: false
    property int recordCountdownRemaining: 0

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

    // ---- Native XDG Portal File/Folder Picker active (lets overlay windows temporarily yield) ----
    property bool nativePickerActive: false

    // ---- Native OSD Pill visibility (lets NotificationDaemon stack above it without overlap) ----
    property bool osdVisible: false

    // ---- Keyboard lock states, active Hyprland layout & session lock ----
    property bool capsLockOn: false
    property bool numLockOn: false
    property bool screenLocked: false
    property string activeLayout: "dwindle"

    // ---- Reference to NotificationDaemon (wired by shell.qml) ----
    property var notificationDaemon: null

    // ---- Signals for bar pill click actions ----
    signal stopRecordingRequested()
    signal cancelRecordCountdownRequested()
    signal finishScrollRequested()
    signal cancelScrollRequested()
    signal toggleTimerRequested()
    signal exitModeRequested()
    signal osdRequested(string icon, string label, int percent, string tone)

    // ---- Live Privacy: active microphone recording streams via PipeWire ----
    readonly property var allPwNodes: (Pipewire.nodes && Pipewire.nodes.values) ? Pipewire.nodes.values : []
    readonly property var allPwLinkGroups: (Pipewire.linkGroups && Pipewire.linkGroups.values) ? Pipewire.linkGroups.values : []
    readonly property var audioInputStreamNodes: {
        const out = [];
        for (let i = 0; i < allPwNodes.length; i++) {
            const n = allPwNodes[i];
            if (n && n.audio && n.isStream && !n.isSink && n.type === PwNodeType.AudioInStream) {
                out.push(n);
            }
        }
        return out;
    }

    // Bind audio input stream nodes so n.properties (media.class, stream.capture.sink,
    // application.name) are populated rather than empty.
    PwObjectTracker {
        objects: root.audioInputStreamNodes
    }

    readonly property var micStreams: {
        const out = [];
        const lgs = allPwLinkGroups;
        for (let i = 0; i < audioInputStreamNodes.length; i++) {
            const n = audioInputStreamNodes[i];
            if (!n || !n.ready) continue;
            const props = n.properties || ({});
            const mediaClass = String(props["media.class"] || "");
            if (mediaClass.length > 0 && mediaClass.indexOf("Stream/Input/Audio") !== 0) continue;

            // Ignore sink monitor / desktop-audio capture streams (e.g. wf-recorder system audio, cava, pavucontrol)
            if (String(props["stream.capture.sink"] || "").toLowerCase() === "true") continue;

            // If PipeWire links are present, ignore streams only capturing from sinks or playback streams
            let linkedToSource = false;
            let linkedToSinkOnly = false;
            for (let j = 0; j < lgs.length; j++) {
                const lg = lgs[j];
                if (!lg || !lg.target || lg.target.id !== n.id || !lg.source) continue;
                if (lg.source.isSink) {
                    linkedToSinkOnly = true;
                } else {
                    linkedToSource = true;
                }
            }
            if (linkedToSinkOnly && !linkedToSource) continue;

            const appName = String(props["application.name"] || n.nickname || n.description || n.name || "");
            if (appName.toLowerCase().indexOf("quickshell") !== -1) continue;
            const label = appName || "Microphone";
            if (out.indexOf(label) === -1) out.push(label);
        }
        return out;
    }
    readonly property bool micInUse: micStreams.length > 0

    // Built-in fallback timer used when Focus Mode starts a Pomodoro without the widget open
    property double focusEndTimeMs: 0
    property bool _focusTimerRestored: false

    function persistFocusTimer(immediate) {
        if (!root._focusTimerRestored) return;
        if (root.timerRunning && root.timerSource === "focus" && root.focusEndTimeMs > 0) {
            RuntimeState.set("focusTimer", {
                running: true,
                label: root.timerLabel,
                totalSecs: root.timerTotalSecs,
                endTimeMs: root.focusEndTimeMs
            }, !!immediate);
        } else {
            RuntimeState.set("focusTimer", null, !!immediate);
        }
    }

    function restoreFocusTimer() {
        if (!RuntimeState.isLoaded || root._focusTimerRestored) return;
        const saved = RuntimeState.get("focusTimer", null);
        if (saved && saved.running && Number(saved.endTimeMs) > 0) {
            const left = Math.ceil((Number(saved.endTimeMs) - Date.now()) / 1000);
            if (left > 0) {
                root.timerSource = "focus";
                root.timerLabel = String(saved.label || "Focus");
                root.timerTotalSecs = Math.max(left, Number(saved.totalSecs) || left);
                root.timerRemainingSecs = left;
                root.focusEndTimeMs = Number(saved.endTimeMs);
                root.timerRunning = true;
            } else {
                RuntimeState.set("focusTimer", null, false);
            }
        }
        root._focusTimerRestored = true;
    }

    Connections {
        target: RuntimeState
        function onIsLoadedChanged() { if (RuntimeState.isLoaded) root.restoreFocusTimer(); }
    }
    Component.onCompleted: root.restoreFocusTimer()

    Timer {
        id: internalFocusTimer
        interval: 1000
        repeat: true
        running: root.timerRunning && root.timerSource === "focus"
        onTriggered: {
            const left = root.focusEndTimeMs > 0
                ? Math.max(0, Math.ceil((root.focusEndTimeMs - Date.now()) / 1000))
                : Math.max(0, root.timerRemainingSecs - 1);
            if (left > 0) {
                root.timerRemainingSecs = left;
            } else {
                root.timerRemainingSecs = 0;
                root.focusEndTimeMs = 0;
                root.timerRunning = false;
                root.timerSource = "";
                root.persistFocusTimer(true);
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
        root.focusEndTimeMs = Date.now() + secs * 1000;
        root.timerRunning = true;
        root.persistFocusTimer(true);
    }

    function clearTimerIfSource(src) {
        if (root.timerSource === src) {
            root.timerRunning = false;
            root.timerRemainingSecs = 0;
            root.timerTotalSecs = 0;
            root.timerLabel = "";
            root.timerSource = "";
            if (src === "focus") {
                root.focusEndTimeMs = 0;
                root.persistFocusTimer(true);
            }
        }
    }

    function formatMMSS(secs) {
        const s = Math.max(0, Math.floor(Number(secs) || 0));
        const m = Math.floor(s / 60);
        const r = s % 60;
        return String(m).padStart(2, "0") + ":" + String(r).padStart(2, "0");
    }

    readonly property bool hasActivity: recording || recordCountdownActive || scrollCapturing || timerRunning || activeMode.length > 0 || micInUse
}
