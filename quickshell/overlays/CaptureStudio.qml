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
    property int recordFps: 60             // 60 | 30 | 0 (Auto)
    property string recordFormat: "mp4"    // "mp4" | "gif"
    property bool recordCountdownEnabled: true
    property bool countdownActive: false
    property int countdownRemaining: 0
    property string countdownGeometry: ""

    // ---- GIF export state ----
    property bool gifConverting: false

    // ---- Color Picker (Eyedropper) state ----
    property bool colorToastVisible: false
    property bool colorToastHovered: false
    property var pickedColor: ({ hex: "#FFFFFF", rgb: "rgb(255, 255, 255)", oklch: "oklch(100% 0 0)" })
    property var recentColors: []
    property bool _colorsLoaded: false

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

        const normalized = (m === "colorpicker" || m === "eyedropper" || m === "picker") ? "color" : m;
        root.captureMode = (normalized === "smart" || normalized === "region" || normalized === "window" || normalized === "scroll" || normalized === "record" || normalized === "color")
            ? normalized : "smart";
        root.targetScreen = resolveFocusedScreen();
        root.toastVisible = false;
        root.colorToastVisible = false;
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
            const geom = gx + "," + gy + " " + w + "x" + h;
            if (root.recordCountdownEnabled) {
                startRecordCountdown(geom);
            } else {
                startRecording(geom);
            }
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
    // SCREEN COLOR PICKER (EYEDROPPER) + OKLCH CONVERSION
    // =========================================================================
    function restoreRecentColors() {
        if (!RuntimeState.isLoaded || root._colorsLoaded) return;
        const saved = RuntimeState.get("capture_recent_colors", []);
        if (Array.isArray(saved)) root.recentColors = saved.slice(0, 10);
        root._colorsLoaded = true;
    }

    Connections {
        target: RuntimeState
        function onIsLoadedChanged() { if (RuntimeState.isLoaded) root.restoreRecentColors(); }
    }

    function rgbToOklch(r8, g8, b8) {
        function toLin(c) {
            const v = c / 255.0;
            return v <= 0.04045 ? (v / 12.92) : Math.pow((v + 0.055) / 1.055, 2.4);
        }
        const r = toLin(r8), g = toLin(g8), b = toLin(b8);
        const l = Math.cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b);
        const m = Math.cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b);
        const s = Math.cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b);
        const L = 0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s;
        const a = 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s;
        const bk = 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s;
        const C = Math.sqrt(a * a + bk * bk);
        let H = Math.atan2(bk, a) * (180.0 / Math.PI);
        if (H < 0) H += 360.0;
        const lPct = (Math.max(0, Math.min(1, L)) * 100).toFixed(1);
        const cStr = C.toFixed(3);
        const hStr = C < 0.0005 ? "0" : H.toFixed(1);
        return "oklch(" + lPct + "% " + cStr + " " + hStr + ")";
    }

    function pickColorAt(mx, my) {
        root.overlayOpen = false;
        const nx = Math.max(0, Math.min(0.9999, mx / Math.max(1, root.monitorW)));
        const ny = Math.max(0, Math.min(0.9999, my / Math.max(1, root.monitorH)));
        colorSampleProc.command = [
            "python3", "-c",
            "import json, sys\n" +
            "from PIL import Image\n" +
            "img = Image.open(sys.argv[1]).convert('RGB')\n" +
            "w, h = img.size\n" +
            "px = max(0, min(w - 1, int(float(sys.argv[2]) * w)))\n" +
            "py = max(0, min(h - 1, int(float(sys.argv[3]) * h)))\n" +
            "r, g, b = img.getpixel((px, py))\n" +
            "print(json.dumps({'r': r, 'g': g, 'b': b}))\n",
            root.freezePath, String(nx), String(ny)
        ];
        colorSampleProc.running = true;
    }

    function copyColorValue(val, tag) {
        if (!val) return;
        Quickshell.execDetached(["sh", "-c", "printf '%s' \"$1\" | wl-copy", "sh", String(val)]);
        Notify.status("Copied " + (tag || "color") + ": " + val);
    }

    Process {
        id: colorSampleProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const c = JSON.parse(String(text || "{}"));
                    const r = Math.max(0, Math.min(255, Number(c.r) || 0));
                    const g = Math.max(0, Math.min(255, Number(c.g) || 0));
                    const b = Math.max(0, Math.min(255, Number(c.b) || 0));
                    const h2 = n => n.toString(16).padStart(2, "0").toUpperCase();
                    const hex = "#" + h2(r) + h2(g) + h2(b);
                    const rgb = "rgb(" + r + ", " + g + ", " + b + ")";
                    const oklch = root.rgbToOklch(r, g, b);
                    const entry = { hex: hex, rgb: rgb, oklch: oklch };
                    root.pickedColor = entry;
                    const next = [entry].concat(root.recentColors.filter(x => x && x.hex !== hex)).slice(0, 10);
                    root.recentColors = next;
                    RuntimeState.set("capture_recent_colors", next, false);
                    root.copyColorValue(hex, "HEX");
                    root.colorToastVisible = true;
                    colorToastTimer.restart();
                } catch (e) {
                    Notify.status("Color pick failed");
                }
            }
        }
    }

    Timer {
        id: colorToastTimer
        interval: 12000
        repeat: false
        onTriggered: { if (!root.colorToastHovered) root.colorToastVisible = false; }
    }

    // =========================================================================
    // 3-SECOND PRE-RECORD COUNTDOWN & GIF EXPORT
    // =========================================================================
    function startRecordCountdown(geometry) {
        root.countdownGeometry = geometry;
        root.countdownRemaining = 3;
        root.countdownActive = true;
        recordCountdownTimer.restart();
    }

    function cancelRecordCountdown() {
        recordCountdownTimer.stop();
        root.countdownActive = false;
        root.countdownRemaining = 0;
        root.countdownGeometry = "";
    }

    Timer {
        id: recordCountdownTimer
        interval: 1000
        repeat: true
        onTriggered: {
            if (root.countdownRemaining > 1) {
                root.countdownRemaining--;
            } else {
                const geom = root.countdownGeometry;
                root.cancelRecordCountdown();
                if (geom) root.startRecording(geom);
            }
        }
    }

    function convertVideoToGif(mp4Path) {
        if (!mp4Path || root.gifConverting) return;
        const gifPath = String(mp4Path).replace(/\.[^.\/]+$/, "") + ".gif";
        root.gifConverting = true;
        Notify.status("Converting recording to GIF…");
        gifProc.outPath = gifPath;
        gifProc.command = [
            "sh", "-c",
            "ffmpeg -y -i \"$1\" -vf \"fps=15,scale='min(960,iw)':-1:flags=lanczos,split[s0][s1];[s0]palettegen=max_colors=128[p];[s1][p]paletteuse=dither=bayer\" \"$2\" >/dev/null 2>&1 " +
            "&& printf 'file://%s\\n' \"$2\" | wl-copy -t text/uri-list && echo OK || echo FAIL",
            "sh", String(mp4Path), gifPath
        ];
        gifProc.running = true;
    }

    Process {
        id: gifProc
        property string outPath: ""
        stdout: StdioCollector {
            onStreamFinished: {
                root.gifConverting = false;
                if (String(text || "").indexOf("OK") !== -1) {
                    root.showToast(gifProc.outPath, "image", "GIF Exported · Copied");
                } else {
                    Notify.status("GIF conversion failed (ffmpeg error)");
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

        if (root.recordFormat === "gif") {
            root.convertVideoToGif(savedPath);
            return;
        }

        Quickshell.execDetached([
            "sh", "-c",
            "printf 'file://%s\n' \"$1\" | wl-copy -t text/uri-list",
            "sh", savedPath
        ]);
        const fpsTxt = root.recordFps > 0 ? (" · " + root.recordFps + "fps") : "";
        root.showToast(savedPath, "video",
            "MP4" + fpsTxt + " · " + ShellState.formatMMSS(elapsed) + " · Saved");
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
            const fpsFlag = root.recordFps > 0 ? (" -r " + String(root.recordFps)) : "";
            let recCmd = "setsid wf-recorder" + fpsFlag + " -g \"$2\" -f \"$3\" </dev/null >/dev/null 2>&1 &";
            if (root.recordFormat !== "gif" && root.audioMode === "system") {
                recCmd = "MON=$(pactl get-default-sink 2>/dev/null).monitor; setsid wf-recorder" + fpsFlag + " -g \"$2\" --audio=\"$MON\" -f \"$3\" </dev/null >/dev/null 2>&1 &";
            } else if (root.recordFormat !== "gif" && root.audioMode === "mic") {
                recCmd = "setsid wf-recorder" + fpsFlag + " -g \"$2\" --audio -f \"$3\" </dev/null >/dev/null 2>&1 &";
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

    Component.onCompleted: {
        recordRecoverProc.running = true;
        restoreRecentColors();
    }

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
        function color(): void { root.startCapture("color", true); }
        function colorpicker(): void { root.startCapture("color", true); }
        function stop(): void {
            if (root.countdownActive) root.cancelRecordCountdown();
            else if (root.recordActive) root.stopRecording();
            else if (root.scrollActive) root.finishScrollCapture();
            else root.overlayOpen = false;
        }
        function finishScroll(): void { root.finishScrollCapture(); }
        function cancel(): void {
            if (root.countdownActive) root.cancelRecordCountdown();
            if (root.scrollActive) root.cancelScrollCapture();
            else if (root.recordActive) root.stopRecording();
            root.overlayOpen = false;
            root.editorOpen = false;
            root.colorToastVisible = false;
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
                    } else if (ev.key === Qt.Key_4 || ev.key === Qt.Key_C) {
                        root.captureMode = "color";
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

                // 4-rect dim scrim leaving the active selection crystal-clear (un-dimmed in Color Picker mode)
                Item {
                    anchors.fill: parent
                    visible: capWin.hasSelection && root.captureMode !== "color"
                    Rectangle { x: 0; y: 0; width: parent.width; height: Math.max(0, capWin.selY); color: Qt.rgba(0, 0, 0, 0.48) }
                    Rectangle { x: 0; y: capWin.selY + capWin.selH; width: parent.width; height: Math.max(0, parent.height - (capWin.selY + capWin.selH)); color: Qt.rgba(0, 0, 0, 0.48) }
                    Rectangle { x: 0; y: capWin.selY; width: Math.max(0, capWin.selX); height: capWin.selH; color: Qt.rgba(0, 0, 0, 0.48) }
                    Rectangle { x: capWin.selX + capWin.selW; y: capWin.selY; width: Math.max(0, parent.width - (capWin.selX + capWin.selW)); height: capWin.selH; color: Qt.rgba(0, 0, 0, 0.48) }
                }
                Rectangle {
                    anchors.fill: parent
                    visible: !capWin.hasSelection && root.captureMode !== "color"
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
                    visible: capWin.hasSelection && root.captureMode !== "color"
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
                        if (root.captureMode === "color") {
                            root.pickColorAt(m.x, m.y);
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

                        // 5. Color Picker (Eyedropper)
                        Rectangle {
                            readonly property bool sel: root.captureMode === "color"
                            implicitWidth: clrRow.implicitWidth + 14
                            height: 26
                            radius: Config.cornerRadius
                            color: sel ? Theme.secondary : (clrM.containsMouse ? Theme.surface_variant : "transparent")
                            Row {
                                id: clrRow
                                anchors.centerIn: parent
                                spacing: 5
                                Text { text: "󰈊"; font.family: Theme.fontFamily; font.pixelSize: 12; color: parent.parent.sel ? Theme.on_primary : Theme.foreground }
                                Text { text: "Color"; font.family: Theme.fontFamily; font.pixelSize: 11; font.bold: parent.parent.sel; color: parent.parent.sel ? Theme.on_primary : Theme.foreground }
                            }
                            MouseArea {
                                id: clrM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: root.captureMode = "color"
                            }
                        }

                        // Audio mode toggle (shown in Record mode when MP4 is selected)
                        Rectangle {
                            visible: root.captureMode === "record"
                            opacity: root.recordFormat === "gif" ? 0.45 : 1.0
                            implicitWidth: audRow.implicitWidth + 12
                            height: 26
                            radius: Config.cornerRadius
                            color: (root.recordFormat !== "gif" && root.audioMode !== "none") ? Theme.alpha(Theme.primary, 0.22) : Theme.surface_variant
                            border.width: 1
                            border.color: (root.recordFormat !== "gif" && root.audioMode !== "none") ? Theme.primary : Theme.outline_variant
                            Row {
                                id: audRow; anchors.centerIn: parent; spacing: 4
                                Text {
                                    text: root.recordFormat === "gif" || root.audioMode === "none" ? "󰖁" : (root.audioMode === "system" ? "󰕾" : "󰍬")
                                    font.family: Theme.fontFamily; font.pixelSize: 11; color: Theme.foreground
                                }
                                Text {
                                    text: root.recordFormat === "gif" ? "No Audio" : (root.audioMode === "none" ? "Muted" : (root.audioMode === "system" ? "System" : "Mic"))
                                    font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: root.recordFormat !== "gif" && root.audioMode !== "none"; color: Theme.foreground
                                }
                            }
                            MouseArea {
                                anchors.fill: parent; enabled: root.recordFormat !== "gif"; cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (root.audioMode === "none") root.audioMode = "system";
                                    else if (root.audioMode === "system") root.audioMode = "mic";
                                    else root.audioMode = "none";
                                }
                            }
                        }

                        // Framerate toggle (60fps -> 30fps -> Auto)
                        Rectangle {
                            visible: root.captureMode === "record"
                            implicitWidth: fpsRow.implicitWidth + 12
                            height: 26
                            radius: Config.cornerRadius
                            color: root.recordFps === 60 ? Theme.alpha(Theme.primary, 0.22) : Theme.surface_variant
                            border.width: 1
                            border.color: root.recordFps === 60 ? Theme.primary : Theme.outline_variant
                            Row {
                                id: fpsRow; anchors.centerIn: parent; spacing: 4
                                Text { text: "󰓅"; font.family: Theme.fontFamily; font.pixelSize: 11; color: Theme.foreground }
                                Text {
                                    text: root.recordFps > 0 ? (root.recordFps + "fps") : "Auto"
                                    font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: root.recordFps === 60; color: Theme.foreground
                                }
                            }
                            MouseArea {
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (root.recordFps === 60) root.recordFps = 30;
                                    else if (root.recordFps === 30) root.recordFps = 0;
                                    else root.recordFps = 60;
                                }
                            }
                        }

                        // Format toggle (MP4 vs auto-exported GIF)
                        Rectangle {
                            visible: root.captureMode === "record"
                            implicitWidth: fmtRow.implicitWidth + 12
                            height: 26
                            radius: Config.cornerRadius
                            color: root.recordFormat === "gif" ? Theme.alpha(Theme.primary, 0.22) : Theme.surface_variant
                            border.width: 1
                            border.color: root.recordFormat === "gif" ? Theme.primary : Theme.outline_variant
                            Row {
                                id: fmtRow; anchors.centerIn: parent; spacing: 4
                                Text { text: root.recordFormat === "gif" ? "󰵸" : "󰕧"; font.family: Theme.fontFamily; font.pixelSize: 11; color: Theme.foreground }
                                Text {
                                    text: root.recordFormat.toUpperCase()
                                    font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: root.recordFormat === "gif"; color: Theme.foreground
                                }
                            }
                            MouseArea {
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: root.recordFormat = (root.recordFormat === "mp4" ? "gif" : "mp4")
                            }
                        }

                        // 3-second pre-record countdown toggle (shown in Record mode)
                        Rectangle {
                            visible: root.captureMode === "record"
                            implicitWidth: cdRow.implicitWidth + 12
                            height: 26
                            radius: Config.cornerRadius
                            color: root.recordCountdownEnabled ? Theme.alpha(Theme.primary, 0.22) : Theme.surface_variant
                            border.width: 1; border.color: root.recordCountdownEnabled ? Theme.primary : Theme.outline_variant
                            Row {
                                id: cdRow; anchors.centerIn: parent; spacing: 4
                                Text { text: "󰔟"; font.family: Theme.fontFamily; font.pixelSize: 11; color: Theme.foreground }
                                Text { text: root.recordCountdownEnabled ? "3s" : "0s"; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: root.recordCountdownEnabled; color: Theme.foreground }
                            }
                            MouseArea {
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: root.recordCountdownEnabled = !root.recordCountdownEnabled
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
                        text: root.captureMode === "color"
                            ? "Color Picker · Click any pixel to sample #HEX / rgb() / oklch() · Esc cancel"
                            : (root.captureMode === "scroll"
                                ? "Scroll mode · Drag or click a scrollable area, scroll slowly downwards, then click Finish"
                                : (root.captureMode === "record"
                                    ? "Drag region or click window to start recording" + (root.recordCountdownEnabled ? " (3s countdown)" : "") + " · Ctrl+A Fullscreen · Esc cancel"
                                    : "Drag for region · Click window · Ctrl+A Fullscreen · S Scroll · R Record · C Color · Esc cancel"))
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
                                    { id: "gif",    glyph: "󰵸", label: root.gifConverting ? "GIF…" : "GIF" },
                                    { id: "folder", glyph: "󰉋", label: "Folder" },
                                    { id: "delete", glyph: "󰆴", label: "" }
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
                                        else if (a === "gif") { root.convertVideoToGif(root.toastPath); }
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
    // UI 3B: PRE-RECORD 3-2-1 COUNTDOWN OVERLAY
    // =========================================================================
    LazyLoader {
        id: countdownLoader
        active: root.countdownActive

        PanelWindow {
            screen: root.targetScreen || (Quickshell.screens.length > 0 ? Quickshell.screens[0] : null)
            anchors { top: true; bottom: true; left: true; right: true }
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-capture-countdown"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            mask: Region { item: cdPill }

            Rectangle {
                id: cdPill
                anchors.centerIn: parent
                width: 156
                height: 156
                radius: Config.cornerRadius > 0 ? Config.cornerRadius : 78
                color: Theme.alpha(Theme.surface, 0.92)
                border.width: 2
                border.color: Theme.error

                Column {
                    anchors.centerIn: parent
                    spacing: 4
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: String(root.countdownRemaining)
                        color: Theme.error
                        font.family: Theme.fontFamily
                        font.pixelSize: 64
                        font.bold: true
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "Recording… (click to cancel)"
                        color: Theme.on_surface_variant
                        font.family: Theme.fontFamily
                        font.pixelSize: 9
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.cancelRecordCountdown();
                        Notify.status("Recording cancelled");
                    }
                }
            }
        }
    }

    // =========================================================================
    // UI 3C: COLOR PICKER RESULT TOAST (extracted to CaptureColorToast.qml)
    // =========================================================================
    LazyLoader {
        id: colorToastLoader
        active: root.colorToastVisible

        CaptureColorToast {
            targetScreen: root.targetScreen
            pickedColor: root.pickedColor
            recentColors: root.recentColors
            onCopyRequested: (val, tag) => root.copyColorValue(val, tag)
            onSelectSwatch: (entry) => { root.pickedColor = entry; }
            onPickAgainRequested: {
                root.colorToastVisible = false;
                root.startCapture("color", false);
            }
            onDismissed: root.colorToastVisible = false
            onHoverChanged: (hov) => {
                root.colorToastHovered = hov;
                if (!hov && root.colorToastVisible) colorToastTimer.restart();
            }
        }
    }

    // =========================================================================
    // UI 4: FLOATING PINNED IMAGES (extracted to CapturePinWindow.qml)
    // =========================================================================
    Variants {
        model: root.pinnedImages
        CapturePinWindow {
            targetScreen: root.targetScreen
            onCopyRequested: (p) => root.copyImageToClipboard(p)
            onEditRequested: (p) => root.openEditor(p)
            onCloseRequested: (id) => root.removePin(id)
        }
    }

    // =========================================================================
    // UI 5: BUILT-IN ANNOTATION EDITOR (extracted to CaptureAnnotatorWindow.qml)
    // =========================================================================
    LazyLoader {
        id: editorLoader
        active: root.editorOpen

        CaptureAnnotatorWindow {
            targetScreen: root.targetScreen
            editorPath: root.editorPath
            editorSeq: root.editorSeq
            annotateScript: root.annotateScript
            onDismissed: root.editorOpen = false
            onCopyRequested: (p) => root.copyImageToClipboard(p)
            onSaved: (p, alsoPin) => {
                root.editorOpen = false;
                if (alsoPin) root.pinImage(p);
                else root.showToast(p, "image", "Annotated & Copied");
            }
        }
    }
}
