import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import ".."

// Native Wayland Capture Studio (replaces omasnap):
//   - Instant freeze-frame Region / Window / Fullscreen screenshot (Ctrl+A for Fullscreen)
//   - Live Vertical Scrolling Screenshot with overlap stitching + floating HUD
//   - Screen Recording (MP4 via wf-recorder) with audio toggle
//   - Post-Capture Preview Toast (Copy, Pin, Annotate, OCR, Open Folder, Delete)
//   - Floating always-on-top Pinned Images (drag, zoom, opacity)
//   - Built-in Annotation Editor (Arrow, Rect, Pen, Highlight, Blur/Redact, Text, Undo)
//
// IPC:
//   quickshell ipc call capture toggle [smart|region|window|fullscreen|scroll|record]
//   quickshell ipc call capture open [mode]
//   quickshell ipc call capture region | window | fullscreen | scroll | record
//   quickshell ipc call capture stop | finishScroll | cancel
//   quickshell ipc call capture pin <path>
//   quickshell ipc call capture edit <path>
//   quickshell ipc call capture clipboardEdit
Scope {
    id: root

    // ---- Overlay state ----
    property bool overlayOpen: false
    property string captureMode: "smart" // "smart" | "region" | "window" | "scroll" | "record"
    property string audioMode: "none"    // "none" | "system" | "mic"
    property string freezePath: "/tmp/qs_capture_freeze.png"
    property int freezeSeq: 0

    // Target monitor geometry (logical coords from hyprctl monitors -j)
    property var targetScreen: null
    property string monitorName: ""
    property real monitorX: 0
    property real monitorY: 0
    property real monitorW: 1920
    property real monitorH: 1080
    property real monitorScale: 1.0
    property var visibleWindows: []

    // ---- Scroll capture state ----
    property bool scrollActive: false
    property string scrollOutPath: ""
    property string scrollPreviewPath: "/tmp/qs_scroll_preview.png"
    property int scrollPreviewSeq: 0
    property int scrollFrames: 0
    property int scrollWidth: 0
    property int scrollHeight: 0
    property string scrollWarnMsg: ""
    property bool scrollHudRight: true

    // ---- Screen recording state ----
    property bool recordActive: false
    property string recordPath: ""
    property int recordSeconds: 0

    // ---- Post-capture toast state ----
    property bool toastVisible: false
    property string toastPath: ""
    property string toastKind: "image" // "image" | "scroll" | "video"
    property string toastSubtitle: ""
    property int toastSeq: 0
    property bool toastHovered: false

    // ---- Pinned floating images ----
    property var pinnedImages: [] // [{ id, path, seq, x, y, w, h, opacity }]
    property int pinIdCounter: 1

    // ---- Annotation editor state ----
    property bool editorOpen: false
    property string editorPath: ""
    property int editorSeq: 0

    readonly property string scrollScript: Config.configDir + "/scripts/scroll_capture.py"
    readonly property string annotateScript: Config.configDir + "/scripts/annotate_image.py"

    function timestampStr() {
        const d = new Date();
        const pad = n => String(n).padStart(2, "0");
        return d.getFullYear() + pad(d.getMonth() + 1) + pad(d.getDate())
            + "-" + pad(d.getHours()) + pad(d.getMinutes()) + pad(d.getSeconds());
    }

    function nextShotPath(prefix) {
        return Config.expandHome(Config.captureSaveDir) + "/" + (prefix || "shot") + "-" + timestampStr() + ".png";
    }

    function nextRecordPath(ext) {
        return Config.expandHome(Config.recordingSaveDir) + "/rec-" + timestampStr() + "." + (ext || "mp4");
    }

    function resolveFocusedScreen() {
        const fm = Hyprland.focusedMonitor;
        if (fm) {
            for (let i = 0; i < Quickshell.screens.length; i++) {
                if (Quickshell.screens[i].name === fm.name) return Quickshell.screens[i];
            }
        }
        return Quickshell.screens.length > 0 ? Quickshell.screens[0] : null;
    }

    // ---- Public entrypoints ----
    function startCapture(mode, toggleIfOpen) {
        const m = String(mode || "smart").trim().toLowerCase();
        if (m === "fullscreen" || m === "full") {
            if (root.overlayOpen) { root.overlayOpen = false; return; }
            captureFullscreenNow();
            return;
        }
        if (m === "scroll" && root.scrollActive) {
            finishScrollCapture();
            return;
        }
        if (m === "record" && root.recordActive) {
            stopRecording();
            return;
        }
        if (toggleIfOpen && root.overlayOpen) {
            root.overlayOpen = false;
            return;
        }
        if (root.scrollActive) {
            Notify.status("Finish or cancel scrolling capture first");
            return;
        }
        if (root.recordActive) {
            stopRecording();
            return;
        }

        root.captureMode = (m === "smart" || m === "region" || m === "window" || m === "scroll" || m === "record")
            ? m : "smart";
        root.targetScreen = resolveFocusedScreen();
        root.toastVisible = false;
        prepProc.running = true;
    }

    function captureFullscreenNow() {
        const scr = resolveFocusedScreen();
        const mon = scr ? scr.name : "";
        const out = nextShotPath("shot");
        fullShotProc.outPath = out;
        fullShotProc.command = [
            "sh", "-c",
            "mkdir -p \"$(dirname \"$1\")\" && " +
            (mon ? "grim -o \"$2\" \"$1\"" : "grim \"$1\"") +
            " && wl-copy -t image/png < \"$1\" && echo OK",
            "sh", out, mon
        ];
        fullShotProc.running = true;
    }

    // ---- Step 1: Query monitor + visible windows + grab instant freeze frame ----
    Process {
        id: prepProc
        command: [
            "python3", "-c",
            "import json, subprocess, sys\n" +
            "mons = json.loads(subprocess.check_output(['hyprctl', 'monitors', '-j'], text=True))\n" +
            "fm = next((m for m in mons if m.get('focused')), mons[0] if mons else None)\n" +
            "if not fm:\n" +
            "    sys.exit(1)\n" +
            "mon_name = fm['name']\n" +
            "scale = float(fm.get('scale', 1.0) or 1.0)\n" +
            "transform = int(fm.get('transform', 0) or 0)\n" +
            "pw, ph = float(fm.get('width', 1920)), float(fm.get('height', 1080))\n" +
            "if transform in (1, 3, 5, 7):\n" +
            "    pw, ph = ph, pw\n" +
            "lw, lh = pw / scale, ph / scale\n" +
            "mx, my = float(fm.get('x', 0)), float(fm.get('y', 0))\n" +
            "ws_id = fm.get('activeWorkspace', {}).get('id')\n" +
            "clients = json.loads(subprocess.check_output(['hyprctl', 'clients', '-j'], text=True))\n" +
            "wins = []\n" +
            "for c in clients:\n" +
            "    if not c.get('mapped') or c.get('hidden'): continue\n" +
            "    if c.get('workspace', {}).get('id') != ws_id: continue\n" +
            "    at = c.get('at', [0, 0])\n" +
            "    sz = c.get('size', [0, 0])\n" +
            "    if sz[0] < 10 or sz[1] < 10: continue\n" +
            "    wins.append({\n" +
            "        'x': float(at[0]) - mx,\n" +
            "        'y': float(at[1]) - my,\n" +
            "        'w': float(sz[0]),\n" +
            "        'h': float(sz[1]),\n" +
            "        'title': str(c.get('title') or c.get('class') or 'Window'),\n" +
            "        'class': str(c.get('class') or ''),\n" +
            "        'floating': bool(c.get('floating'))\n" +
            "    })\n" +
            "# Floating windows on top for hit-testing\n" +
            "wins.sort(key=lambda w: 0 if w['floating'] else 1)\n" +
            "subprocess.run(['grim', '-o', mon_name, '/tmp/qs_capture_freeze.png'], check=True)\n" +
            "print(json.dumps({'name': mon_name, 'x': mx, 'y': my, 'w': lw, 'h': lh, 'scale': scale, 'windows': wins}))\n"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const data = JSON.parse(String(text || "{}"));
                    root.monitorName = String(data.name || "");
                    root.monitorX = Number(data.x) || 0;
                    root.monitorY = Number(data.y) || 0;
                    root.monitorW = Number(data.w) || 1920;
                    root.monitorH = Number(data.h) || 1080;
                    root.monitorScale = Number(data.scale) || 1.0;
                    root.visibleWindows = Array.isArray(data.windows) ? data.windows : [];
                    for (let i = 0; i < Quickshell.screens.length; i++) {
                        if (Quickshell.screens[i].name === root.monitorName) {
                            root.targetScreen = Quickshell.screens[i];
                            break;
                        }
                    }
                    root.freezeSeq++;
                    root.overlayOpen = true;
                } catch (e) {
                    console.warn("CaptureStudio prep parse error:", e);
                    Notify.status("Capture failed to initialize");
                }
            }
        }
    }

    // ---- Fullscreen shot process ----
    Process {
        id: fullShotProc
        property string outPath: ""
        stdout: StdioCollector {
            onStreamFinished: {
                if (String(text || "").indexOf("OK") !== -1) {
                    root.showToast(fullShotProc.outPath, "image", "Fullscreen · Copied");
                } else {
                    Notify.status("Fullscreen capture failed");
                }
            }
        }
    }

    // ---- Region crop from freeze frame (instant, zero flicker) ----
    function commitSelection(rx, ry, rw, rh) {
        root.overlayOpen = false;
        const x = Math.max(0, Math.round(rx));
        const y = Math.max(0, Math.round(ry));
        const w = Math.max(8, Math.round(rw));
        const h = Math.max(8, Math.round(rh));

        if (root.captureMode === "scroll") {
            const gx = Math.round(root.monitorX + x);
            const gy = Math.round(root.monitorY + y);
            // Dock scroll HUD on opposite side of selected region so grim never captures the HUD
            root.scrollHudRight = (x + w * 0.5) < (root.monitorW * 0.5);
            startScrollCapture(gx + "," + gy + " " + w + "x" + h);
            return;
        }

        if (root.captureMode === "record") {
            const gx = Math.round(root.monitorX + x);
            const gy = Math.round(root.monitorY + y);
            startRecording(gx + "," + gy + " " + w + "x" + h);
            return;
        }

        // Snapshot (smart / region / window) -> crop freeze frame
        const out = nextShotPath("shot");
        cropProc.outPath = out;
        cropProc.command = [
            "python3", root.annotateScript, "crop",
            "--src", root.freezePath,
            "--out", out,
            "--x", String(x),
            "--y", String(y),
            "--w", String(w),
            "--h", String(h),
            "--logical-w", String(root.monitorW),
            "--logical-h", String(root.monitorH),
            "--copy"
        ];
        cropProc.running = true;
    }

    Process {
        id: cropProc
        property string outPath: ""
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const info = JSON.parse(String(text || "{}"));
                    root.showToast(info.path || cropProc.outPath, "image",
                        (info.width || 0) + "×" + (info.height || 0) + " · Copied");
                } catch (e) {
                    root.showToast(cropProc.outPath, "image", "Saved & Copied");
                }
            }
        }
    }

    // =========================================================================
    // SCROLLING SCREENSHOT ENGINE
    // =========================================================================
    function startScrollCapture(geometry) {
        const out = nextShotPath("scroll");
        root.scrollOutPath = out;
        root.scrollFrames = 0;
        root.scrollWidth = 0;
        root.scrollHeight = 0;
        root.scrollWarnMsg = "";
        root.scrollActive = true;

        ShellState.scrollCapturing = true;
        ShellState.scrollFrames = 0;
        ShellState.scrollHeight = 0;
        ShellState.scrollStatus = "Scrolling…";

        // Small delay so overlay finishes unmapping before first frame grab
        scrollStartTimer.geometry = geometry;
        scrollStartTimer.outPath = out;
        scrollStartTimer.restart();
    }

    Timer {
        id: scrollStartTimer
        property string geometry: ""
        property string outPath: ""
        interval: 140
        repeat: false
        onTriggered: {
            scrollProc.command = [
                "python3", root.scrollScript,
                "--geometry", geometry,
                "--out", outPath,
                "--preview", root.scrollPreviewPath,
                "--interval", "0.16"
            ];
            scrollProc.running = true;
        }
    }

    function sendScrollCmd(cmd) {
        if (scrollProc.running) {
            scrollProc.write(cmd + "\n");
        }
    }

    function finishScrollCapture() {
        if (!root.scrollActive) return;
        sendScrollCmd("DONE");
    }

    function cancelScrollCapture() {
        if (!root.scrollActive) return;
        sendScrollCmd("CANCEL");
    }

    Process {
        id: scrollProc
        stdinEnabled: true
        stdout: SplitParser {
            onRead: data => {
                const line = String(data || "").trim();
                if (!line) return;
                try {
                    const msg = JSON.parse(line);
                    if (msg.type === "progress") {
                        root.scrollFrames = Number(msg.frames) || root.scrollFrames;
                        root.scrollWidth = Number(msg.width) || root.scrollWidth;
                        root.scrollHeight = Number(msg.height) || root.scrollHeight;
                        root.scrollWarnMsg = "";
                        root.scrollPreviewSeq++;
                        ShellState.scrollFrames = root.scrollFrames;
                        ShellState.scrollHeight = root.scrollHeight;
                        ShellState.scrollStatus = root.scrollFrames + " frames";
                    } else if (msg.type === "status") {
                        root.scrollWarnMsg = String(msg.message || "");
                        ShellState.scrollStatus = root.scrollWarnMsg || "Scroll slower";
                    } else if (msg.type === "done") {
                        root.scrollActive = false;
                        ShellState.scrollCapturing = false;
                        root.showToast(msg.path || root.scrollOutPath, "scroll",
                            (msg.width || 0) + "×" + (msg.height || 0) + " (" + (msg.frames || 1) + " frames) · Copied");
                    } else if (msg.type === "cancelled") {
                        root.scrollActive = false;
                        ShellState.scrollCapturing = false;
                        Notify.status("Scrolling capture cancelled");
                    } else if (msg.type === "error") {
                        root.scrollActive = false;
                        ShellState.scrollCapturing = false;
                        Notify.status("Scroll capture error: " + String(msg.message || ""));
                    }
                } catch (e) {}
            }
        }
        onExited: {
            if (root.scrollActive) {
                root.scrollActive = false;
                ShellState.scrollCapturing = false;
            }
        }
    }

    // =========================================================================
    // SCREEN RECORDING ENGINE (detached wf-recorder MP4 — survives shell reloads)
    // =========================================================================
    readonly property string recordStatePath: "/tmp/quickshell-recording.json"
    property int recordPid: 0
    property double recordStartMs: 0
    property bool _recordStopping: false

    function startRecording(geometry) {
        root.recordSeconds = 0;

        const saveDir = Config.expandHome(Config.recordingSaveDir);
        const outPath = nextRecordPath("mp4");
        root.recordPath = outPath;

        recordStartTimer.geometry = geometry;
        recordStartTimer.saveDir = saveDir;
        recordStartTimer.outPath = outPath;
        recordStartTimer.restart();
    }

    function finalizeRecording() {
        const wasActive = root.recordActive;
        const savedPath = root.recordPath;
        const elapsed = root.recordSeconds;
        root.recordActive = false;
        root._recordStopping = false;
        root.recordPid = 0;
        root.recordStartMs = 0;
        ShellState.recording = false;
        Quickshell.execDetached(["rm", "-f", root.recordStatePath]);
        if (!wasActive || !savedPath) return;

        Quickshell.execDetached([
            "sh", "-c",
            "printf 'file://%s\n' \"$1\" | wl-copy -t text/uri-list",
            "sh", savedPath
        ]);
        root.showToast(savedPath, "video",
            "MP4 · " + ShellState.formatMMSS(elapsed) + " · Saved");
    }

    Timer {
        id: recordStartTimer
        property string geometry: ""
        property string saveDir: ""
        property string outPath: ""
        interval: 150
        repeat: false
        onTriggered: {
            const startMs = Date.now();
            root.recordStartMs = startMs;
            root._recordStopping = false;

            // Launch wf-recorder in its own detached session (setsid) so closing or reloading
            // Quickshell never interrupts an active recording; persist PID + metadata to disk.
            let recCmd = "setsid wf-recorder -g \"$2\" -f \"$3\" </dev/null >/dev/null 2>&1 &";
            if (root.audioMode === "system") {
                recCmd = "MON=$(pactl get-default-sink 2>/dev/null).monitor; setsid wf-recorder -g \"$2\" --audio=\"$MON\" -f \"$3\" </dev/null >/dev/null 2>&1 &";
            } else if (root.audioMode === "mic") {
                recCmd = "setsid wf-recorder -g \"$2\" --audio -f \"$3\" </dev/null >/dev/null 2>&1 &";
            }
            const script =
                "mkdir -p \"$1\"; " + recCmd + " " +
                "PID=$!; " +
                "printf '{\"pid\":%s,\"path\":\"%s\",\"startMs\":%s}\\n' \"$PID\" \"$3\" \"$4\" > \"$5\"; " +
                "echo \"$PID\"";

            recordLaunchProc.command = [
                "sh", "-c", script, "sh",
                saveDir, geometry, outPath, String(startMs), root.recordStatePath
            ];
            root.recordActive = true;
            ShellState.recording = true;
            ShellState.recordingSeconds = 0;
            ShellState.recordingPath = root.recordPath;
            recordLaunchProc.running = true;
        }
    }

    function stopRecording() {
        if (!root.recordActive || root._recordStopping) return;
        root._recordStopping = true;
        if (root.recordPid > 0) {
            recordStopProc.command = [
                "sh", "-c",
                "PID=\"$1\"; kill -INT \"$PID\" 2>/dev/null || true; " +
                "for i in 1 2 3 4 5 6 7 8 9 10; do kill -0 \"$PID\" 2>/dev/null || break; sleep 0.15; done",
                "sh", String(root.recordPid)
            ];
            recordStopProc.running = true;
        } else {
            root.finalizeRecording();
        }
    }

    Process {
        id: recordLaunchProc
        stdout: StdioCollector {
            onStreamFinished: {
                const pid = parseInt(String(text || "").trim());
                if (!isNaN(pid) && pid > 0) {
                    root.recordPid = pid;
                }
            }
        }
    }

    Process {
        id: recordStopProc
        onExited: root.finalizeRecording()
    }

    // Re-attach to any running detached wf-recorder session after a Quickshell reload/restart.
    Process {
        id: recordRecoverProc
        command: [
            "sh", "-c",
            "if [ -f \"$1\" ]; then " +
            "  python3 -c 'import json,os,sys; d=json.load(open(sys.argv[1])); pid=int(d.get(\"pid\",0)); " +
            "os.kill(pid,0); print(json.dumps(d))' \"$1\" 2>/dev/null || { rm -f \"$1\"; echo '{}'; }; " +
            "else echo '{}'; fi",
            "sh", root.recordStatePath
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(String(text || "{}"));
                    const pid = Number(d.pid) || 0;
                    const path = String(d.path || "");
                    const startMs = Number(d.startMs) || 0;
                    if (pid > 0 && path.length > 0 && startMs > 0) {
                        root.recordPid = pid;
                        root.recordPath = path;
                        root.recordStartMs = startMs;
                        const secs = Math.max(0, Math.floor((Date.now() - startMs) / 1000));
                        root.recordSeconds = secs;
                        root.recordActive = true;
                        ShellState.recording = true;
                        ShellState.recordingPath = path;
                        ShellState.recordingSeconds = secs;
                    }
                } catch (e) {}
            }
        }
    }

    // Detect if the detached wf-recorder process exits externally.
    Process {
        id: recordAliveProc
        stdout: StdioCollector {
            onStreamFinished: {
                if (root.recordActive && !root._recordStopping && String(text || "").trim() === "dead") {
                    root.finalizeRecording();
                }
            }
        }
    }

    Timer {
        id: recordClock
        interval: 1000
        repeat: true
        running: root.recordActive
        onTriggered: {
            if (root.recordStartMs > 0) {
                root.recordSeconds = Math.max(0, Math.floor((Date.now() - root.recordStartMs) / 1000));
            } else {
                root.recordSeconds++;
            }
            ShellState.recordingSeconds = root.recordSeconds;
            if (root.recordPid > 0 && !root._recordStopping && !recordAliveProc.running && (root.recordSeconds % 2 === 0)) {
                recordAliveProc.command = [
                    "sh", "-c",
                    "kill -0 \"$1\" 2>/dev/null && echo alive || echo dead",
                    "sh", String(root.recordPid)
                ];
                recordAliveProc.running = true;
            }
        }
    }

    Component.onCompleted: recordRecoverProc.running = true

    // ---- Wire ShellState bar-pill signals ----
    Connections {
        target: ShellState
        function onStopRecordingRequested() { root.stopRecording(); }
        function onFinishScrollRequested() { root.finishScrollCapture(); }
        function onCancelScrollRequested() { root.cancelScrollCapture(); }
    }

    // =========================================================================
    // POST-CAPTURE ACTIONS (Toast, OCR, Pin, Annotate, Clipboard Edit)
    // =========================================================================
    function showToast(path, kind, subtitle) {
        root.toastPath = String(path || "");
        root.toastKind = String(kind || "image");
        root.toastSubtitle = String(subtitle || "Saved");
        root.toastSeq++;
        root.toastVisible = true;
        toastAutoHide.restart();
    }

    Timer {
        id: toastAutoHide
        interval: 8000
        repeat: false
        onTriggered: {
            if (!root.toastHovered) root.toastVisible = false;
        }
    }

    function copyImageToClipboard(path) {
        if (!path) return;
        Quickshell.execDetached(["sh", "-c", "wl-copy -t image/png < \"$1\"", "sh", path]);
        Notify.status("Copied image to clipboard");
    }

    function runOcr(path) {
        if (!path) return;
        Notify.status("Running OCR…");
        ocrProc.command = [
            "sh", "-c",
            "if command -v dsearch >/dev/null 2>&1; then " +
            "  dsearch ocr file \"$1\"; " +
            "elif command -v tesseract >/dev/null 2>&1; then " +
            "  TXT=$(tesseract \"$1\" stdout 2>/dev/null); printf '%s' \"$TXT\" | wl-copy; echo \"$TXT\"; " +
            "else echo '__NO_OCR__'; fi",
            "sh", path
        ];
        ocrProc.running = true;
    }

    Process {
        id: ocrProc
        stdout: StdioCollector {
            onStreamFinished: {
                const out = String(text || "").trim();
                if (out === "__NO_OCR__") {
                    Notify.status("No OCR backend found (dsearch/tesseract)");
                } else if (out.length > 0) {
                    // Ensure text is on clipboard if printed
                    Quickshell.execDetached(["sh", "-c", "printf '%s' \"$1\" | wl-copy", "sh", out]);
                    const snippet = out.replace(/\s+/g, " ").slice(0, 64);
                    Notify.status("OCR copied: " + snippet);
                } else {
                    Notify.status("OCR finished");
                }
            }
        }
    }

    function pinImage(path) {
        if (!path) return;
        const list = root.pinnedImages.slice();
        const offset = (list.length % 5) * 28;
        list.push({
            id: root.pinIdCounter++,
            path: String(path),
            seq: Date.now(),
            x: 80 + offset,
            y: 80 + offset,
            w: 420,
            h: 280,
            opacity: 1.0
        });
        root.pinnedImages = list;
        root.toastVisible = false;
    }

    function removePin(pinId) {
        root.pinnedImages = root.pinnedImages.filter(p => p.id !== pinId);
    }

    function openEditor(path) {
        if (!path) return;
        root.toastVisible = false;
        root.editorPath = String(path);
        root.editorSeq++;
        root.editorOpen = true;
    }

    function openClipboardEditor() {
        const tmp = "/tmp/qs_clip_edit_" + timestampStr() + ".png";
        clipReadProc.outPath = tmp;
        clipReadProc.command = [
            "sh", "-c",
            "wl-paste -t image/png > \"$1\" 2>/dev/null && [ -s \"$1\" ] && echo OK || (rm -f \"$1\"; echo EMPTY)",
            "sh", tmp
        ];
        clipReadProc.running = true;
    }

    Process {
        id: clipReadProc
        property string outPath: ""
        stdout: StdioCollector {
            onStreamFinished: {
                if (String(text || "").indexOf("OK") !== -1) {
                    root.openEditor(clipReadProc.outPath);
                } else {
                    Notify.status("Clipboard does not contain a PNG image");
                }
            }
        }
    }

    // ---- IPC Handler ----
    IpcHandler {
        target: "capture"
        function toggle(mode: string): void { root.startCapture(mode || "smart", true); }
        function open(mode: string): void { root.startCapture(mode || "smart", false); }
        function region(): void { root.startCapture("region", true); }
        function window(): void { root.startCapture("window", true); }
        function fullscreen(): void { root.startCapture("fullscreen", false); }
        function scroll(): void { root.startCapture("scroll", true); }
        function record(): void { root.startCapture("record", true); }
        function stop(): void {
            if (root.recordActive) root.stopRecording();
            else if (root.scrollActive) root.finishScrollCapture();
            else root.overlayOpen = false;
        }
        function finishScroll(): void { root.finishScrollCapture(); }
        function cancel(): void {
            if (root.scrollActive) root.cancelScrollCapture();
            else if (root.recordActive) root.stopRecording();
            root.overlayOpen = false;
            root.editorOpen = false;
        }
        function pin(path: string): void { root.pinImage(path); }
        function edit(path: string): void { root.openEditor(path); }
        function clipboardEdit(): void { root.openClipboardEditor(); }
    }

    // =========================================================================
    // UI 1: INTERACTIVE FREEZE-FRAME CAPTURE OVERLAY
    // =========================================================================
    LazyLoader {
        id: overlayLoader
        active: root.overlayOpen

        PanelWindow {
            id: capWin
            screen: root.targetScreen
            anchors { top: true; bottom: true; left: true; right: true }
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-capture"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

            property bool dragging: false
            property real startX: 0
            property real startY: 0
            property real curX: 0
            property real curY: 0
            property real mouseX: -1
            property real mouseY: -1
            property var hoveredWin: null

            readonly property real selX: dragging ? Math.min(startX, curX) : (hoveredWin ? hoveredWin.x : 0)
            readonly property real selY: dragging ? Math.min(startY, curY) : (hoveredWin ? hoveredWin.y : 0)
            readonly property real selW: dragging ? Math.abs(curX - startX) : (hoveredWin ? hoveredWin.w : 0)
            readonly property real selH: dragging ? Math.abs(curY - startY) : (hoveredWin ? hoveredWin.h : 0)
            readonly property bool hasSelection: (dragging && selW >= 6 && selH >= 6)
                                              || (!dragging && hoveredWin !== null)

            function hitTestWindow(mx, my) {
                if (root.captureMode === "region") return null;
                for (let i = 0; i < root.visibleWindows.length; i++) {
                    const w = root.visibleWindows[i];
                    if (mx >= w.x && mx <= w.x + w.w && my >= w.y && my <= w.y + w.h) {
                        return w;
                    }
                }
                return null;
            }

            FocusScope {
                anchors.fill: parent
                focus: true
                Component.onCompleted: Qt.callLater(() => forceActiveFocus())

                Keys.onPressed: (ev) => {
                    if (ev.key === Qt.Key_Escape) {
                        root.overlayOpen = false;
                        ev.accepted = true;
                    } else if ((ev.modifiers & Qt.ControlModifier) && ev.key === Qt.Key_A) {
                        root.commitSelection(0, 0, capWin.width, capWin.height);
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_1) {
                        root.captureMode = "smart";
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_2 || ev.key === Qt.Key_S) {
                        root.captureMode = "scroll";
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_3 || ev.key === Qt.Key_R) {
                        root.captureMode = "record";
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_Return || ev.key === Qt.Key_Enter) {
                        root.commitSelection(0, 0, capWin.width, capWin.height);
                        ev.accepted = true;
                    }
                }

                // Frozen monitor background
                Image {
                    anchors.fill: parent
                    source: root.freezeSeq > 0 ? ("file://" + root.freezePath + "?s=" + root.freezeSeq) : ""
                    cache: false
                    fillMode: Image.Stretch
                    smooth: false
                }

                // 4-rect dim scrim leaving the active selection crystal-clear
                Item {
                    anchors.fill: parent
                    visible: capWin.hasSelection
                    Rectangle { x: 0; y: 0; width: parent.width; height: Math.max(0, capWin.selY); color: Qt.rgba(0, 0, 0, 0.48) }
                    Rectangle { x: 0; y: capWin.selY + capWin.selH; width: parent.width; height: Math.max(0, parent.height - (capWin.selY + capWin.selH)); color: Qt.rgba(0, 0, 0, 0.48) }
                    Rectangle { x: 0; y: capWin.selY; width: Math.max(0, capWin.selX); height: capWin.selH; color: Qt.rgba(0, 0, 0, 0.48) }
                    Rectangle { x: capWin.selX + capWin.selW; y: capWin.selY; width: Math.max(0, parent.width - (capWin.selX + capWin.selW)); height: capWin.selH; color: Qt.rgba(0, 0, 0, 0.48) }
                }
                Rectangle {
                    anchors.fill: parent
                    visible: !capWin.hasSelection
                    color: Qt.rgba(0, 0, 0, 0.36)
                }

                // Crosshair guides while positioning
                Rectangle {
                    visible: capWin.mouseX >= 0 && !capWin.dragging
                    x: capWin.mouseX; y: 0; width: 1; height: parent.height
                    color: Theme.alpha(Theme.primary, 0.45)
                }
                Rectangle {
                    visible: capWin.mouseY >= 0 && !capWin.dragging
                    x: 0; y: capWin.mouseY; width: parent.width; height: 1
                    color: Theme.alpha(Theme.primary, 0.45)
                }

                // Crisp selection outline + dimension badge
                Rectangle {
                    visible: capWin.hasSelection
                    x: capWin.selX
                    y: capWin.selY
                    width: capWin.selW
                    height: capWin.selH
                    color: "transparent"
                    border.width: 2
                    border.color: (root.captureMode === "record")
                        ? Theme.error
                        : (root.captureMode === "scroll" ? Theme.warning : Theme.primary)

                    Rectangle {
                        x: 0
                        y: (capWin.selY > 30) ? -28 : 6
                        width: dimLbl.implicitWidth + 16
                        height: 22
                        radius: Config.cornerRadius
                        color: Theme.alpha(Theme.surface, 0.94)
                        border.width: 1
                        border.color: parent.border.color

                        Text {
                            id: dimLbl
                            anchors.centerIn: parent
                            text: {
                                const sz = Math.round(capWin.selW) + " × " + Math.round(capWin.selH);
                                if (!capWin.dragging && capWin.hoveredWin) {
                                    return sz + "  ·  " + String(capWin.hoveredWin.title).slice(0, 32);
                                }
                                return sz;
                            }
                            color: Theme.foreground
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.bold: true
                        }
                    }
                }

                // Pointer selection area
                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    cursorShape: Qt.CrossCursor

                    onPositionChanged: (m) => {
                        capWin.mouseX = m.x;
                        capWin.mouseY = m.y;
                        if (capWin.dragging) {
                            capWin.curX = m.x;
                            capWin.curY = m.y;
                        } else {
                            capWin.hoveredWin = capWin.hitTestWindow(m.x, m.y);
                        }
                    }

                    onPressed: (m) => {
                        if (m.button === Qt.RightButton) {
                            root.overlayOpen = false;
                            return;
                        }
                        capWin.dragging = true;
                        capWin.startX = m.x;
                        capWin.startY = m.y;
                        capWin.curX = m.x;
                        capWin.curY = m.y;
                    }

                    onReleased: (m) => {
                        if (m.button !== Qt.LeftButton || !capWin.dragging) return;
                        capWin.dragging = false;
                        const dx = Math.abs(m.x - capWin.startX);
                        const dy = Math.abs(m.y - capWin.startY);

                        if (dx >= 10 && dy >= 10) {
                            root.commitSelection(
                                Math.min(capWin.startX, m.x),
                                Math.min(capWin.startY, m.y),
                                dx, dy
                            );
                        } else {
                            // Single click: pick hovered window, or full monitor if open space
                            const win = capWin.hitTestWindow(m.x, m.y);
                            if (win) {
                                root.commitSelection(win.x, win.y, win.w, win.h);
                            } else {
                                root.commitSelection(0, 0, capWin.width, capWin.height);
                            }
                        }
                    }
                }

                // Floating mode & action HUD toolbar at top center
                Rectangle {
                    id: hudBar
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.top: parent.top
                    anchors.topMargin: 18
                    width: hudRow.implicitWidth + 20
                    height: 38
                    radius: Config.cornerRadius
                    color: Theme.alpha(Theme.surface, 0.94)
                    border.width: 1
                    border.color: Theme.outline_variant
                    z: 20

                    // Block click-through onto selection canvas
                    MouseArea { anchors.fill: parent }

                    RowLayout {
                        id: hudRow
                        anchors.centerIn: parent
                        spacing: 6

                        // 1. Snap (Region / Window) — primary default
                        Rectangle {
                            readonly property bool sel: root.captureMode === "smart" || root.captureMode === "region" || root.captureMode === "window"
                            implicitWidth: snapRow.implicitWidth + 14
                            height: 26
                            radius: Config.cornerRadius
                            color: sel ? Theme.primary : (snapM.containsMouse ? Theme.surface_variant : "transparent")
                            Row {
                                id: snapRow
                                anchors.centerIn: parent
                                spacing: 5
                                Text { text: "󰄀"; font.family: Theme.fontFamily; font.pixelSize: 12; color: parent.parent.sel ? Theme.on_primary : Theme.foreground }
                                Text { text: "Snap"; font.family: Theme.fontFamily; font.pixelSize: 11; font.bold: parent.parent.sel; color: parent.parent.sel ? Theme.on_primary : Theme.foreground }
                            }
                            MouseArea {
                                id: snapM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: root.captureMode = "smart"
                            }
                        }

                        // 2. Fullscreen capture (Ctrl+A) — before Record
                        Rectangle {
                            implicitWidth: fullRow.implicitWidth + 14
                            height: 26
                            radius: Config.cornerRadius
                            color: fullM.containsMouse ? Theme.surface_variant : "transparent"
                            Row {
                                id: fullRow
                                anchors.centerIn: parent
                                spacing: 5
                                Text { text: "󰍹"; font.family: Theme.fontFamily; font.pixelSize: 12; color: Theme.foreground }
                                Text { text: "Fullscreen"; font.family: Theme.fontFamily; font.pixelSize: 11; color: Theme.foreground }
                                Text { text: "Ctrl+A"; font.family: Theme.fontFamily; font.pixelSize: 9; color: Theme.on_surface_variant; anchors.verticalCenter: parent.verticalCenter }
                            }
                            MouseArea {
                                id: fullM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: root.commitSelection(0, 0, capWin.width, capWin.height)
                            }
                        }

                        // 3. Scrolling screenshot
                        Rectangle {
                            readonly property bool sel: root.captureMode === "scroll"
                            implicitWidth: scrollRow.implicitWidth + 14
                            height: 26
                            radius: Config.cornerRadius
                            color: sel ? Theme.primary : (scrollM.containsMouse ? Theme.surface_variant : "transparent")
                            Row {
                                id: scrollRow
                                anchors.centerIn: parent
                                spacing: 5
                                Text { text: "󰹑"; font.family: Theme.fontFamily; font.pixelSize: 12; color: parent.parent.sel ? Theme.on_primary : Theme.foreground }
                                Text { text: "Scroll"; font.family: Theme.fontFamily; font.pixelSize: 11; font.bold: parent.parent.sel; color: parent.parent.sel ? Theme.on_primary : Theme.foreground }
                            }
                            MouseArea {
                                id: scrollM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: root.captureMode = "scroll"
                            }
                        }

                        Rectangle { width: 1; height: 18; color: Theme.outline_variant }

                        // 4. Record Screen (MP4)
                        Rectangle {
                            readonly property bool sel: root.captureMode === "record"
                            implicitWidth: recRow.implicitWidth + 14
                            height: 26
                            radius: Config.cornerRadius
                            color: sel ? Theme.error : (recM.containsMouse ? Theme.surface_variant : "transparent")
                            Row {
                                id: recRow
                                anchors.centerIn: parent
                                spacing: 5
                                Text { text: "󰑋"; font.family: Theme.fontFamily; font.pixelSize: 12; color: parent.parent.sel ? Theme.on_primary : Theme.foreground }
                                Text { text: "Record"; font.family: Theme.fontFamily; font.pixelSize: 11; font.bold: parent.parent.sel; color: parent.parent.sel ? Theme.on_primary : Theme.foreground }
                            }
                            MouseArea {
                                id: recM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: root.captureMode = "record"
                            }
                        }

                        // Audio mode toggle (shown in Record mode)
                        Rectangle {
                            visible: root.captureMode === "record"
                            implicitWidth: audRow.implicitWidth + 12
                            height: 26
                            radius: Config.cornerRadius
                            color: root.audioMode !== "none" ? Theme.alpha(Theme.primary, 0.22) : Theme.surface_variant
                            border.width: 1; border.color: Theme.outline_variant
                            Row {
                                id: audRow; anchors.centerIn: parent; spacing: 4
                                Text {
                                    text: root.audioMode === "none" ? "󰖁" : (root.audioMode === "system" ? "󰕾" : "󰍬")
                                    font.family: Theme.fontFamily; font.pixelSize: 11; color: Theme.foreground
                                }
                                Text {
                                    text: root.audioMode === "none" ? "Muted" : (root.audioMode === "system" ? "System" : "Mic")
                                    font.family: Theme.fontFamily; font.pixelSize: 10; color: Theme.foreground
                                }
                            }
                            MouseArea {
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (root.audioMode === "none") root.audioMode = "system";
                                    else if (root.audioMode === "system") root.audioMode = "mic";
                                    else root.audioMode = "none";
                                }
                            }
                        }

                        Rectangle { width: 1; height: 18; color: Theme.outline_variant }

                        // Cancel button
                        Rectangle {
                            width: 26; height: 26; radius: Config.cornerRadius
                            color: escM.containsMouse ? Theme.alpha(Theme.error, 0.22) : "transparent"
                            Text { anchors.centerIn: parent; text: "󰅖"; font.family: Theme.fontFamily; font.pixelSize: 12; color: Theme.on_surface_variant }
                            MouseArea {
                                id: escM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: root.overlayOpen = false
                            }
                        }
                    }
                }

                // Bottom helper hint
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 18
                    width: hintTxt.implicitWidth + 24
                    height: 26
                    radius: Config.cornerRadius
                    color: Theme.alpha(Theme.surface, 0.88)
                    border.width: 1; border.color: Theme.outline_variant
                    Text {
                        id: hintTxt
                        anchors.centerIn: parent
                        text: root.captureMode === "scroll"
                            ? "Scroll mode · Drag or click a scrollable area, scroll slowly downwards, then click Finish"
                            : (root.captureMode === "record"
                                ? "Drag region or click window to start recording · Ctrl+A Fullscreen · Esc cancel"
                                : "Drag for region · Click window · Ctrl+A Fullscreen · S Scroll · R Record · Esc cancel")
                        color: Theme.on_surface_variant
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                    }
                }
            }
        }
    }

    // =========================================================================
    // UI 2: NON-BLOCKING FLOATING SCROLLING CAPTURE HUD
    // =========================================================================
    LazyLoader {
        id: scrollHudLoader
        active: root.scrollActive

        PanelWindow {
            id: scrollHud
            screen: root.targetScreen
            anchors {
                top: true
                right: root.scrollHudRight
                left: !root.scrollHudRight
            }
            margins.top: Theme.barHeight + Theme.barMargin + 16
            margins.right: 16
            margins.left: 16
            implicitWidth: 232
            implicitHeight: scrollCol.implicitHeight + 22
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-capture-hud"
            // None so user can freely scroll the underlying window!
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            Rectangle {
                anchors.fill: parent
                radius: Config.cornerRadius
                color: Theme.alpha(Theme.surface, 0.96)
                border.width: 1
                border.color: root.scrollWarnMsg.length > 0 ? Theme.warning : Theme.primary

                ColumnLayout {
                    id: scrollCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 11
                    spacing: 8

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6
                        Rectangle {
                            width: 8; height: 8; radius: Config.cornerRadius; color: Theme.primary
                            SequentialAnimation on opacity {
                                loops: Animation.Infinite
                                NumberAnimation { to: 0.25; duration: 600 }
                                NumberAnimation { to: 1.0; duration: 600 }
                            }
                        }
                        Text {
                            text: "SCROLL CAPTURE"
                            color: Theme.foreground
                            font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true
                            Layout.fillWidth: true
                        }
                        Text {
                            text: root.scrollFrames + "f · " + root.scrollHeight + "px"
                            color: Theme.primary
                            font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap
                        text: root.scrollWarnMsg.length > 0
                            ? ("⚠ " + root.scrollWarnMsg)
                            : "Scroll smoothly downward inside the target window…"
                        color: root.scrollWarnMsg.length > 0 ? Theme.warning : Theme.on_surface_variant
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                    }

                    // Live stitched strip preview
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 160
                        radius: Config.cornerRadius
                        color: Theme.alpha(Theme.background, 0.7)
                        border.width: 1; border.color: Theme.outline_variant
                        clip: true

                        Image {
                            anchors.fill: parent
                            anchors.margins: 4
                            source: root.scrollPreviewSeq > 0 ? ("file://" + root.scrollPreviewPath + "?s=" + root.scrollPreviewSeq) : ""
                            cache: false
                            fillMode: Image.PreserveAspectFit
                            smooth: true
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Rectangle {
                            Layout.fillWidth: true; height: 28; radius: Config.cornerRadius
                            color: Theme.primary
                            Text { anchors.centerIn: parent; text: "󰄬 Finish"; color: Theme.on_primary; font.family: Theme.fontFamily; font.pixelSize: 11; font.bold: true }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.finishScrollCapture() }
                        }

                        Rectangle {
                            width: 52; height: 28; radius: Config.cornerRadius
                            color: snapM.containsMouse ? Theme.surface_variant : Theme.alpha(Theme.surface_variant, 0.6)
                            border.width: 1; border.color: Theme.outline_variant
                            Text { anchors.centerIn: parent; text: "Snap"; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10 }
                            MouseArea { id: snapM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.sendScrollCmd("SNAP") }
                        }

                        Rectangle {
                            width: 28; height: 28; radius: Config.cornerRadius
                            color: cnlM.containsMouse ? Theme.alpha(Theme.error, 0.22) : Theme.alpha(Theme.surface_variant, 0.6)
                            border.width: 1; border.color: Theme.outline_variant
                            Text { anchors.centerIn: parent; text: "󰅖"; color: Theme.error; font.family: Theme.fontFamily; font.pixelSize: 11 }
                            MouseArea { id: cnlM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.cancelScrollCapture() }
                        }
                    }
                }
            }
        }
    }

    // =========================================================================
    // UI 3: POST-CAPTURE PREVIEW TOAST
    // =========================================================================
    LazyLoader {
        id: toastLoader
        active: root.toastVisible

        PanelWindow {
            id: toastWin
            screen: root.targetScreen || (Quickshell.screens.length > 0 ? Quickshell.screens[0] : null)
            anchors { bottom: true; right: true }
            margins.bottom: 18
            margins.right: 18
            implicitWidth: 320
            implicitHeight: toastCol.implicitHeight + 20
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-capture-toast"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            HoverHandler {
                onHoveredChanged: {
                    root.toastHovered = hovered;
                    if (!hovered && root.toastVisible) toastAutoHide.restart();
                }
            }

            Rectangle {
                id: toastCard
                width: parent.width
                height: parent.height
                property bool entered: false
                y: entered ? 0 : 14
                opacity: entered ? 1.0 : 0.0
                Behavior on y { NumberAnimation { duration: 185; easing.type: Easing.OutCubic } }
                Behavior on opacity { NumberAnimation { duration: 165; easing.type: Easing.OutCubic } }
                Component.onCompleted: Qt.callLater(() => toastCard.entered = true)
                radius: Config.cornerRadius
                color: Theme.alpha(Theme.surface, 0.96)
                border.width: 1
                border.color: Theme.outline_variant

                ColumnLayout {
                    id: toastCol
                    anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                    anchors.margins: 10
                    spacing: 8

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6
                        Text {
                            text: (root.toastKind === "video") ? "󰑋 Recording Saved"
                                : (root.toastKind === "scroll" ? "󰹑 Scrolling Capture" : "󰄀 Screenshot Saved")
                            color: Theme.foreground
                            font.family: Theme.fontFamily; font.pixelSize: 11; font.bold: true
                            Layout.fillWidth: true
                        }
                        Text {
                            text: root.toastSubtitle
                            color: Theme.on_surface_variant
                            font.family: Theme.fontFamily; font.pixelSize: 10
                        }
                        Rectangle {
                            width: 20; height: 20; radius: Config.cornerRadius
                            color: tcM.containsMouse ? Theme.surface_variant : "transparent"
                            Text { anchors.centerIn: parent; text: "󰅖"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 11 }
                            MouseArea { id: tcM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.toastVisible = false }
                        }
                    }

                    // Preview image (for PNG / Scroll)
                    Rectangle {
                        visible: root.toastKind !== "video"
                        Layout.fillWidth: true
                        Layout.preferredHeight: 132
                        radius: Config.cornerRadius
                        color: Theme.alpha(Theme.background, 0.7)
                        border.width: 1; border.color: Theme.outline_variant
                        clip: true

                        Image {
                            anchors.fill: parent
                            anchors.margins: 4
                            source: root.toastPath ? ("file://" + root.toastPath + "?s=" + root.toastSeq) : ""
                            cache: false
                            fillMode: Image.PreserveAspectFit
                            smooth: true
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (root.toastKind === "image" || root.toastKind === "scroll") {
                                    root.openEditor(root.toastPath);
                                } else {
                                    Quickshell.execDetached(["xdg-open", root.toastPath]);
                                }
                            }
                        }
                    }

                    // Action row
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 5

                        Repeater {
                            model: (root.toastKind === "image" || root.toastKind === "scroll")
                                ? [
                                    { id: "edit",   glyph: "󰏫", label: "Edit" },
                                    { id: "pin",    glyph: "󰐃", label: "Pin" },
                                    { id: "ocr",    glyph: "󰊄", label: "OCR" },
                                    { id: "copy",   glyph: "󰆏", label: "Copy" },
                                    { id: "folder", glyph: "󰉋", label: "" },
                                    { id: "delete", glyph: "󰆴", label: "" }
                                  ]
                                : [
                                    { id: "open",   glyph: "󰐊", label: "Play" },
                                    { id: "folder", glyph: "󰉋", label: "Folder" },
                                    { id: "delete", glyph: "󰆴", label: "Delete" }
                                  ]
                            delegate: Rectangle {
                                id: actBtn
                                required property var modelData
                                Layout.fillWidth: modelData.label.length > 0
                                Layout.preferredWidth: modelData.label.length > 0 ? -1 : 28
                                height: 26
                                radius: Config.cornerRadius
                                color: actM.containsMouse
                                    ? (modelData.id === "delete" ? Theme.alpha(Theme.error, 0.25) : Theme.primary)
                                    : Theme.alpha(Theme.surface_variant, 0.72)
                                border.width: 1; border.color: Theme.outline_variant

                                Row {
                                    anchors.centerIn: parent
                                    spacing: 4
                                    Text {
                                        text: actBtn.modelData.glyph
                                        font.family: Theme.fontFamily; font.pixelSize: 11
                                        color: actM.containsMouse && actBtn.modelData.id !== "delete"
                                            ? Theme.on_primary
                                            : (actBtn.modelData.id === "delete" ? Theme.error : Theme.foreground)
                                    }
                                    Text {
                                        visible: actBtn.modelData.label.length > 0
                                        text: actBtn.modelData.label
                                        font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true
                                        color: actM.containsMouse && actBtn.modelData.id !== "delete"
                                            ? Theme.on_primary : Theme.foreground
                                    }
                                }
                                MouseArea {
                                    id: actM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        const a = actBtn.modelData.id;
                                        if (a === "edit") root.openEditor(root.toastPath);
                                        else if (a === "pin") root.pinImage(root.toastPath);
                                        else if (a === "ocr") root.runOcr(root.toastPath);
                                        else if (a === "copy") root.copyImageToClipboard(root.toastPath);
                                        else if (a === "open") { root.toastVisible = false; Quickshell.execDetached(["xdg-open", root.toastPath]); }
                                        else if (a === "folder") {
                                            root.toastVisible = false;
                                            const dir = root.toastPath.replace(/\/[^\/]+$/, "");
                                            Quickshell.execDetached(["xdg-open", dir]);
                                        } else if (a === "delete") {
                                            Quickshell.execDetached(["rm", "-f", root.toastPath]);
                                            root.toastVisible = false;
                                            Notify.status("Deleted capture");
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // =========================================================================
    // UI 4: FLOATING PINNED IMAGES (always-on-top reference overlay)
    // =========================================================================
    Variants {
        model: root.pinnedImages
        PanelWindow {
            id: pinWin
            required property var modelData
            screen: root.targetScreen || (Quickshell.screens.length > 0 ? Quickshell.screens[0] : null)
            anchors { top: true; left: true }
            margins.left: pinX
            margins.top: pinY
            implicitWidth: pinW
            implicitHeight: pinH
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-pin"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            property int pinX: Number(modelData.x) || 80
            property int pinY: Number(modelData.y) || 80
            property int pinW: Number(modelData.w) || 420
            property int pinH: Number(modelData.h) || 280
            property real pinOpacity: Number(modelData.opacity) || 1.0

            Rectangle {
                id: pinCard
                anchors.fill: parent
                radius: Config.cornerRadius
                opacity: pinWin.pinOpacity
                color: Theme.alpha(Theme.surface, 0.92)
                border.width: 2
                border.color: pinHover.hovered ? Theme.primary : Theme.outline_variant
                clip: true

                HoverHandler { id: pinHover }

                Image {
                    id: pinImg
                    anchors.fill: parent
                    anchors.margins: 2
                    source: "file://" + pinWin.modelData.path + "?s=" + pinWin.modelData.seq
                    cache: false
                    fillMode: Image.PreserveAspectFit
                    smooth: true
                    onStatusChanged: {
                        if (status === Image.Ready && implicitWidth > 0 && implicitHeight > 0) {
                            const maxW = 520, maxH = 420;
                            const scale = Math.min(1.0, maxW / implicitWidth, maxH / implicitHeight);
                            pinWin.pinW = Math.max(140, Math.round(implicitWidth * scale) + 4);
                            pinWin.pinH = Math.max(90, Math.round(implicitHeight * scale) + 4);
                        }
                    }
                }

                // Drag to reposition + scroll to zoom
                MouseArea {
                    anchors.fill: parent
                    property real grabX: 0
                    property real grabY: 0
                    cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                    onPressed: (m) => { grabX = m.x; grabY = m.y; }
                    onPositionChanged: (m) => {
                        if (!pressed) return;
                        pinWin.pinX = Math.max(0, Math.round(pinWin.pinX + (m.x - grabX)));
                        pinWin.pinY = Math.max(0, Math.round(pinWin.pinY + (m.y - grabY)));
                    }
                    onWheel: (w) => {
                        const factor = w.angleDelta.y > 0 ? 1.1 : 0.9;
                        const nw = Math.max(140, Math.min(1200, Math.round(pinWin.pinW * factor)));
                        const nh = Math.max(90, Math.min(900, Math.round(pinWin.pinH * factor)));
                        pinWin.pinW = nw;
                        pinWin.pinH = nh;
                    }
                }

                // Hover toolbar
                Rectangle {
                    visible: pinHover.hovered
                    anchors.top: parent.top
                    anchors.right: parent.right
                    anchors.margins: 6
                    width: pinBarRow.implicitWidth + 10
                    height: 24
                    radius: Config.cornerRadius
                    color: Theme.alpha(Theme.surface, 0.94)
                    border.width: 1; border.color: Theme.outline_variant
                    z: 10

                    Row {
                        id: pinBarRow
                        anchors.centerIn: parent
                        spacing: 4

                        Text {
                            text: "󰆏"
                            font.family: Theme.fontFamily; font.pixelSize: 11; color: Theme.foreground
                            padding: 3
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.copyImageToClipboard(pinWin.modelData.path) }
                        }
                        Text {
                            text: "󰏫"
                            font.family: Theme.fontFamily; font.pixelSize: 11; color: Theme.foreground
                            padding: 3
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.openEditor(pinWin.modelData.path) }
                        }
                        Text {
                            text: pinWin.pinOpacity < 0.9 ? "󰛐" : "󰛑"
                            font.family: Theme.fontFamily; font.pixelSize: 11; color: Theme.foreground
                            padding: 3
                            MouseArea {
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: pinWin.pinOpacity = (pinWin.pinOpacity < 0.9) ? 1.0 : 0.58
                            }
                        }
                        Text {
                            text: "󰅖"
                            font.family: Theme.fontFamily; font.pixelSize: 11; color: Theme.error
                            padding: 3
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.removePin(pinWin.modelData.id) }
                        }
                    }
                }
            }
        }
    }

    // =========================================================================
    // UI 5: BUILT-IN ANNOTATION EDITOR
    // =========================================================================
    LazyLoader {
        id: editorLoader
        active: root.editorOpen

        PanelWindow {
            id: edWin
            screen: root.targetScreen || (Quickshell.screens.length > 0 ? Quickshell.screens[0] : null)
            anchors { top: true; bottom: true; left: true; right: true }
            color: Qt.rgba(0, 0, 0, 0.78)
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-editor"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

            property string activeTool: "arrow" // "arrow" | "rect" | "pen" | "highlight" | "blur" | "text"
            property string activeColor: "#ef4444"
            property int strokeWidth: 4
            property var ops: []
            property var draftOp: null
            property bool textPromptOpen: false
            property real textNormX: 0.5
            property real textNormY: 0.5

            function saveAndFinish(alsoPin) {
                if (ops.length === 0) {
                    root.copyImageToClipboard(root.editorPath);
                    if (alsoPin) root.pinImage(root.editorPath);
                    root.editorOpen = false;
                    return;
                }
                const opsFile = "/tmp/qs_annotate_ops.json";
                annSaveProc.alsoPin = !!alsoPin;
                annSaveProc.command = [
                    "python3", "-c",
                    "import sys, subprocess\n" +
                    "open(sys.argv[1], 'w').write(sys.argv[2])\n" +
                    "subprocess.run(['python3', sys.argv[3], 'annotate', '--src', sys.argv[4], '--out', sys.argv[4], '--ops-json', sys.argv[1], '--copy'], check=True)\n" +
                    "print('OK')",
                    opsFile, JSON.stringify(edWin.ops), root.annotateScript, root.editorPath
                ];
                annSaveProc.running = true;
            }

            Process {
                id: annSaveProc
                property bool alsoPin: false
                stdout: StdioCollector {
                    onStreamFinished: {
                        if (String(text || "").indexOf("OK") !== -1) {
                            root.editorOpen = false;
                            if (annSaveProc.alsoPin) {
                                root.pinImage(root.editorPath);
                            } else {
                                root.showToast(root.editorPath, "image", "Annotated & Copied");
                            }
                        } else {
                            Notify.status("Annotation save failed");
                        }
                    }
                }
            }

            FocusScope {
                anchors.fill: parent
                focus: true
                Component.onCompleted: Qt.callLater(() => forceActiveFocus())

                Keys.onPressed: (ev) => {
                    if (edWin.textPromptOpen) return;
                    if (ev.key === Qt.Key_Escape) { root.editorOpen = false; ev.accepted = true; }
                    else if ((ev.modifiers & Qt.ControlModifier) && ev.key === Qt.Key_Z) {
                        if (edWin.ops.length > 0) {
                            const next = edWin.ops.slice(0, edWin.ops.length - 1);
                            edWin.ops = next;
                            edCanvas.requestPaint();
                        }
                        ev.accepted = true;
                    } else if ((ev.modifiers & Qt.ControlModifier) && ev.key === Qt.Key_S) {
                        edWin.saveAndFinish(false);
                        ev.accepted = true;
                    }
                }

                // Top editor toolbar
                Rectangle {
                    id: edToolbar
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.top: parent.top
                    anchors.topMargin: 16
                    width: edBarRow.implicitWidth + 24
                    height: 40
                    radius: Config.cornerRadius
                    color: Theme.alpha(Theme.surface, 0.96)
                    border.width: 1; border.color: Theme.outline_variant
                    z: 20

                    RowLayout {
                        id: edBarRow
                        anchors.centerIn: parent
                        spacing: 6

                        Repeater {
                            model: [
                                { id: "arrow",     glyph: "󰁜", label: "Arrow" },
                                { id: "rect",      glyph: "󰄮", label: "Box" },
                                { id: "pen",       glyph: "󰏫", label: "Pen" },
                                { id: "highlight", glyph: "󰸱", label: "Mark" },
                                { id: "blur",      glyph: "󰂵", label: "Blur" },
                                { id: "text",      glyph: "󰊄", label: "Text" }
                            ]
                            delegate: Rectangle {
                                id: tBtn
                                required property var modelData
                                readonly property bool sel: edWin.activeTool === modelData.id
                                implicitWidth: tRow.implicitWidth + 12
                                height: 26; radius: Config.cornerRadius
                                color: sel ? Theme.primary : (tM.containsMouse ? Theme.surface_variant : "transparent")
                                Row {
                                    id: tRow; anchors.centerIn: parent; spacing: 4
                                    Text { text: tBtn.modelData.glyph; font.family: Theme.fontFamily; font.pixelSize: 11; color: tBtn.sel ? Theme.on_primary : Theme.foreground }
                                    Text { text: tBtn.modelData.label; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: tBtn.sel; color: tBtn.sel ? Theme.on_primary : Theme.foreground }
                                }
                                MouseArea { id: tM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: edWin.activeTool = tBtn.modelData.id }
                            }
                        }

                        Rectangle { width: 1; height: 20; color: Theme.outline_variant }

                        // Color swatches
                        Repeater {
                            model: ["#ef4444", "#f59e0b", "#22c55e", "#3b82f6", "#ffffff", "#111111"]
                            delegate: Rectangle {
                                required property string modelData
                                width: 18; height: 18; radius: Config.cornerRadius
                                color: modelData
                                border.width: edWin.activeColor === modelData ? 2 : 1
                                border.color: edWin.activeColor === modelData ? Theme.primary : Theme.outline
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: edWin.activeColor = modelData }
                            }
                        }

                        Rectangle { width: 1; height: 20; color: Theme.outline_variant }

                        // Undo
                        Rectangle {
                            width: 28; height: 26; radius: Config.cornerRadius
                            color: uM.containsMouse ? Theme.surface_variant : "transparent"
                            Text { anchors.centerIn: parent; text: "󰕌"; font.family: Theme.fontFamily; font.pixelSize: 12; color: edWin.ops.length > 0 ? Theme.foreground : Theme.outline }
                            MouseArea {
                                id: uM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (edWin.ops.length > 0) {
                                        edWin.ops = edWin.ops.slice(0, edWin.ops.length - 1);
                                        edCanvas.requestPaint();
                                    }
                                }
                            }
                        }

                        // Save & Copy
                        Rectangle {
                            implicitWidth: 92; height: 26; radius: Config.cornerRadius
                            color: Theme.primary
                            Text { anchors.centerIn: parent; text: "󰄬 Save & Copy"; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true; color: Theme.on_primary }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: edWin.saveAndFinish(false) }
                        }

                        // Save & Pin
                        Rectangle {
                            implicitWidth: 56; height: 26; radius: Config.cornerRadius
                            color: spM.containsMouse ? Theme.surface_variant : Theme.alpha(Theme.surface_variant, 0.7)
                            border.width: 1; border.color: Theme.outline_variant
                            Text { anchors.centerIn: parent; text: "󰐃 Pin"; font.family: Theme.fontFamily; font.pixelSize: 10; color: Theme.foreground }
                            MouseArea { id: spM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: edWin.saveAndFinish(true) }
                        }

                        // Close
                        Rectangle {
                            width: 26; height: 26; radius: Config.cornerRadius
                            color: xM.containsMouse ? Theme.alpha(Theme.error, 0.22) : "transparent"
                            Text { anchors.centerIn: parent; text: "󰅖"; font.family: Theme.fontFamily; font.pixelSize: 12; color: Theme.on_surface_variant }
                            MouseArea { id: xM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.editorOpen = false }
                        }
                    }
                }

                // Centered Image + Annotation Canvas
                Item {
                    id: stageBox
                    anchors.centerIn: parent
                    anchors.verticalCenterOffset: 18
                    readonly property real maxW: edWin.width - 96
                    readonly property real maxH: edWin.height - 130
                    readonly property real imgScale: (edImg.implicitWidth > 0 && edImg.implicitHeight > 0)
                        ? Math.min(1.0, maxW / edImg.implicitWidth, maxH / edImg.implicitHeight)
                        : 1.0
                    width: Math.max(200, Math.round(edImg.implicitWidth * imgScale))
                    height: Math.max(150, Math.round(edImg.implicitHeight * imgScale))

                    Image {
                        id: edImg
                        anchors.fill: parent
                        source: root.editorPath ? ("file://" + root.editorPath + "?s=" + root.editorSeq) : ""
                        cache: false
                        fillMode: Image.Stretch
                        smooth: true
                    }

                    Canvas {
                        id: edCanvas
                        anchors.fill: parent

                        function drawOp(ctx, op, w, h) {
                            if (!op) return;
                            ctx.save();
                            const sw = op.width || 4;
                            if (op.tool === "blur") {
                                const lx = Math.min(op.x1, op.x2) * w;
                                const ty = Math.min(op.y1, op.y2) * h;
                                const rw = Math.abs(op.x2 - op.x1) * w;
                                const rh = Math.abs(op.y2 - op.y1) * h;
                                ctx.fillStyle = "rgba(18, 18, 22, 0.72)";
                                ctx.fillRect(lx, ty, rw, rh);
                                ctx.strokeStyle = "rgba(255, 255, 255, 0.55)";
                                ctx.lineWidth = 1.5;
                                ctx.strokeRect(lx, ty, rw, rh);
                            } else if (op.tool === "rect") {
                                ctx.strokeStyle = op.color;
                                ctx.lineWidth = sw;
                                ctx.strokeRect(
                                    Math.min(op.x1, op.x2) * w,
                                    Math.min(op.y1, op.y2) * h,
                                    Math.abs(op.x2 - op.x1) * w,
                                    Math.abs(op.y2 - op.y1) * h
                                );
                            } else if (op.tool === "arrow") {
                                const x1 = op.x1 * w, y1 = op.y1 * h, x2 = op.x2 * w, y2 = op.y2 * h;
                                ctx.strokeStyle = op.color;
                                ctx.fillStyle = op.color;
                                ctx.lineWidth = sw;
                                ctx.lineCap = "round";
                                ctx.beginPath();
                                ctx.moveTo(x1, y1);
                                ctx.lineTo(x2, y2);
                                ctx.stroke();
                                const ang = Math.atan2(y2 - y1, x2 - x1);
                                const head = Math.max(12, sw * 3.8);
                                ctx.beginPath();
                                ctx.moveTo(x2, y2);
                                ctx.lineTo(x2 + head * Math.cos(ang + Math.PI * 0.82), y2 + head * Math.sin(ang + Math.PI * 0.82));
                                ctx.lineTo(x2 + head * Math.cos(ang - Math.PI * 0.82), y2 + head * Math.sin(ang - Math.PI * 0.82));
                                ctx.closePath();
                                ctx.fill();
                            } else if (op.tool === "pen" || op.tool === "highlight") {
                                const pts = op.points || [];
                                if (pts.length >= 2) {
                                    ctx.strokeStyle = op.color;
                                    ctx.globalAlpha = op.tool === "highlight" ? 0.38 : 1.0;
                                    ctx.lineWidth = op.tool === "highlight" ? sw * 4 : sw;
                                    ctx.lineCap = "round";
                                    ctx.lineJoin = "round";
                                    ctx.beginPath();
                                    ctx.moveTo(pts[0][0] * w, pts[0][1] * h);
                                    for (let i = 1; i < pts.length; i++) ctx.lineTo(pts[i][0] * w, pts[i][1] * h);
                                    ctx.stroke();
                                }
                            } else if (op.tool === "text") {
                                const fsz = Math.max(14, sw * 4.5);
                                ctx.font = "bold " + fsz + "px \"" + Theme.fontFamily + "\"";
                                ctx.fillStyle = "rgba(0,0,0,0.75)";
                                ctx.fillText(op.text || "", op.x1 * w + 1.5, op.y1 * h + fsz + 1.5);
                                ctx.fillStyle = op.color;
                                ctx.fillText(op.text || "", op.x1 * w, op.y1 * h + fsz);
                            }
                            ctx.restore();
                        }

                        onPaint: {
                            const ctx = getContext("2d");
                            ctx.clearRect(0, 0, width, height);
                            for (let i = 0; i < edWin.ops.length; i++) drawOp(ctx, edWin.ops[i], width, height);
                            if (edWin.draftOp) drawOp(ctx, edWin.draftOp, width, height);
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.CrossCursor
                        onPressed: (m) => {
                            const nx = Math.max(0, Math.min(1, m.x / width));
                            const ny = Math.max(0, Math.min(1, m.y / height));
                            if (edWin.activeTool === "text") {
                                edWin.textNormX = nx;
                                edWin.textNormY = ny;
                                edWin.textPromptOpen = true;
                                textInputBox.text = "";
                                Qt.callLater(() => textInputBox.forceActiveFocus());
                                return;
                            }
                            if (edWin.activeTool === "pen" || edWin.activeTool === "highlight") {
                                edWin.draftOp = {
                                    tool: edWin.activeTool,
                                    color: edWin.activeColor,
                                    width: edWin.strokeWidth,
                                    points: [[nx, ny]]
                                };
                            } else {
                                edWin.draftOp = {
                                    tool: edWin.activeTool,
                                    color: edWin.activeColor,
                                    width: edWin.strokeWidth,
                                    x1: nx, y1: ny, x2: nx, y2: ny
                                };
                            }
                            edCanvas.requestPaint();
                        }
                        onPositionChanged: (m) => {
                            if (!pressed || !edWin.draftOp) return;
                            const nx = Math.max(0, Math.min(1, m.x / width));
                            const ny = Math.max(0, Math.min(1, m.y / height));
                            if (edWin.draftOp.points) {
                                edWin.draftOp.points.push([nx, ny]);
                            } else {
                                edWin.draftOp.x2 = nx;
                                edWin.draftOp.y2 = ny;
                            }
                            edCanvas.requestPaint();
                        }
                        onReleased: {
                            if (!edWin.draftOp) return;
                            const next = edWin.ops.slice();
                            next.push(edWin.draftOp);
                            edWin.ops = next;
                            edWin.draftOp = null;
                            edCanvas.requestPaint();
                        }
                    }

                    // Inline text input popup for Text tool
                    Rectangle {
                        visible: edWin.textPromptOpen
                        x: Math.max(8, Math.min(parent.width - width - 8, edWin.textNormX * parent.width))
                        y: Math.max(8, Math.min(parent.height - height - 8, edWin.textNormY * parent.height))
                        width: 220; height: 32; radius: Config.cornerRadius
                        color: Theme.surface
                        border.width: 1; border.color: Theme.primary
                        z: 30

                        TextInput {
                            id: textInputBox
                            anchors.fill: parent
                            anchors.margins: 6
                            color: Theme.foreground
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            onAccepted: {
                                const t = text.trim();
                                if (t.length > 0) {
                                    const next = edWin.ops.slice();
                                    next.push({
                                        tool: "text",
                                        color: edWin.activeColor,
                                        width: edWin.strokeWidth,
                                        x1: edWin.textNormX,
                                        y1: edWin.textNormY,
                                        text: t
                                    });
                                    edWin.ops = next;
                                    edCanvas.requestPaint();
                                }
                                edWin.textPromptOpen = false;
                            }
                            Keys.onEscapePressed: edWin.textPromptOpen = false
                        }
                    }
                }
            }
        }
    }
}
