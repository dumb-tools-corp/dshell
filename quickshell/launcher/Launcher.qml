import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import Quickshell.Hyprland
import "LauncherHelpers.js" as Helpers
import ".."

// Launcher: apps, dsearch HTTP/SSE lexical/OCR/web/calendar/RAG search, modular preview pane, clipboard, emoji, calculator, unit conversion, configurable !bangs, and dmenu IPC.
//
//   quickshell ipc call launcher toggle <all|files|clipboard|emoji|hidden>
//   quickshell ipc call launcher dmenu "" "" ""
//
// Sigils in All mode:
//   "/" files   ";" clipboard   "'" emoji   ">" shell   "=" calc   "!" bangs (!ask, !ocr, !web, !cal, !sh, !sl, !yt...)
PanelWindow {
    id: root

    // ------------------------------------------------------------------ config
    property string searchUrl: "https://duckduckgo.com/?q="
    property string terminal: Config.terminalCmd || "ghostty"

    readonly property string homeDir: Quickshell.env("HOME")
    readonly property string runtimeDir: Quickshell.env("XDG_RUNTIME_DIR") || "/tmp"
    readonly property string stateDir: homeDir + "/.local/state/quickshell-launcher"
    readonly property string dsearchStateDir: homeDir + "/.local/state/dsearch"
    readonly property string fileCachePath: dsearchStateDir + "/file-index.txt"
    readonly property string bangConfigPath: homeDir + "/.config/quickshell/data/bangs.json"
    readonly property string dsearchBin: "dsearch"
    // Open-at-match commands. Placeholders: {file} {page} {line} {find}. Empty pdfViewerCmd = auto-detect
    // (zathura, okular, evince, mupdf, then xdg-open).
    property var pdfViewerCmd: []
    property var editorCmd: ["nvim", "+{line}", "{file}"]
    property bool editorInTerminal: true

    readonly property var searchDirs: [
        homeDir + "/Documents",
        homeDir + "/Downloads",
        homeDir + "/Pictures",
        homeDir + "/Videos",
        homeDir + "/Projects"
    ]

    readonly property var modeOrder: ["all", "files", "clipboard", "emoji", "wallpapers", "widgets"]
    readonly property var modeMeta: ({
        all:        { label: "All",        glyph: "󰍉", hint: "Search apps, files, or !ask / !ocr / !web / !cal / !sh…" },
        files:      { label: "Files",      glyph: "󰈔", hint: "Search filenames & indexed contents (type: source: after:)…" },
        clipboard:  { label: "Clipboard",  glyph: "󰅌", hint: "Search clipboard history (Del delete, Ctrl+D clear)…" },
        emoji:      { label: "Emoji",      glyph: "󰞅", hint: "Search emoji…" },
        wallpapers: { label: "Wallpapers", glyph: "󰸉", hint: "hjkl/arrows navigate · / search · R random · ^T theme" },
        widgets:    { label: "Widgets",    glyph: "󰕮", hint: "Search widgets…" },
        widgetdata: { label: "Widget Data", glyph: "󰆼", hint: "Filter widget data by widget name, key, or content…" },
        settings:   { label: "Settings",   glyph: "󰒓", hint: "Filter launcher, search engine, bar & theme settings…" },
        hidden:     { label: "Hidden",     glyph: "󰈉", hint: "Hidden applications (Ctrl+B to unhide)…" },
        dmenu:      { label: "Select",     glyph: "󰘳", hint: "Filter options…" }
    })
    // typed as the very first character in "All" mode to jump to a mode
    readonly property var sigils: ({ "/": "files", ";": "clipboard", "'": "emoji" })
    property var bangConfig: []

    readonly property var sysCommands: [
        { id: "powermenu", title: "Power / Session Menu",              kw: "power session menu shutdown reboot sleep lock logout", glyph: "󰐥", cmd: ["quickshell", "ipc", "call", "powermenu", "toggle"] },
        { id: "lock",      title: "Lock Screen",                       kw: "lock hyprlock screen",                        glyph: "󰌾", cmd: ["quickshell", "ipc", "call", "lockscreen", "lock"] },
        { id: "sleep",     title: "Sleep",                             kw: "suspend sleep",                               glyph: "󰒲", cmd: ["systemctl", "suspend"] },
        { id: "logout",    title: "Log Out",                           kw: "logout sign out exit",                        glyph: "󰍃", confirm: true, cmd: ["sh", "-c", "if [ -n \"$XDG_SESSION_ID\" ]; then loginctl terminate-session \"$XDG_SESSION_ID\"; else hyprctl dispatch exit; fi"] },
        { id: "reboot",    title: "Restart",                           kw: "reboot restart",                              glyph: "󰜉", confirm: true, cmd: ["systemctl", "reboot"] },
        { id: "poweroff",  title: "Shut Down",                         kw: "poweroff shutdown power off",                 glyph: "󰐥", confirm: true, cmd: ["systemctl", "poweroff"] },
        { id: "theme",     title: "Toggle Theme",                      kw: "theme dark light mode",                       glyph: "󰏘", fn: () => Theme.toggleMode() },
        { id: "wall",      title: "Choose Wallpaper",                  kw: "wallpaper background picker",                 glyph: "󰸉", mode: "wallpapers" },
        { id: "widgets",   title: "Desktop Widgets",                   kw: "widgets desktop customize settings",          glyph: "󰕮", mode: "widgets" },
        { id: "wdata",     title: "Widget Data",                       kw: "widget data inspector json notes todos habits", glyph: "󰆼", mode: "widgetdata" },
        { id: "caf",       title: "Toggle Caffeine",                   kw: "caffeine awake idle inhibit",                 glyph: "󰅶", fn: () => Caffeine.toggle() },
        { id: "shot",      title: "Capture Screenshot (Region / Window)", kw: "screenshot snip capture region window",    glyph: "󰄀", cmd: ["quickshell", "ipc", "call", "capture", "toggle", "smart"] },
        { id: "fullshot",  title: "Capture Fullscreen (Ctrl+A)",          kw: "fullscreen screenshot capture monitor all", glyph: "󰍹", cmd: ["quickshell", "ipc", "call", "capture", "fullscreen"] },
        { id: "scroll",    title: "Capture Scrolling Screenshot",         kw: "scroll screenshot long page stitch capture", glyph: "󰹑", cmd: ["quickshell", "ipc", "call", "capture", "scroll"] },
        { id: "record",    title: "Record Screen (MP4)",                  kw: "record video screen mp4 wf-recorder",      glyph: "󰑋", cmd: ["quickshell", "ipc", "call", "capture", "record"] },
        { id: "color",     title: "Screen Color Picker (Eyedropper)",     kw: "color picker eyedropper hex rgb oklch swatch", glyph: "󰈊", cmd: ["quickshell", "ipc", "call", "capture", "colorpicker"] },
        { id: "mode-foc",  title: "Toggle Focus Mode",                    kw: "focus mode dnd pomodoro work",             glyph: "󰔟", cmd: ["quickshell", "ipc", "call", "mode", "toggle", "focus"] },
        { id: "mode-pre",  title: "Toggle Presentation Mode",             kw: "presentation screen share dnd caffeine",   glyph: "󰐨", cmd: ["quickshell", "ipc", "call", "mode", "toggle", "presentation"] },
        { id: "mode-ngt",  title: "Toggle Night Mode",                    kw: "night mode dark warm light dnd",           glyph: "󰖔", cmd: ["quickshell", "ipc", "call", "mode", "toggle", "night"] },
        { id: "sys-settings", title: "General & System Settings",          kw: "settings system general hyprland gaps blur input appearance bar omasettings preferences directories", glyph: "󰒓", cmd: ["quickshell", "ipc", "call", "settings", "openSection", "overview"] },
        { id: "search-cfg", title: "Launcher & Search Settings",           kw: "dsearch settings filetypes extensions exclude filter bar theme", glyph: "󰒓", cmd: ["quickshell", "ipc", "call", "settings", "openSection", "launcher"] },
        { id: "wifi",      title: "Wi-Fi Panel",                          kw: "wifi wi-fi network internet",              glyph: "󰖩", cmd: ["quickshell", "ipc", "call", "popup", "toggle", "wifi"] },
        { id: "bluetooth", title: "Bluetooth Panel",                      kw: "bluetooth devices pair",                   glyph: "󰂯", cmd: ["quickshell", "ipc", "call", "popup", "toggle", "bluetooth"] },
        { id: "reidx",     title: "Refresh File & Vector Index",       kw: "reindex refresh files vector fts5 cache",       glyph: "󰑓", keepOpen: true, fn: () => root.rebuildFileCache(true) },
        { id: "reidx-img", title: "Index Images (Rust OCR + Vision)", kw: "reindex images ocr vision captions photos", glyph: "󰋩", keepOpen: true, fn: () => root.rebuildImageIndex() },
        { id: "semantic", title: "Build Semantic & Visual Index", kw: "semantic vector embeddings minilm clip visual search", glyph: "󰍉", keepOpen: true, fn: () => root.buildSemanticIndex() },
        { id: "semantic-off", title: "Disable Semantic & Visual Search", kw: "disable semantic vector embeddings visual search", glyph: "󰍉", keepOpen: true, fn: () => root.disableSemanticSearch() },
        { id: "m-hidden",  title: "Show Hidden Apps",                  kw: "hidden unhide apps invisible",                glyph: "󰈉", mode: "hidden" },
        { id: "m-files",   title: "Search Files",                      kw: "files find search vector content",            glyph: "󰈔", mode: "files" },
        { id: "m-clip",    title: "Clipboard History",                 kw: "clipboard history paste copy",             glyph: "󰅌", mode: "clipboard" },
        { id: "m-emoji",   title: "Emoji Picker",                      kw: "emoji emoticon smiley",                       glyph: "󰞅", mode: "emoji" }
    ]

    // ------------------------------------------------------------------ state
    property bool open: false
    property string mode: "all"
    property string query: ""
    property int selected: 0
    property string previousWindowAddress: ""
    property string pendingPasteText: ""
    property int presentGeneration: 0
    property bool actionsOpen: false
    property string lastNonSettingsMode: "all"
    property string lastNonWidgetDataMode: "all"
    property bool widgetDataCtxOpen: false
    property string widgetDataCtxTitle: ""
    property var widgetDataCtxActions: []
    property int filterRev: 0
    property int actionIndex: 0
    property string confirmKey: ""
    property int gridCols: 12
    property int wallGridCols: 3
    property var wallpaperData: []
    property string activeWallpaperPath: ""
    property string wallpaperTargetMonitor: ""
    property bool wallpaperLoading: false
    property bool wallpaperSearchActive: false

    property var targetScreen: Quickshell.screens.length > 0 ? Quickshell.screens[0] : null
    property var store: ({ apps: ({}), emoji: [], hidden: [], pinned: [] })
    property var emojiData: []
    property var clipLines: []

    // Cached file index + dsearch HTTP/SSE provider state
    property var cachedFiles: []
    property double fileCacheTime: 0
    property bool fileIndexing: false
    property bool imageIndexing: false
    property bool semanticSearchEnabled: dsearch.semanticSearchEnabled
    property string answerModel: dsearch.answerModel
    property bool semanticSetupRunning: false
    readonly property bool busy: fileIndexing || imageIndexing || semanticSetupRunning || wallpaperLoading
    property int providerRevision: 0

    DsearchProvider {
        id: dsearch
        onSearchUpdated: root.providerRevision++
        onRagUpdated: {
            root.providerRevision++;
            if (root.isRagBangActive()) {
                root.previewData = ({
                    kind: "rag",
                    key: "rag:" + dsearch.ragQuery,
                    status: dsearch.ragStatus,
                    answer: dsearch.ragAnswer,
                    sources: dsearch.ragSources,
                    error: dsearch.ragError
                });
            }
        }
    }

    // Universal dmenu state
    property var dmenuLines: []
    property string dmenuPrompt: "Select…"
    property string dmenuOutPath: ""

    property var previewData: ({ kind: "none", key: "" })
    property int previewSeq: 0
    property string observedIndexRevision: ""
    property bool indexRevisionCheckRunning: false

    screen: targetScreen
    visible: (open || card.opacity > 0.01) && !ShellState.nativePickerActive
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    anchors { top: true; bottom: true; left: true; right: true }

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-launcher"
    WlrLayershell.keyboardFocus: (open && !ShellState.nativePickerActive) ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    // ------------------------------------------------------------------ process helper
    Component {
        id: capComp
        Process {
            id: cap
            property var cb: null
            stdout: StdioCollector {
                onStreamFinished: {
                    if (cap.cb) cap.cb(text);
                    cap.destroy(500);
                }
            }
            stderr: StdioCollector {
                onStreamFinished: {
                    if (text && text.trim().length > 0) {
                        console.warn("launcher process stderr:", text.trim());
                    }
                }
            }
            onExited: cap.destroy(3000)
        }
    }

    function runCapture(cmd, cb) {
        return capComp.createObject(root, { command: cmd, cb: cb, running: true });
    }

    function sh(script, args) {
        Quickshell.execDetached(["sh", "-c", script, "_"].concat(args || []));
    }

    function terminalBaseName() {
        const raw = String(root.terminal || "ghostty").trim();
        const slash = raw.lastIndexOf("/");
        return (slash >= 0 ? raw.slice(slash + 1) : raw).toLowerCase();
    }

    function terminalExecArgs(argv) {
        const t = String(root.terminal || "ghostty").trim() || "ghostty";
        const base = terminalBaseName();
        if (base === "wezterm") return [t, "start", "--"].concat(argv);
        if (base === "kitty") return [t, "--"].concat(argv);
        return [t, "-e"].concat(argv);
    }

    function terminalDirArgs(dirPath) {
        const t = String(root.terminal || "ghostty").trim() || "ghostty";
        const base = terminalBaseName();
        const d = String(dirPath || root.homeDir);
        if (base === "ghostty") return [t, "--working-directory=" + d];
        if (base === "kitty") return [t, "--directory", d];
        if (base === "foot" || base === "alacritty") return [t, "--working-directory", d];
        if (base === "wezterm") return [t, "start", "--cwd", d];
        return ["sh", "-c", "cd \"$1\" && exec \"$2\"", "_", d, t];
    }

    // ------------------------------------------------------------------ persistence & file cache
    property bool _storeSavePending: false

    Process {
        id: storeSaveProc
        command: [
            "python3", "-c",
            "import os, tempfile\n" +
            "d = os.environ['QS_STORE_DIR']\n" +
            "os.makedirs(d, exist_ok=True)\n" +
            "fd, tmp = tempfile.mkstemp(prefix='.state.', suffix='.tmp', dir=d)\n" +
            "try:\n" +
            "    with os.fdopen(fd, 'w', encoding='utf-8') as f:\n" +
            "        f.write(os.environ['QS_STORE_JSON'])\n" +
            "    os.replace(tmp, os.path.join(d, 'state.json'))\n" +
            "except Exception:\n" +
            "    try:\n" +
            "        os.unlink(tmp)\n" +
            "    except OSError:\n" +
            "        pass\n" +
            "    raise\n"
        ]
        onExited: {
            if (root._storeSavePending) {
                root._storeSavePending = false;
                root.saveStore();
            }
        }
    }

    function loadStore() {
        runCapture(["cat", stateDir + "/state.json"], function (t) {
            try {
                const s = JSON.parse(t);
                root.store = {
                    apps: s.apps || ({}),
                    emoji: s.emoji || [],
                    hidden: Array.isArray(s.hidden) ? s.hidden : [],
                    pinned: Array.isArray(s.pinned) ? s.pinned : []
                };
            } catch (e) { /* first run */ }
            root.loadDsearchConfig();
        });
    }

    // dsearch owns indexing and model preferences. Loaded via HTTP (/api/settings).
    function loadDsearchConfig() {
        dsearch.loadConfig();
    }

    function saveStore() {
        if (storeSaveProc.running) {
            root._storeSavePending = true;
            return;
        }
        storeSaveProc.environment = ({
            QS_STORE_DIR: stateDir,
            QS_STORE_JSON: JSON.stringify({
                apps: store.apps,
                emoji: store.emoji,
                hidden: store.hidden,
                pinned: store.pinned || []
            })
        });
        storeSaveProc.running = true;
    }

    function bumpApp(id) {
        const apps = Object.assign({}, store.apps);
        const r = apps[id] || { n: 0, t: 0 };
        apps[id] = { n: r.n + 1, t: Date.now() };
        store = { apps: apps, emoji: store.emoji, hidden: store.hidden, pinned: store.pinned || [] };
        saveStore();
    }

    function bumpEmoji(g) {
        const list = [g].concat(store.emoji.filter(x => x !== g)).slice(0, 32);
        store = { apps: store.apps, emoji: list, hidden: store.hidden, pinned: store.pinned || [] };
        saveStore();
    }

    function isAppHidden(id) {
        return store.hidden.indexOf(id) >= 0;
    }

    function setAppHidden(id, hide) {
        let list = store.hidden.filter(x => x !== id);
        if (hide) list.push(id);
        store = { apps: store.apps, emoji: store.emoji, hidden: list, pinned: store.pinned || [] };
        saveStore();
    }

    function isPinned(key) {
        const list = store.pinned || [];
        return list.indexOf(String(key || "")) >= 0;
    }

    function togglePinned(key) {
        const k = String(key || "");
        if (!k) return;
        const cur = Array.isArray(store.pinned) ? store.pinned : [];
        const exists = cur.indexOf(k) >= 0;
        const next = exists ? cur.filter(x => x !== k) : cur.concat([k]);
        store = { apps: store.apps, emoji: store.emoji, hidden: store.hidden, pinned: next };
        saveStore();
        Notify.status(exists ? "Unpinned from Launcher" : "Pinned to Launcher top");
    }

    function copyDesktopPath(id) {
        const file = id.endsWith(".desktop") ? id : (id + ".desktop");
        const script =
            "for d in \"$HOME/.local/share/applications\" " +
            "\"$HOME/.local/share/flatpak/exports/share/applications\" " +
            "\"/var/lib/flatpak/exports/share/applications\" " +
            "\"/usr/local/share/applications\" " +
            "\"/usr/share/applications\"; do " +
            "  if [ -f \"$d/$1\" ]; then printf '%s' \"$d/$1\" | wl-copy; exit 0; fi; " +
            "done; " +
            "found=$(find /usr/share/applications \"$HOME/.local/share/applications\" -name \"$1\" 2>/dev/null | head -n1); " +
            "[ -n \"$found\" ] && printf '%s' \"$found\" | wl-copy || printf '%s' \"$1\" | wl-copy";
        sh(script, [file]);
    }

    // dsearch updates index.rev after every successful sync. Keep the local filename
    // cache coherent with the daemon (zero subprocesses via FileView).
    FileView {
        id: indexRevFile
        path: root.dsearchStateDir + "/index.rev"
        watchChanges: root.open && (root.mode === "files" || root.mode === "all")
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            const rev = String(text() || "").trim();
            if (!rev || rev === root.observedIndexRevision) return;
            root.observedIndexRevision = rev;
            fileCacheView.reload();
        }
    }

    FileView {
        id: fileCacheView
        path: root.fileCachePath
        printErrors: false
        onLoaded: {
            root.cachedFiles = String(text() || "").split("\n").filter(l => l.length > 0 && l.charAt(l.length - 1) !== "/");
            root.fileCacheTime = Date.now();
            if ((root.mode === "files" || root.mode === "all") && root.query.trim().length >= 2) {
                root.dispatchDsearchForQuery(root.query);
            }
        }
    }

    function ensureFileCache() {
        const now = Date.now();
        if (fileCacheTime > 0 && (now - fileCacheTime) < 600000) return;
        fileCacheView.reload();
    }

    function clearFileCache() {
        cachedFiles = [];
        fileCacheTime = 0;
        dsearch.clearSearch();
    }

    function rebuildFileCache(force) {
        if (fileIndexing) return;
        const now = Date.now();
        if (!force && cachedFiles.length > 0 && (now - fileCacheTime) < 600000) return;

        fileIndexing = true;
        runCapture([dsearchBin, "index", "sync"], function (syncOut) {
            try {
                const info = JSON.parse(syncOut);
                if (info && info.image_worker_started) root.imageIndexing = true;
            } catch (e) {}
            root.fileIndexing = false;
            fileCacheView.reload();
        });
    }

    function rebuildImageIndex() {
        if (imageIndexing) return;
        imageIndexing = true;
        runCapture([dsearchBin, "index", "sync-images"], function (_out) {
            root.imageIndexing = false;
            if ((root.mode === "files" || root.mode === "all") && root.query.trim().length >= 2) {
                root.dispatchDsearchForQuery(root.query);
            }
        });
    }

    function buildSemanticIndex() {
        if (semanticSetupRunning) return;
        semanticSetupRunning = true;
        fileIndexing = true;
        const script = "\"$1\" config set indexing.embeddings_enabled true && \"$1\" index sync && \"$1\" index embed";
        runCapture(["sh", "-c", script, "_", dsearchBin], function (raw) {
            root.semanticSetupRunning = false;
            root.fileIndexing = false;
            dsearch.loadConfig();
            fileCacheView.reload();
        });
    }

    function disableSemanticSearch() {
        runCapture([dsearchBin, "config", "set", "indexing.embeddings_enabled", "false"], function (_raw) {
            dsearch.loadConfig();
            if (root.query.trim().length >= 2) root.dispatchDsearchForQuery(root.query);
        });
    }

    function requestImageSearch(imagePath) {
        if (!semanticSearchEnabled || !imagePath) return;
        runCapture([dsearchBin, "query", "--image", String(imagePath)], function (raw) {
            try {
                const parsed = JSON.parse(raw);
                dsearch.results = Array.isArray(parsed)
                    ? parsed.map(h => ({ title: h.name, path: h.path, kind: h.source || "image", snippet: h.snippet || "", score: h.score || 0 }))
                    : [];
                dsearch.activeQuery = root.query.trim();
                dsearch.activeFilter = "";
                root.providerRevision++;
            } catch (e) {
                console.warn("launcher: visual search returned invalid JSON:", e);
            }
        });
    }

    function parseDsearchBang(rawQuery) {
        const trimmed = String(rawQuery || "").trim();
        const match = /^!([a-z0-9_-]+)(?:\s+(.*))?$/i.exec(trimmed);
        if (!match) return null;
        const bang = findBang(match[1]);
        if (!bang) return null;
        if (bang.type !== "dsearch-rag" && bang.type !== "dsearch-filter") return null;
        return { bang: bang, body: String(match[2] || "").trim() };
    }

    function isRagBangActive() {
        const b = parseDsearchBang(query);
        return !!b && b.bang.type === "dsearch-rag";
    }

    function dispatchDsearchForQuery(rawQuery) {
        const q = String(rawQuery || "").trim();
        const bangInfo = parseDsearchBang(q);
        if (bangInfo) {
            if (bangInfo.bang.type === "dsearch-filter") {
                dsearch.abortRag();
                dsearch.scheduleSearch(bangInfo.body, String(bangInfo.bang.filter || ""), 20);
            } else if (bangInfo.bang.type === "dsearch-rag") {
                dsearch.clearSearch();
                // Show RAG preview pane immediately; Enter triggers streaming (or streams if already started for this query).
                root.previewData = ({
                    kind: "rag",
                    key: "rag:" + bangInfo.body,
                    status: dsearch.ragQuery === bangInfo.body ? dsearch.ragStatus : "idle",
                    answer: dsearch.ragQuery === bangInfo.body ? dsearch.ragAnswer : "",
                    sources: dsearch.ragQuery === bangInfo.body ? dsearch.ragSources : [],
                    error: dsearch.ragQuery === bangInfo.body ? dsearch.ragError : ""
                });
            }
            return;
        }

        if ((mode !== "files" && mode !== "all") || q.length < 2 || q.charAt(0) === "!" || q.charAt(0) === ">" || q.charAt(0) === "=") {
            dsearch.clearSearch();
            return;
        }
        dsearch.scheduleSearch(q, "", mode === "files" ? 24 : 12);
    }

    function requestAiAnswer(question) {
        const q = String(question || root.query || "").trim();
        if (q.length < 3) return;
        dsearch.startRagStream(q);
        root.previewData = ({
            kind: "rag",
            key: "rag:" + q,
            status: dsearch.ragStatus,
            answer: dsearch.ragAnswer,
            sources: dsearch.ragSources,
            error: dsearch.ragError
        });
    }

    function installDefaultBangs() {
        runCapture(["cat", Quickshell.shellPath("data/bangs.json")], function (raw) {
            try {
                const parsed = JSON.parse(raw);
                root.bangConfig = Array.isArray(parsed) ? parsed : [];
                root.sh('mkdir -p "$HOME/.config/quickshell"; [ -e "$1" ] || cp "$2" "$1"', [root.bangConfigPath, Quickshell.shellPath("data/bangs.json")]);
            } catch (e) {
                console.warn("launcher: bundled bangs.json could not be loaded:", e);
                root.bangConfig = [];
            }
        });
    }

    function loadBangConfig() {
        runCapture(["cat", bangConfigPath], function (raw) {
            if (raw && raw.trim().length > 0) {
                try {
                    const parsed = JSON.parse(raw);
                    root.bangConfig = Array.isArray(parsed) ? parsed.filter(b => b && /^[a-z0-9_-]+$/i.test(String(b.bang || "")) && ["cmd", "command", "sh", "shell", "url", "dsearch-rag", "dsearch-filter"].indexOf(b.type) >= 0) : [];
                    if (root.bangConfig.length === 0) root.installDefaultBangs();
                } catch (e) {
                    console.warn("launcher: invalid bangs.json; using bundled defaults:", e);
                    root.installDefaultBangs();
                }
            } else root.installDefaultBangs();
        });
    }

    function findBang(name) {
        const key = String(name || "").toLowerCase();
        for (let i = 0; i < bangConfig.length; i++) {
            const b = bangConfig[i];
            if (String(b.bang || "").toLowerCase() === key) return b;
            const aliases = Array.isArray(b.aliases) ? b.aliases : [];
            if (aliases.some(alias => String(alias).toLowerCase() === key)) return b;
        }
        return null;
    }

    function currentBangType() {
        const match = /^!([a-z0-9_-]+)/i.exec(query.trim());
        const entry = match ? findBang(match[1]) : null;
        return entry ? entry.type : "";
    }

    Component.onCompleted: {
        loadStore();
        ensureFileCache();
        loadBangConfig();
    }

    // ------------------------------------------------------------------ open / close
    function normalizeMode(m) {
        if (m === "hidden" || m === "dmenu" || m === "widgetdata") return m;
        return (m && modeOrder.indexOf(m) >= 0) ? m : "all";
    }

    function enterMode(m) {
        wallpaperSearchActive = false;
        if (m === "clipboard") loadClipboard();
        else if (m === "files" || m === "all") ensureFileCache();
        else if (m === "emoji") loadEmoji();
        else if (m === "wallpapers") loadWallpapers();
    }

    function setMode(m) {
        const nextMode = normalizeMode(m);
        if (mode === "dmenu" && nextMode !== "dmenu" && dmenuOutPath) finishDmenu("");
        const changed = nextMode !== mode;
        mode = nextMode;
        if (changed) {
            query = "";
            if (searchInput.text.length > 0) searchInput.text = "";
            previewData = ({ kind: "none", key: "" });
        }
        selected = 0;
        actionsOpen = false;
        widgetDataCtxOpen = false;
        confirmKey = "";
        enterMode(mode);
        if (mode === "clipboard") clipboardRefreshTimer.restart();
        focusTimer.restart();
    }

    function cycleMode(dir) {
        if (mode === "dmenu") return;
        const idx = modeOrder.indexOf(mode);
        if (idx < 0) {
            setMode("all");
            return;
        }
        setMode(modeOrder[(idx + dir + modeOrder.length) % modeOrder.length]);
    }

    function present(m) {
        if (mode === "dmenu" && dmenuOutPath) finishDmenu("");
        const wasOpen = open;
        const fm = Hyprland.focusedMonitor;
        if (fm) {
            for (let i = 0; i < Quickshell.screens.length; i++)
                if (Quickshell.screens[i].name === fm.name) targetScreen = Quickshell.screens[i];
        }
        searchInput.text = "";
        query = "";
        mode = normalizeMode(m);
        selected = 0;
        actionsOpen = false;
        widgetDataCtxOpen = false;
        confirmKey = "";
        enterMode(mode);

        if (wasOpen) {
            open = true;
            focusTimer.restart();
            return;
        }

        const request = ++presentGeneration;
        runCapture(["hyprctl", "-j", "activewindow"], function (raw) {
            if (request !== root.presentGeneration) return;
            try {
                const active = JSON.parse(raw);
                root.previousWindowAddress = active && active.address ? String(active.address) : "";
            } catch (e) {
                root.previousWindowAddress = "";
            }
            root.open = true;
            focusTimer.restart();
        });
    }

    function presentDmenu(prompt, inPath, outPath) {
        if (dmenuOutPath) finishDmenu("");
        const fm = Hyprland.focusedMonitor;
        if (fm) {
            for (let i = 0; i < Quickshell.screens.length; i++)
                if (Quickshell.screens[i].name === fm.name) targetScreen = Quickshell.screens[i];
        }
        dmenuPrompt = (prompt && prompt.trim().length > 0) ? prompt.trim() : "Select…";
        dmenuOutPath = String(outPath || "");
        dmenuLines = [];
        searchInput.text = "";
        query = "";
        mode = "dmenu";
        selected = 0;
        actionsOpen = false;
        widgetDataCtxOpen = false;
        confirmKey = "";

        runCapture(["cat", String(inPath || "")], function (raw) {
            root.dmenuLines = String(raw || "").split("\n").filter(l => l.length > 0);
            root.open = true;
            focusTimer.restart();
        });
    }

    function finishDmenu(value) {
        const out = dmenuOutPath;
        dmenuOutPath = "";
        dmenuLines = [];
        if (out) {
            sh("mkdir -p \"$(dirname \"$1\")\" && printf '%s' \"$2\" > \"$1.tmp\" && mv \"$1.tmp\" \"$1\"", [out, String(value || "")]);
        }
        open = false;
        actionsOpen = false;
        widgetDataCtxOpen = false;
        confirmKey = "";
        mode = "all";
    }

    function pasteIntoPreviousApp(text) {
        const content = String(text || "");
        if (!content.length) return;
        pendingPasteText = content;
        dismiss();
        pasteTimer.restart();
    }

    function dismiss() {
        dsearch.abortAll();
        if (mode === "dmenu" && dmenuOutPath) {
            finishDmenu("");
            return;
        }
        open = false;
        actionsOpen = false;
        widgetDataCtxOpen = false;
        confirmKey = "";
    }

    function toggle(m) {
        const nm = normalizeMode(m);
        if (open && mode === nm) dismiss();
        else present(nm);
    }

    Timer { id: focusTimer; interval: 30; onTriggered: searchInput.forceActiveFocus() }
    Timer {
        id: pasteTimer
        interval: 220
        repeat: false
        onTriggered: {
            const text = root.pendingPasteText;
            const address = String(root.previousWindowAddress || "").replace(/[^0-9a-fxA-FX]/g, "");
            root.pendingPasteText = "";
            if (!text.length) return;
            root.sh(
                "printf '%s' \"$2\" | wl-copy --type text/plain;charset=utf-8; " +
                "if [ -n \"$1\" ]; then hyprctl eval \"hl.dispatch(hl.dsp.focus({ window = 'address:$1' }))\" >/dev/null 2>&1 || true; fi; " +
                "sleep 0.18; wtype -M ctrl v -m ctrl",
                [address, text]
            );
        }
    }
    Timer { id: confirmTimer; interval: 12000; onTriggered: root.confirmKey = "" }
    Timer { id: previewDebounce; interval: 90; onTriggered: root.loadPreview() }
    Timer {
        id: clipboardRefreshTimer
        interval: 180
        repeat: false
        onTriggered: if (root.open && root.mode === "clipboard") root.loadClipboard()
    }

    // ------------------------------------------------------------------ text scoring / highlight / math (delegated to LauncherHelpers.js)
    function scoreText(text, terms, fuzzy) { return Helpers.scoreText(text, terms, fuzzy); }
    function esc(s) { return Helpers.esc(s); }
    function highlight(text, hits, color) { return Helpers.highlight(text, hits, color); }

    function iconSrc(name, fallback) {
        if (name && name.charAt(0) === "/") return "file://" + name;
        if (name) {
            const p = Quickshell.iconPath(name, true);
            if (p !== "") return p;
        }
        if (fallback) {
            if (fallback.charAt(0) === "/") return "file://" + fallback;
            const fp = Quickshell.iconPath(fallback, true);
            if (fp !== "") return fp;
        }
        return "";
    }

    function fmtNum(v) { return Helpers.fmtNum(v); }
    function humanSize(b) { return Helpers.humanSize(b); }
    function tilde(p) { return p.indexOf(homeDir) === 0 ? "~" + p.slice(homeDir.length) : p; }
    function calcEval(src) { return Helpers.calcEval(src); }

    function calcItem(q) {
        const body = q.charAt(0) === "=" ? q.slice(1).trim() : q;
        if (body.length === 0) return null;
        const forced = q.charAt(0) === "=";
        if (!forced && !/[-+*\/^%()×÷]/.test(body.replace(/^[-+]/, "")) ) return null;
        if (!forced && /^[a-z ]+$/i.test(body)) return null;
        const v = Helpers.calcEval(body);
        if (isNaN(v)) return null;
        const txt = Helpers.fmtNum(v);
        return {
            key: "calc", section: "Calculator", title: txt, subtitle: body + " =", glyph: "󰃬", badge: "Result", hits: [],
            actions: [{ label: "Copy Result", run: () => Quickshell.execDetached(["wl-copy", txt]) }]
        };
    }

    function unitItem(q) {
        const conv = Helpers.convertUnit(q);
        if (!conv) return null;
        return {
            key: "unit", section: "Conversion", title: conv.title, subtitle: "Unit conversion",
            glyph: "󰓡", badge: "Result", hits: [],
            actions: [{ label: "Copy Result", run: () => Quickshell.execDetached(["wl-copy", conv.resultText]) }]
        };
    }

    // ------------------------------------------------------------------ item builders
    function openUrl(u) { Quickshell.execDetached(["xdg-open", u]); }

    function urlItem(q) {
        const t = q.trim();
        if (/\s/.test(t)) return null;
        if (!/^(https?:\/\/\S+|www\.\S+|[a-z0-9-]+(\.[a-z0-9-]+)*\.(com|org|net|io|dev|app|co|ai|me|edu|gov|xyz|tv|sh|bw|za|uk|de|fr|info|wiki|gg|ly|to)(\/\S*)?)$/i.test(t)) return null;
        const url = /^https?:\/\//i.test(t) ? t : "https://" + t;
        return {
            key: "url", section: "Web", title: "Open " + t, subtitle: url, glyph: "󰌷", badge: "URL", hits: [],
            actions: [{ label: "Open in Browser", run: () => root.openUrl(url) },
                      { label: "Copy URL", run: () => Quickshell.execDetached(["wl-copy", url]) }]
        };
    }

    function webItems(q) {
        const url = searchUrl + encodeURIComponent(q.trim());
        return [{ key: "web", section: "Web", title: "Search the web for “" + q.trim() + "”", subtitle: "", glyph: "󰖟",
                  badge: "Web", hits: [], actions: [{ label: "Search", run: () => root.openUrl(url) }] }];
    }

    function bangItems(q) {
        const trimmed = q.trim();
        const match = /^!([a-z0-9_-]*)(?:\s+(.*))?$/i.exec(trimmed);
        if (!match) return [];
        const name = match[1].toLowerCase();
        const body = String(match[2] || "").trim();
        if (!name) {
            return bangConfig.map(b => {
                const isCmd = b.type === "cmd" || b.type === "command";
                const isSh = b.type === "sh" || b.type === "shell";
                const isRag = b.type === "dsearch-rag";
                const isDsearch = b.type === "dsearch-filter";
                const sub = b.description || (isCmd ? ("Run: " + (b.cmd || "")) : ("Search " + (b.label || b.bang)));
                return {
                    key: "bang-hint:" + b.bang,
                    section: "Available !bangs",
                    title: "!" + b.bang + (b.label ? " · " + b.label : ""),
                    subtitle: sub,
                    glyph: isRag ? "󰚩" : (isDsearch ? "󰍉" : ((isCmd || isSh) ? "󰆍" : "󰖟")),
                    badge: isRag ? "RAG" : (isDsearch ? "dsearch" : ((isCmd || isSh) ? "Command" : "Bang")),
                    hits: [],
                    actions: [{ label: "Use !" + b.bang, keepOpen: true, run: () => { searchInput.text = "!" + b.bang + " "; searchInput.cursorPosition = searchInput.text.length; searchInput.forceActiveFocus(); } }]
                };
            });
        }
        const bang = findBang(name);
        if (!bang) {
            return [{ key: "bang-unknown:" + name, section: "Bangs", title: "Unknown bang: !" + name,
                      subtitle: "Edit ~/.config/quickshell/data/bangs.json to add it. Try !ask, !ocr, !web, !cal, !sh or !yt.", glyph: "󰋔", badge: "Help", hits: [],
                      actions: [{ label: "Open launcher documentation", run: () => root.openUrl("file://" + Quickshell.shellPath("docs/LAUNCHER.md")) }] }];
        }
        if (bang.type === "dsearch-rag") {
            const items = [];
            if (!body) {
                items.push({
                    key: "bang-rag-hint",
                    section: "dsearch · Streamed RAG (!ask)",
                    title: "!ask <question>",
                    subtitle: "Stream a grounded local answer with clickable source citations in the preview pane",
                    glyph: "󰚩",
                    badge: "RAG",
                    hits: [],
                    preview: { kind: "rag", status: "idle", answer: "", sources: [], error: "" },
                    actions: [{ label: "Type a question", keepOpen: true, run: () => {} }]
                });
                return items;
            }
            const sameQ = dsearch.ragQuery === body;
            const status = sameQ ? dsearch.ragStatus : "idle";
            const answer = sameQ ? dsearch.ragAnswer : "";
            const sources = sameQ ? dsearch.ragSources : [];
            items.push({
                key: "bang-rag:" + body,
                section: "dsearch · Streamed RAG (!ask)",
                title: status === "streaming" || status === "retrieving" || status === "thinking"
                    ? ("Streaming answer for “" + body + "”…")
                    : (status === "ready" ? ("Answer ready: " + body) : ("Ask dsearch AI: " + body)),
                subtitle: answer ? answer.replace(/\s+/g, " ").slice(0, 110) : ("Press Enter to stream via " + root.answerModel),
                glyph: "󰚩",
                badge: status === "ready" ? "Ready" : "RAG",
                hits: [],
                copySnippet: answer || body,
                copyPath: body,
                preview: { kind: "rag", status: status, answer: answer, sources: sources, error: sameQ ? dsearch.ragError : "" },
                actions: [
                    { label: status === "streaming" ? "Stop Stream" : "Stream Answer", keepOpen: true, run: () => { if (dsearch.ragStreaming) dsearch.abortRag(); else root.requestAiAnswer(body); } },
                    { label: "Open in dsearch Web UI", run: () => Quickshell.execDetached([root.dsearchBin, "--frontend", "--ask", body]) },
                    { label: "Copy Answer", run: () => { Quickshell.execDetached(["wl-copy", answer || body]); Notify.status("Copied answer"); } }
                ]
            });
            for (let i = 0; i < sources.length; i++) {
                const s = sources[i];
                const sPath = String(s.path || s.url || "");
                const loc = s.page ? ("p." + s.page + " · ") : (s.line ? ("L" + s.line + " · ") : "");
                items.push({
                    key: "rag-src:" + i + ":" + sPath,
                    section: "Cited Sources",
                    title: "[" + (s.id || (i + 1)) + "] " + String(s.name || sPath || "Source"),
                    subtitle: loc + String(s.snippet || sPath),
                    glyph: s.url ? "󰖟" : "󰈦",
                    badge: s.page ? ("p." + s.page) : "Source",
                    hits: [],
                    filePath: s.path || "",
                    fileLine: Number(s.line) || 0,
                    copyPath: sPath,
                    copySnippet: String(s.snippet || ""),
                    preview: { kind: "rag", status: status, answer: answer, sources: sources, error: sameQ ? dsearch.ragError : "" },
                    actions: [
                        { label: "Open Source", run: () => root.openRagSource(s) },
                        { label: "Open in Neovim", run: () => { if (s.path) root.openInNeovim(s.path, Number(s.line) || 0); } },
                        { label: "Copy Source Path", run: () => { Quickshell.execDetached(["wl-copy", sPath]); Notify.status("Copied path"); } }
                    ]
                });
            }
            return items;
        }
        if (bang.type === "dsearch-filter") {
            const filter = String(bang.filter || "");
            const terms = body.toLowerCase().split(/\s+/).filter(t => t.length > 0);
            const items = [];
            if (dsearch.activeFilter === filter && dsearch.results.length > 0) {
                for (let i = 0; i < dsearch.results.length; i++) {
                    const mapped = dsearchHitToItem(dsearch.results[i], terms, "dsearch · " + (bang.label || name));
                    if (mapped) items.push(mapped);
                }
            }
            if (items.length === 0) {
                items.push({
                    key: "bang-ds-empty:" + name + ":" + body,
                    section: "dsearch · " + (bang.label || name),
                    title: dsearch.searching ? ("Searching " + (bang.label || name) + "…")
                        : (body ? ("No matches in " + (bang.label || name) + " for “" + body + "”")
                                : ("!" + name + " <query>")),
                    subtitle: bang.description || ("Filter: " + filter),
                    glyph: name === "cal" ? "󰃭" : (name === "web" ? "󰖟" : "󰋩"),
                    badge: bang.label || "dsearch",
                    hits: [],
                    actions: [{ label: "Open in dsearch Web UI", run: () => Quickshell.execDetached([root.dsearchBin, "--frontend"]) }]
                });
            }
            return items;
        }
        if (bang.type === "cmd" || bang.type === "command") {
            const rawCmd = String(bang.cmd || "").trim();
            if (!rawCmd) return [];
            const hasPlaceholder = rawCmd.indexOf("{query}") >= 0;
            if (hasPlaceholder && !body) {
                return [{
                    key: "bang-cmd-hint:" + name,
                    section: bang.label || name,
                    title: "!" + name + " <args>",
                    subtitle: bang.description || ("Runs: " + rawCmd),
                    glyph: "󰆍", badge: "Command", hits: [],
                    actions: [{ label: "Type arguments", keepOpen: true, run: () => {} }]
                }];
            }
            // The query is passed to the shell as a positional argument ("$1") and is never
            // spliced into the script text, so `!bang foo; rm -rf ~` cannot run extra commands.
            // (Use a bare {query} in the template; inside single quotes "$1" stays literal.)
            const script = hasPlaceholder ? rawCmd.replace(/\{query\}/g, () => '"$1"') : (body ? rawCmd + ' "$1"' : rawCmd);
            const quoted = "'" + body.replace(/'/g, "'\\''") + "'";
            // Display / clipboard form only: the query shell-quoted into the command.
            const shownCmd = hasPlaceholder ? rawCmd.replace(/\{query\}/g, () => quoted) : (body ? rawCmd + " " + quoted : rawCmd);
            const label = bang.label || name;
            return [{
                key: "bang-cmd:" + name + ":" + shownCmd,
                section: label,
                title: label + (body && !hasPlaceholder ? " (" + body + ")" : ""),
                subtitle: "$ " + shownCmd,
                glyph: "󰆍", badge: "Command", hits: [],
                actions: [
                    { label: "Run " + label, confirm: !!bang.confirm, run: () => Quickshell.execDetached(["sh", "-c", script, "_", body]) },
                    { label: "Run in Terminal", confirm: !!bang.confirm, run: () => Quickshell.execDetached(root.terminalExecArgs(["sh", "-c", script + "; echo; printf 'Press Enter to close…'; read _", "_", body])) },
                    { label: "Copy Command", run: () => Quickshell.execDetached(["wl-copy", shownCmd]) }
                ]
            }];
        }
        if (bang.type === "sh" || bang.type === "shell") {
            if (!body) {
                return [{
                    key: "bang-sh-hint:" + name,
                    section: bang.label || "Shell Command",
                    title: "!" + name + " <command>",
                    subtitle: "Type a shell command to execute",
                    glyph: "󰆍", badge: "Command", hits: [],
                    actions: [{ label: "Type a command", keepOpen: true, run: () => {} }]
                }];
            }
            return [{
                key: "bang-sh:" + body,
                section: bang.label || "Shell Command",
                title: body,
                subtitle: "Run shell command",
                glyph: "󰆍", badge: "Command", hits: [],
                actions: [
                    { label: "Run", run: () => Quickshell.execDetached(["sh", "-c", body]) },
                    { label: "Run in Terminal", run: () => Quickshell.execDetached(root.terminalExecArgs(["sh", "-c", body + "; echo; printf 'Press Enter to close…'; read _"])) },
                    { label: "Copy Command", run: () => Quickshell.execDetached(["wl-copy", body]) }
                ]
            }];
        }
        if (bang.type === "url") {
            const emptyUrl = String(bang.emptyUrl || "").trim();
            if (!body) {
                return [{
                    key: "bang-url-hint:" + name,
                    section: bang.label || name,
                    title: emptyUrl ? ("Open " + (bang.label || name)) : ("!" + name + " <query>"),
                    subtitle: emptyUrl ? emptyUrl : "Type a search term after the bang",
                    glyph: "󰖟", badge: bang.label || name, hits: [],
                    actions: [emptyUrl ? { label: "Open " + (bang.label || name), run: () => root.openUrl(emptyUrl) } : { label: "Type a query", keepOpen: true, run: () => {} }]
                }];
            }
            const template = String(bang.template || "");
            const url = template.replace(/\{query\}/g, encodeURIComponent(body));
            return [{ key: "bang-url:" + name + ":" + body, section: bang.label || name, title: "Search " + (bang.label || name) + " for “" + body + "”", subtitle: url, glyph: "󰖟", badge: bang.label || name, hits: [], actions: [{ label: "Search " + (bang.label || name), run: () => root.openUrl(url) }] }];
        }
        return [];
    }

    function runItem(q) {
        const cmd = q.slice(1).trim();
        if (cmd.length === 0) return [];
        return [{
            key: "run", section: "Run", title: cmd, subtitle: "Run shell command", glyph: "󰆍", badge: "Command", hits: [],
            actions: [
                { label: "Run", run: () => Quickshell.execDetached(["sh", "-c", cmd]) },
                { label: "Run in Terminal", run: () => Quickshell.execDetached(root.terminalExecArgs(["sh", "-c", cmd + "; echo; printf 'Press Enter to close…'; read _"])) }
            ]
        }];
    }

    function launchApp(e) {
        bumpApp(e.id);
        e.execute();
    }

    function buildAppActions(e, hiddenState) {
        const key = "app:" + e.id;
        const pinnedState = isPinned(key);
        const acts = [{ label: "Open", run: () => root.launchApp(e) }];
        if (!hiddenState) {
            acts.push({
                label: pinnedState ? "Unpin Favorite (Ctrl+P)" : "Pin Favorite (Ctrl+P)",
                keepOpen: true,
                run: () => root.togglePinned(key)
            });
        }
        const da = e.actions || [];
        for (let k = 0; k < da.length; k++) {
            const a = da[k];
            acts.push({ label: a.name, run: () => { root.bumpApp(e.id); a.execute(); } });
        }
        acts.push({
            label: "Copy .desktop Path",
            run: () => root.copyDesktopPath(e.id)
        });
        acts.push({
            label: "Copy Desktop ID",
            run: () => Quickshell.execDetached(["wl-copy", e.id])
        });
        if (e.execString) {
            acts.push({
                label: "Copy Exec Command",
                run: () => Quickshell.execDetached(["wl-copy", e.execString])
            });
        }
        acts.push({
            label: hiddenState ? "Unhide from Launcher" : "Hide from Launcher",
            keepOpen: true,
            run: () => root.setAppHidden(e.id, !hiddenState)
        });
        return acts;
    }

    function appItems(terms, onlyHidden) {
        const entries = DesktopEntries.applications.values;
        const out = [];
        const now = Date.now();
        for (let i = 0; i < entries.length; i++) {
            const e = entries[i];
            if (e.noDisplay) continue;
            const hidden = isAppHidden(e.id);
            if (onlyHidden ? !hidden : hidden) continue;

            const rec = store.apps[e.id];
            let boost = 0;
            if (rec) {
                boost = Math.min(rec.n, 30) * 12;
                const days = (now - rec.t) / 86400000;
                if (days < 7) boost += Math.round((7 - days) * 8);
            }
            let s = 0;
            let hits = [];
            if (terms.length > 0) {
                const m = scoreText(e.name, terms, true);
                if (m) { s = m.s; hits = m.hits; }
                else {
                    const extra = ((e.genericName || "") + " " + (e.keywords ? e.keywords.join(" ") : "") + " " + (e.comment || "") + " " + e.id).toLowerCase();
                    let ok = true;
                    for (let t = 0; t < terms.length; t++) if (extra.indexOf(terms[t]) < 0) { ok = false; break; }
                    if (!ok) continue;
                    s = 60;
                }
            }
            out.push({
                key: "app:" + e.id,
                section: onlyHidden ? "Hidden Applications" : "Applications",
                title: e.name,
                subtitle: e.genericName || e.comment || e.id,
                icon: e.icon,
                iconFb: "application-x-executable",
                glyph: "󰣆",
                badge: onlyHidden ? "Hidden" : "Application",
                pinned: !onlyHidden && isPinned("app:" + e.id),
                hits: hits,
                score: s + boost,
                boost: boost,
                actions: buildAppActions(e, hidden)
            });
        }
        out.sort((a, b) => (b.score - a.score) || a.title.localeCompare(b.title));
        return out;
    }

    function buildCommandEntry(c, s, hits) {
        const key = "cmd:" + c.id;
        const pinnedState = isPinned(key);
        const act = c.fn
            ? { label: c.title, keepOpen: !!c.keepOpen, run: c.fn }
            : (c.mode
                ? { label: "Open", keepOpen: true, run: () => root.setMode(c.mode) }
                : { label: c.title, confirm: !!c.confirm, run: () => Quickshell.execDetached(c.cmd) });
        return {
            key: key,
            section: "Commands",
            title: c.title,
            subtitle: c.confirm ? "Asks for confirmation" : "",
            glyph: c.glyph,
            badge: "Command",
            pinned: pinnedState,
            hits: hits || [],
            score: s || 0,
            actions: [
                act,
                {
                    label: pinnedState ? "Unpin Favorite (Ctrl+P)" : "Pin Favorite (Ctrl+P)",
                    keepOpen: true,
                    run: () => root.togglePinned(key)
                }
            ]
        };
    }

    function commandItems(terms, limit) {
        const out = [];
        for (let i = 0; i < sysCommands.length; i++) {
            const c = sysCommands[i];
            const m = scoreText(c.title, terms, true);
            let s;
            let hits = [];
            if (m) { s = m.s; hits = m.hits; }
            else {
                let ok = true;
                for (let t = 0; t < terms.length; t++) if (c.kw.indexOf(terms[t]) < 0) { ok = false; break; }
                if (!ok) continue;
                s = 80;
            }
            out.push(buildCommandEntry(c, s, hits));
        }
        out.sort((a, b) => b.score - a.score);
        return out.slice(0, limit);
    }

    // ---- file format visuals (live image thumbnails + XDG icon lookup + Nerd Font format glyphs)
    function isImageName(name) { return Helpers.isImageName(name); }

    function fileFormatInfo(name, isDir, fullPath) {
        if (isDir) {
            return { icon: "folder", iconFb: "inode-directory", glyph: "󰉋", fmtBadge: "Folder" };
        }
        const dot = name.lastIndexOf(".");
        const ext = dot > 0 ? name.slice(dot + 1).toLowerCase() : "";

        if (isImageName(name)) {
            return { icon: fullPath, iconFb: "image-x-generic", glyph: "󰋩", fmtBadge: ext.toUpperCase() };
        }

        const table = {
            pdf:      { icon: "application-pdf",        fb: "x-office-document",     glyph: "󰈦" },
            md:       { icon: "text-x-markdown",        fb: "text-x-generic",        glyph: "󰍔" },
            markdown: { icon: "text-x-markdown",        fb: "text-x-generic",        glyph: "󰍔" },
            rst:      { icon: "text-x-generic",         fb: "",                      glyph: "󰍔" },
            org:      { icon: "text-x-generic",         fb: "",                      glyph: "󰍔" },
            tex:      { icon: "text-x-tex",             fb: "text-x-generic",        glyph: "󰙩" },
            typ:      { icon: "text-x-generic",         fb: "",                      glyph: "󰙩" },
            txt:      { icon: "text-x-generic",         fb: "",                      glyph: "󰈙" },
            log:      { icon: "text-x-log",             fb: "text-x-generic",        glyph: "󰈙" },
            doc:      { icon: "x-office-document",      fb: "",                      glyph: "󰈬" },
            docx:     { icon: "x-office-document",      fb: "",                      glyph: "󰈬" },
            odt:      { icon: "x-office-document",      fb: "",                      glyph: "󰈬" },
            rtf:      { icon: "x-office-document",      fb: "",                      glyph: "󰈬" },
            epub:     { icon: "application-epub+zip",   fb: "x-office-document",     glyph: "󰂺" },
            xls:      { icon: "x-office-spreadsheet",   fb: "",                      glyph: "󰈛" },
            xlsx:     { icon: "x-office-spreadsheet",   fb: "",                      glyph: "󰈛" },
            ods:      { icon: "x-office-spreadsheet",   fb: "",                      glyph: "󰈛" },
            csv:      { icon: "text-csv",               fb: "x-office-spreadsheet",  glyph: "󰈛" },
            tsv:      { icon: "text-csv",               fb: "x-office-spreadsheet",  glyph: "󰈛" },
            ppt:      { icon: "x-office-presentation",  fb: "",                      glyph: "󰈧" },
            pptx:     { icon: "x-office-presentation",  fb: "",                      glyph: "󰈧" },
            odp:      { icon: "x-office-presentation",  fb: "",                      glyph: "󰈧" },
            mp4:      { icon: "video-x-generic",        fb: "",                      glyph: "󰕧" },
            mkv:      { icon: "video-x-generic",        fb: "",                      glyph: "󰕧" },
            webm:     { icon: "video-x-generic",        fb: "",                      glyph: "󰕧" },
            mov:      { icon: "video-x-generic",        fb: "",                      glyph: "󰕧" },
            avi:      { icon: "video-x-generic",        fb: "",                      glyph: "󰕧" },
            mp3:      { icon: "audio-x-generic",        fb: "",                      glyph: "󰎆" },
            flac:     { icon: "audio-x-generic",        fb: "",                      glyph: "󰎆" },
            wav:      { icon: "audio-x-generic",        fb: "",                      glyph: "󰎆" },
            ogg:      { icon: "audio-x-generic",        fb: "",                      glyph: "󰎆" },
            m4a:      { icon: "audio-x-generic",        fb: "",                      glyph: "󰎆" },
            opus:     { icon: "audio-x-generic",        fb: "",                      glyph: "󰎆" },
            zip:      { icon: "package-x-generic",      fb: "",                      glyph: "󰗀" },
            tar:      { icon: "package-x-generic",      fb: "",                      glyph: "󰗀" },
            gz:       { icon: "package-x-generic",      fb: "",                      glyph: "󰗀" },
            xz:       { icon: "package-x-generic",      fb: "",                      glyph: "󰗀" },
            zst:      { icon: "package-x-generic",      fb: "",                      glyph: "󰗀" },
            tgz:      { icon: "package-x-generic",      fb: "",                      glyph: "󰗀" },
            bz2:      { icon: "package-x-generic",      fb: "",                      glyph: "󰗀" },
            "7z":     { icon: "package-x-generic",      fb: "",                      glyph: "󰗀" },
            rar:      { icon: "package-x-generic",      fb: "",                      glyph: "󰗀" },
            iso:      { icon: "application-x-cd-image", fb: "package-x-generic",     glyph: "󰗮" },
            py:       { icon: "text-x-python",          fb: "text-x-script",         glyph: "󰌠" },
            ipynb:    { icon: "text-x-python",          fb: "text-x-script",         glyph: "󰌠" },
            rs:       { icon: "text-x-rust",            fb: "text-x-source",         glyph: "󱘗" },
            c:        { icon: "text-x-csrc",            fb: "",                      glyph: "󰙱" },
            h:        { icon: "text-x-chdr",            fb: "",                      glyph: "󰙱" },
            cpp:      { icon: "text-x-c++src",          fb: "",                      glyph: "󰙲" },
            hpp:      { icon: "text-x-c++hdr",          fb: "",                      glyph: "󰙲" },
            js:       { icon: "text-x-javascript",      fb: "text-x-script",         glyph: "󰌞" },
            jsx:      { icon: "text-x-javascript",      fb: "text-x-script",         glyph: "󰌞" },
            ts:       { icon: "text-x-typescript",      fb: "text-x-script",         glyph: "󰛦" },
            tsx:      { icon: "text-x-typescript",      fb: "text-x-script",         glyph: "󰛦" },
            qml:      { icon: "text-x-qml",             fb: "text-x-script",         glyph: "󰘳" },
            sh:       { icon: "text-x-script",          fb: "",                      glyph: "󰆍" },
            fish:     { icon: "text-x-script",          fb: "",                      glyph: "󰆍" },
            zsh:      { icon: "text-x-script",          fb: "",                      glyph: "󰆍" },
            bash:     { icon: "text-x-script",          fb: "",                      glyph: "󰆍" },
            html:     { icon: "text-html",              fb: "",                      glyph: "󰖟" },
            htm:      { icon: "text-html",              fb: "",                      glyph: "󰖟" },
            css:      { icon: "text-css",               fb: "",                      glyph: "󰌜" },
            scss:     { icon: "text-css",               fb: "",                      glyph: "󰌜" },
            json:     { icon: "application-json",       fb: "text-x-generic",        glyph: "󰘦" },
            toml:     { icon: "text-x-generic",         fb: "",                      glyph: "󰘦" },
            yaml:     { icon: "application-x-yaml",     fb: "text-x-generic",        glyph: "󰘦" },
            yml:      { icon: "application-x-yaml",     fb: "text-x-generic",        glyph: "󰘦" },
            xml:      { icon: "application-xml",        fb: "text-x-generic",        glyph: "󰗀" },
            cur:      { icon: "application-x-theme",    fb: "",                      glyph: "󰇀" },
            ani:      { icon: "application-x-theme",    fb: "",                      glyph: "󰇀" }
        };

        const entry = table[ext];
        if (entry) {
            return {
                icon: entry.icon,
                iconFb: entry.fb,
                glyph: entry.glyph,
                fmtBadge: ext ? ext.toUpperCase() : ""
            };
        }
        return {
            icon: "text-x-generic",
            iconFb: "",
            glyph: "󰈔",
            fmtBadge: ext ? ext.toUpperCase() : ""
        };
    }

    function ocrImageFile(filePath, math) {
        if (!filePath) return;
        const args = [dsearchBin, "ocr", "file", String(filePath)];
        if (root.previousWindowAddress) args.push("--window", root.previousWindowAddress);
        if (math) args.push("--math");
        Quickshell.execDetached(args);
    }

    function openInNeovim(filePath, line) {
        if (!filePath) return;
        const ln = Number(line) > 0 ? Number(line) : 1;
        const cmd = ln > 1 ? ["nvim", "+" + ln, String(filePath)] : ["nvim", String(filePath)];
        Quickshell.execDetached(editorInTerminal ? root.terminalExecArgs(cmd) : cmd);
    }

    function openRagSource(source) {
        if (!source) return;
        const url = String(source.url || "");
        const p = String(source.path || "");
        if (url.length > 0) {
            root.openUrl(url);
            dismiss();
        } else if (p.length > 0) {
            const pg = Number(source.page) || 0;
            const ln = Number(source.line) || 0;
            if (pg > 0 || ln > 0) root.openAtMatch(p, { page: pg, line: ln, needle: dsearch.ragQuery });
            else Quickshell.execDetached(["xdg-open", p]);
            dismiss();
        }
    }

    function fillCmd(tpl, vars) {
        return tpl.map(a => String(a).replace(/\{(file|page|line|find)\}/g, (_m, k) => String(vars[k])));
    }

    // Search string handed to the viewer: the whole query for a phrase hit, else the longest word.
    function matchNeedle(cr) {
        const q = query.trim();
        if (cr && cr.phrase) return q;
        const words = q.split(/\s+/).filter(w => w.length > 0).sort((a, b) => b.length - a.length);
        return words.length > 0 ? words[0] : q;
    }

    function openAtMatch(p, jump) {
        if (jump.page) {
            const vars = { file: p, page: jump.page, line: jump.line || 1, find: jump.needle };
            if (pdfViewerCmd.length > 0) { Quickshell.execDetached(fillCmd(pdfViewerCmd, vars)); return; }
            root.sh(
                'f="$1"; pg="$2"; n="$3"; ' +
                'if command -v zathura >/dev/null 2>&1; then zathura -P "$pg" -f "$n" "$f" 2>/dev/null || zathura -P "$pg" "$f"; ' +
                'elif command -v okular >/dev/null 2>&1; then okular --page "$pg" --find "$n" "$f" 2>/dev/null || okular --page "$pg" "$f"; ' +
                'elif command -v evince >/dev/null 2>&1; then evince --page-index="$pg" --find="$n" "$f" 2>/dev/null || evince --page-index="$pg" "$f"; ' +
                'elif command -v mupdf >/dev/null 2>&1; then mupdf "$f" "$pg"; ' +
                'else xdg-open "$f"; fi',
                [p, String(jump.page), jump.needle]);
        } else if (jump.line) {
            const cmd = fillCmd(editorCmd, { file: p, page: 1, line: jump.line, find: jump.needle });
            Quickshell.execDetached(editorInTerminal ? root.terminalExecArgs(cmd) : cmd);
        } else {
            Quickshell.execDetached(["xdg-open", p]);
        }
    }

    function showInFolder(filePath) {
        if (!filePath) return;
        Quickshell.execDetached([
            "python3", "-c",
            "import os, subprocess, sys, urllib.parse\n" +
            "p = os.path.abspath(sys.argv[1])\n" +
            "uri = 'file://' + urllib.parse.quote(p, safe='/')\n" +
            "gvar = \"['\" + uri.replace(\"'\", \"\\\\'\") + \"']\"\n" +
            "r = subprocess.run(['gdbus', 'call', '--session', '--dest', 'org.freedesktop.FileManager1', " +
            "'--object-path', '/org/freedesktop/FileManager1', '--method', 'org.freedesktop.FileManager1.ShowItems', gvar, ''], " +
            "stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)\n" +
            "if r.returncode != 0:\n" +
            "    subprocess.Popen(['xdg-open', os.path.dirname(p) or '/'])\n",
            String(filePath)
        ]);
    }

    function buildFileActions(p, dir, isDir, name, jump) {
        const acts = [
            jump && (jump.page || jump.line)
                ? { label: jump.page ? ("Open at page " + jump.page) : ("Open at line " + jump.line), run: () => root.openAtMatch(p, jump) }
                : { label: "Open", run: () => Quickshell.execDetached(["xdg-open", p]) },
            { label: "Show in Folder", run: () => root.showInFolder(p) }
        ];
        if (jump && (jump.page || jump.line)) {
            acts.push({ label: "Open (no jump)", run: () => Quickshell.execDetached(["xdg-open", p]) });
        }
        if (!isDir && isImageName(name)) {
            acts.push(
                { label: "Extract Printed Text (Rust OCR)", run: () => root.ocrImageFile(p, false) },
                { label: "Recognise Formula as LaTeX", run: () => root.ocrImageFile(p, true) }
            );
            if (semanticSearchEnabled) {
                acts.push({ label: "Find Visually Similar Images", run: () => root.requestImageSearch(p) });
            }
        }
        acts.push(
            { label: "Open in Neovim (Ctrl+E)", run: () => root.openInNeovim(p, jump ? jump.line : 0) },
            { label: "Copy Path (Ctrl+C)", run: () => { Quickshell.execDetached(["wl-copy", p]); Notify.status("Copied path"); } },
            { label: "Open Terminal Here", run: () => Quickshell.execDetached(root.terminalDirArgs(isDir ? p : dir)) }
        );
        return acts;
    }

    function dsearchHitToItem(cr, terms, sectionOverride) {
        if (!cr) return null;
        const kind = String(cr.kind || "file");
        const p = String(cr.path || "");
        const snip = String(cr.snippet || "").trim();
        const score = Number(cr.score) || 0;

        if (kind === "calendar") {
            const title = String(cr.title || "Calendar event");
            const dateOnly = p.length >= 10 ? p.slice(0, 10) : "";
            return {
                key: "cal:" + p + ":" + title,
                section: sectionOverride || "dsearch · Calendar",
                title: title,
                subtitle: snip || p,
                glyph: "󰃭",
                badge: "Calendar",
                hits: [],
                score: 9000 + score,
                copyPath: p,
                copySnippet: title + (snip ? (" · " + snip) : ""),
                preview: { type: "dsearch", kind: "calendar", id: p, path: p, title: title, snippet: snip },
                actions: [
                    { label: "Open in Calendar", run: () => Quickshell.execDetached(dateOnly ? [root.dsearchBin, "calendar", "open", dateOnly] : [root.dsearchBin, "calendar", "open"]) },
                    { label: "Copy Event", run: () => { Quickshell.execDetached(["wl-copy", title + " · " + snip]); Notify.status("Copied event"); } }
                ]
            };
        }

        if (kind === "conversation" || kind === "answer" || kind === "web_page" || kind === "article") {
            const isConv = kind === "conversation" || kind === "answer";
            const id = String(cr.id || p || "").trim();
            const url = isConv ? "" : (p.indexOf("http") === 0 ? p : String(cr.url || ""));
            const title = String(cr.title || (isConv ? "Saved conversation" : "Saved article")).trim();
            const targetFlag = isConv ? "--conversation" : "--page";
            return {
                key: (isConv ? "conv:" : "web:") + id + ":" + title,
                section: sectionOverride || (isConv ? "dsearch · Conversations" : "dsearch · Web Captures"),
                title: title,
                subtitle: snip || (url || "Saved in dsearch"),
                glyph: isConv ? "󰭻" : "󰖟",
                badge: isConv ? (kind === "answer" ? "Answer" : "Chat") : "Web",
                hits: [],
                score: 8000 + score,
                copyPath: url || id,
                copySnippet: snip || title,
                preview: { type: "dsearch", kind: kind, id: id, path: p, title: title, snippet: snip },
                actions: [
                    url
                        ? { label: "Open URL in Browser", run: () => root.openUrl(url) }
                        : { label: "Open in dsearch Web UI", run: () => Quickshell.execDetached([root.dsearchBin, "--frontend", targetFlag, id]) },
                    { label: "Copy URL / ID", run: () => { Quickshell.execDetached(["wl-copy", url || id]); Notify.status("Copied"); } },
                    { label: "Copy Snippet", run: () => { Quickshell.execDetached(["wl-copy", snip || title]); Notify.status("Copied snippet"); } }
                ]
            };
        }

        if (kind === "dir" || kind === "directory" || kind === "folder") return null;
        if (p.length > 1 && p.charAt(p.length - 1) === "/") return null;
        if (!p) return null;
        const slash = p.lastIndexOf("/");
        const name = String(cr.title || (slash >= 0 ? p.slice(slash + 1) : p));
        const dir = slash > 0 ? p.slice(0, slash) : "/";
        const m = scoreText(name, terms, false);
        const hh = m ? m.hits : [];
        const fmt = fileFormatInfo(name, false, p);
        const sub = snip ? (snip + " · " + tilde(dir)) : tilde(dir);
        return {
            key: "file:" + p,
            section: sectionOverride || "dsearch · Files & Content",
            title: name,
            subtitle: sub,
            icon: fmt.icon,
            iconFb: fmt.iconFb,
            glyph: fmt.glyph,
            badge: kind === "image" ? "OCR" : (fmt.fmtBadge || "File"),
            hits: hh,
            score: 10000 + score,
            filePath: p,
            fileLine: 0,
            copyPath: p,
            copySnippet: snip || name,
            preview: { type: "dsearch", kind: kind, id: p, path: p, title: name, snippet: snip, isDir: false },
            actions: buildFileActions(p, dir, false, name, null)
        };
    }

    function isFilePathAllowed(filePath) {
        const p = String(filePath || "");
        if (!p) return true;
        const slash = p.lastIndexOf("/");
        const name = (slash >= 0 ? p.slice(slash + 1) : p).toLowerCase();
        const dot = name.lastIndexOf(".");
        const ext = (dot > 0 && dot < name.length - 1) ? name.slice(dot + 1) : "";

        const excl = Config.launcherExcludedExtensions;
        if (Array.isArray(excl) && excl.length > 0 && ext.length > 0) {
            for (let i = 0; i < excl.length; i++) {
                if (String(excl[i] || "").toLowerCase().replace(/^\.+/, "") === ext) return false;
            }
        }
        const allow = Config.launcherAllowedExtensions;
        if (Array.isArray(allow) && allow.length > 0) {
            if (!ext) return false;
            for (let j = 0; j < allow.length; j++) {
                if (String(allow[j] || "").toLowerCase().replace(/^\.+/, "") === ext) return true;
            }
            return false;
        }
        return true;
    }

    // ---- fast lexical dsearch (/api/launcher) + local filename cache
    function fileItemsFromCache(terms, limit) {
        const _frev = root.filterRev;
        const _excl = Config.launcherExcludedExtensions;
        const _allow = Config.launcherAllowedExtensions;
        const out = [];
        const seen = {};
        const qTrim = query.trim();

        // 1. dsearch `/api/launcher` lexical/BM25 results (fetched via XMLHttpRequest)
        if (terms.length > 0 && dsearch.activeFilter === "" && dsearch.results.length > 0) {
            for (let i = 0; i < dsearch.results.length; i++) {
                const cr = dsearch.results[i];
                const idKey = String(cr.path || cr.title || i);
                if (seen[idKey]) continue;
                if (cr.path && !isFilePathAllowed(cr.path)) continue;
                seen[idKey] = true;
                const mapped = dsearchHitToItem(cr, terms, "");
                if (mapped) out.push(mapped);
            }
        }

        // 2. Filename / path cache (deduplicated against /api/launcher hits; folders excluded)
        const src = cachedFiles;
        for (let i = 0; i < src.length; i++) {
            let p = src[i];
            if (p.length > 1 && p.charAt(p.length - 1) === "/") continue;
            if (!isFilePathAllowed(p)) continue;
            const isDir = false;
            if (seen[p]) continue;

            const slash = p.lastIndexOf("/");
            const name = p.slice(slash + 1) || p;
            const dir = slash > 0 ? p.slice(0, slash) : "/";

            let s = 1000 - i;
            let hh = [];
            if (terms.length > 0) {
                const m = scoreText(name, terms, false);
                if (m) {
                    s = m.s * 1.5;
                    hh = m.hits;
                } else {
                    const lp = p.toLowerCase();
                    let ok = true;
                    for (let t = 0; t < terms.length; t++) if (lp.indexOf(terms[t]) < 0) { ok = false; break; }
                    if (!ok) continue;
                    s = 40;
                }
                if (isDir) s += 10;
            }
            seen[p] = true;
            const fmt = fileFormatInfo(name, isDir, p);
            out.push({
                key: "file:" + p,
                section: "Files",
                title: name,
                subtitle: tilde(dir),
                icon: fmt.icon,
                iconFb: fmt.iconFb,
                glyph: fmt.glyph,
                badge: fmt.fmtBadge,
                hits: hh,
                score: s,
                filePath: isDir ? "" : p,
                fileLine: 0,
                copyPath: p,
                copySnippet: name,
                preview: { type: "dsearch", kind: isDir ? "dir" : "file", id: p, path: p, title: name, snippet: "", isDir: isDir },
                actions: buildFileActions(p, dir, isDir, name, null)
            });
            if (terms.length === 0 && out.length >= limit) break;
        }
        if (terms.length > 0) out.sort((a, b) => b.score - a.score);
        return out.slice(0, limit);
    }

    // ---- universal dmenu
    function dmenuItems(terms) {
        const out = [];
        for (let i = 0; i < dmenuLines.length; i++) {
            const line = dmenuLines[i];
            let s = 10000 - i;
            let hits = [];
            if (terms.length > 0) {
                const m = scoreText(line, terms, true);
                if (!m) continue;
                s = m.s;
                hits = m.hits;
            }
            out.push({
                key: "dmenu:" + i + ":" + line,
                section: dmenuPrompt,
                title: line,
                subtitle: "",
                glyph: "󰘳",
                badge: "",
                hits: hits,
                score: s,
                actions: [
                    { label: "Select", run: () => root.finishDmenu(line) },
                    { label: "Copy & Select", run: () => { Quickshell.execDetached(["wl-copy", line]); root.finishDmenu(line); } }
                ]
            });
        }
        if (terms.length > 0) out.sort((a, b) => b.score - a.score);
        return out.slice(0, 250);
    }

    // ---- clipboard
    function loadClipboard() {
        runCapture(["cliphist", "list"], function (t) {
            root.clipLines = t.split("\n").filter(l => l.length > 0).slice(0, 600);
        });
    }

    function deleteClipboardEntry(rawLine) {
        if (!rawLine) return;
        root.clipLines = root.clipLines.filter(l => l !== rawLine);
        root.previewData = ({ kind: "none", key: "" });
        root.runCapture(["sh", "-c", "printf '%s\\n' \"$1\" | cliphist delete", "_", rawLine], function () {
            root.loadClipboard();
        });
    }

    function clearClipboardHistory() {
        root.clipLines = [];
        root.previewData = ({ kind: "none", key: "" });
        root.selected = 0;
        root.runCapture(["sh", "-c", "cliphist wipe; wl-copy --clear; rm -rf \"${XDG_RUNTIME_DIR:-/tmp}/qs-launcher\""], function () {
            root.clipLines = [];
            root.loadClipboard();
        });
    }

    function clipboardItems(terms) {
        const out = [];
        for (let i = 0; i < clipLines.length && out.length < 150; i++) {
            const line = clipLines[i];
            const tab = line.indexOf("\t");
            const id = tab > 0 ? line.slice(0, tab) : "";
            const text = tab > 0 ? line.slice(tab + 1) : line;
            const img = /^\[\[ binary data (.+?) (png|jpe?g|webp|gif|bmp|tiff?) (\d+x\d+) \]\]$/i.exec(text);
            const title = img ? "Image · " + img[2].toUpperCase() + " " + img[3] + " · " + img[1] : text;
            let hits = [];
            if (terms.length > 0) {
                const m = scoreText(title, terms, false);
                if (!m) continue;
                hits = m.hits;
            }
            const decode = "cliphist decode \"$1\" | wl-copy";
            const swatchHex = img ? "" : Helpers.detectColorHex(text);
            const clipUrl = (img || swatchHex) ? "" : Helpers.detectUrl(text);
            const actions = [];
            if (clipUrl) {
                actions.push({ label: "Open URL", run: () => root.openUrl(clipUrl) });
            }
            actions.push(
                { label: "Paste into Previous Window", run: () => root.sh(decode + "; sleep 0.30; wtype -M ctrl v -m ctrl", [id]) },
                { label: "Copy to Clipboard", run: () => root.sh(decode, [id]) }
            );
            actions.push(
                { label: "Delete Entry (Del)", keepOpen: true, run: () => root.deleteClipboardEntry(line) },
                {
                    label: "Clear All History (Ctrl+D)",
                    confirm: true,
                    keepOpen: true,
                    run: () => root.clearClipboardHistory()
                }
            );
            out.push({
                key: "clip:" + id + ":" + i,
                rawLine: line,
                section: "Clipboard History",
                title: title,
                subtitle: swatchHex ? ("Color swatch · " + swatchHex) : (clipUrl ? "Open in browser (↵) · Paste (Ctrl+↵)" : ""),
                glyph: img ? "󰋩" : (clipUrl ? "󰌷" : "󰅌"),
                swatchColor: swatchHex,
                badge: img ? "Image" : (swatchHex ? swatchHex : (clipUrl ? "URL" : "")),
                hits: hits,
                preview: { type: "clip", id: id, image: !!img, meta: img ? img : null, len: text.length },
                actions: actions
            });
        }
        return out;
    }

    // ---- emoji
    function loadEmoji() {
        if (emojiData.length > 0) return;
        runCapture(["cat", Quickshell.shellPath("data/emoji.json")], function (t) {
            try { root.emojiData = JSON.parse(t); } catch (e) { console.warn("launcher: emoji.json:", e); }
        });
    }

    function emojiItems(terms) {
        const out = [];
        const mk = (e, s) => ({
            key: "emoji:" + e[0], section: e[3], title: e[1], subtitle: e[3], glyph: e[0], isEmoji: true, badge: "", hits: [], score: s,
            actions: [{ label: "Insert into Previous App", run: () => { root.bumpEmoji(e[0]); root.pasteIntoPreviousApp(e[0]); } },
                      { label: "Copy Emoji Only", run: () => { root.bumpEmoji(e[0]); Quickshell.execDetached(["wl-copy", e[0]]); } }]
        });
        if (terms.length === 0) {
            const byGlyph = {};
            for (let i = 0; i < emojiData.length; i++) byGlyph[emojiData[i][0]] = emojiData[i];
            for (let i = 0; i < store.emoji.length; i++) {
                const e = byGlyph[store.emoji[i]];
                if (e) out.push(mk(e, 0));
            }
            for (let i = 0; i < emojiData.length; i++) out.push(mk(emojiData[i], 0));
            return out;
        }
        for (let i = 0; i < emojiData.length; i++) {
            const e = emojiData[i];
            const m = scoreText(e[1], terms, false);
            let s;
            if (m) s = m.s;
            else {
                const hay = (e[2] + " " + e[3]).toLowerCase();
                let ok = true;
                for (let t = 0; t < terms.length; t++) if (hay.indexOf(terms[t]) < 0) { ok = false; break; }
                if (!ok) continue;
                s = 120;
            }
            const rec = store.emoji.indexOf(e[0]);
            if (rec >= 0) s += 60 - rec;
            out.push(mk(e, s));
        }
        out.sort((a, b) => b.score - a.score);
        return out.slice(0, 300);
    }

    // ---- wallpapers
    function loadWallpapers() {
        wallpaperLoading = true;
        const script = Quickshell.shellPath("scripts/list_wallpapers.py");
        const dir = Config.expandHome(Config.wallpaperDir || "~/Pictures/Wallpapers");
        runCapture(["python3", script, dir], function (raw) {
            root.wallpaperLoading = false;
            try {
                const parsed = JSON.parse(raw);
                root.activeWallpaperPath = String(parsed.active || "");
                root.wallpaperData = Array.isArray(parsed.items) ? parsed.items : [];
                if (root.mode === "wallpapers" && root.query.trim().length === 0 && root.activeWallpaperPath.length > 0) {
                    for (let i = 0; i < root.wallpaperData.length; i++) {
                        if (root.wallpaperData[i].path === root.activeWallpaperPath) {
                            root.selected = i;
                            break;
                        }
                    }
                }
            } catch (e) {
                root.wallpaperData = [];
            }
        });
    }

    function applyRandomWallpaper(closeAfter) {
        const list = (mode === "wallpapers" && results.length > 0) ? results : wallpaperData;
        if (list.length > 0) {
            const idx = Math.floor(Math.random() * list.length);
            const target = list[idx];
            const path = target.wallPath || target.path;
            if (mode === "wallpapers") root.selected = idx;
            root.activeWallpaperPath = path;
            Theme.applyWallpaper(path, root.wallpaperTargetMonitor);
            if (closeAfter) dismiss();
            return;
        }
        const script = Quickshell.shellPath("scripts/list_wallpapers.py");
        const dir = Config.expandHome(Config.wallpaperDir || "~/Pictures/Wallpapers");
        runCapture(["python3", script, dir, "random"], function (raw) {
            const p = String(raw || "").trim();
            if (p.length > 0) {
                root.activeWallpaperPath = p;
                Theme.applyWallpaper(p, root.wallpaperTargetMonitor);
            }
        });
    }

    function wallpaperItems(terms) {
        const out = [];
        const screens = Quickshell.screens || [];
        const ssMins = Number(Config.wallpaperSlideshowMinutes) || 0;
        const ssLabel = ssMins > 0
            ? ("Slideshow: Every " + (ssMins >= 60 ? (Math.round(ssMins / 60) + "h") : (ssMins + "m")))
            : "Slideshow: Off";
        for (let i = 0; i < wallpaperData.length; i++) {
            const w = wallpaperData[i];
            if (terms.length > 0) {
                const hay = String(w.name || "").toLowerCase();
                let ok = true;
                for (let t = 0; t < terms.length; t++) {
                    if (hay.indexOf(terms[t]) < 0) { ok = false; break; }
                }
                if (!ok) continue;
            }
            const wpPath = w.path;
            const curTarget = root.wallpaperTargetMonitor || "";
            const actions = [
                {
                    label: curTarget ? ("Apply (" + curTarget + ")") : "Apply (All Monitors)",
                    keepOpen: true,
                    run: () => {
                        if (!root.wallpaperTargetMonitor) root.activeWallpaperPath = wpPath;
                        Theme.applyWallpaper(wpPath, root.wallpaperTargetMonitor);
                    }
                },
                {
                    label: "Apply & Close",
                    run: () => {
                        if (!root.wallpaperTargetMonitor) root.activeWallpaperPath = wpPath;
                        Theme.applyWallpaper(wpPath, root.wallpaperTargetMonitor);
                    }
                },
                {
                    label: (curTarget === "" ? "● " : "") + "Target: All Monitors",
                    keepOpen: true,
                    run: () => {
                        root.wallpaperTargetMonitor = "";
                        root.activeWallpaperPath = wpPath;
                        Theme.applyWallpaper(wpPath, "");
                        Notify.status("Wallpaper target: All monitors");
                    }
                }
            ];
            for (let s = 0; s < screens.length; s++) {
                const monName = String(screens[s] && screens[s].name || "");
                if (!monName) continue;
                actions.push({
                    label: (curTarget === monName ? "● " : "") + "Target: " + monName,
                    keepOpen: true,
                    run: () => {
                        root.wallpaperTargetMonitor = monName;
                        Theme.applyWallpaper(wpPath, monName);
                        Notify.status("Applied to monitor " + monName);
                    }
                });
            }
            actions.push({
                label: ssLabel,
                keepOpen: true,
                run: () => {
                    const steps = [0, 15, 30, 60, 180];
                    const cur = Number(Config.wallpaperSlideshowMinutes) || 0;
                    const idx = steps.indexOf(cur);
                    const next = steps[(idx + 1) % steps.length];
                    Config.set("wallpaperSlideshowMinutes", next);
                    root.providerRevision++;
                    Notify.status(next > 0 ? ("Wallpaper slideshow: every " + (next >= 60 ? (next / 60 + "h") : (next + "m"))) : "Wallpaper slideshow: Off");
                }
            });
            actions.push({
                label: "Copy Path",
                keepOpen: true,
                run: () => { Quickshell.execDetached(["wl-copy", wpPath]); Notify.status("Copied wallpaper path"); }
            });
            out.push({
                key: "wall:" + wpPath,
                section: "Wallpapers",
                title: w.name,
                subtitle: tilde(wpPath),
                glyph: "󰸉",
                isWallpaper: true,
                wallPath: wpPath,
                thumbPath: String(w.thumb || wpPath),
                isActive: root.activeWallpaperPath.length > 0 && wpPath === root.activeWallpaperPath,
                copyPath: wpPath,
                actions: actions
            });
        }
        return out;
    }

    // ------------------------------------------------------------------ root search
    function rootItems(q, terms) {
        if (q.charAt(0) === "!") return bangItems(q);
        if (q.charAt(0) === ">") return runItem(q);
        if (q.charAt(0) === "=") { const c = calcItem(q); return c ? [c] : []; }

        const pinned = [];
        const calc = calcItem(q); if (calc) pinned.push(calc);
        const unit = unitItem(q); if (unit) pinned.push(unit);
        const url = urlItem(q); if (url) pinned.push(url);

        const apps = appItems(terms, false);
        if (terms.length === 0) {
            const out = pinned.slice();
            const pinKeys = Array.isArray(store.pinned) ? store.pinned : [];
            const pinnedAppSet = {};
            if (pinKeys.length > 0) {
                const appByKey = {};
                for (let i = 0; i < apps.length; i++) appByKey[apps[i].key] = apps[i];
                const cmdByKey = {};
                for (let i = 0; i < sysCommands.length; i++) cmdByKey["cmd:" + sysCommands[i].id] = sysCommands[i];
                for (let i = 0; i < pinKeys.length; i++) {
                    const k = pinKeys[i];
                    if (appByKey[k]) {
                        const copy = Object.assign({}, appByKey[k], { section: "Pinned", pinned: true });
                        out.push(copy);
                        pinnedAppSet[k] = true;
                    } else if (cmdByKey[k]) {
                        const entry = buildCommandEntry(cmdByKey[k], 1000, []);
                        entry.section = "Pinned";
                        entry.pinned = true;
                        out.push(entry);
                    }
                }
            }
            let fr = 0;
            for (let i = 0; i < apps.length; i++) {
                const a = apps[i];
                if (pinnedAppSet[a.key]) continue;
                if (a.boost > 0 && fr < 6) { a.section = "Frequently Used"; fr++; }
                out.push(a);
            }
            return out;
        }

        const topApps = apps.slice(0, 6);
        const cmds = commandItems(terms, 4);
        // Include dsearch fast lexical/BM25 matches in All mode.
        const files = q.length >= 2 ? fileItemsFromCache(terms, 24) : [];

        // In All mode, application and command matches always precede files.
        // Explicit file intent is handled by Files mode (the / prefix).
        let out = pinned.slice();
        out = out.concat(topApps, cmds, files);
        if (!url) out = out.concat(webItems(q));
        return out;
    }

    function computeResults() {
        const _rev = root.providerRevision;
        if (!root.visible) return [];
        const q = query.trim();
        const terms = q.toLowerCase().split(/\s+/).filter(t => t.length > 0);
        if (mode === "dmenu") return dmenuItems(terms);
        if (mode === "hidden") return appItems(terms, true);
        if (mode === "clipboard") return clipboardItems(terms);
        if (mode === "files") return fileItemsFromCache(terms, 80);
        if (mode === "emoji") return emojiItems(terms);
        if (mode === "wallpapers") return wallpaperItems(terms);
        if (mode === "widgets" || mode === "widgetdata") return [];
        return rootItems(q, terms);
    }

    readonly property var results: computeResults()
    readonly property var current: results.length > 0 ? results[Math.max(0, Math.min(selected, results.length - 1))] : null
    readonly property bool grid: mode === "emoji"
    readonly property bool wallpaperGrid: mode === "wallpapers"
    readonly property bool widgetsMode: mode === "widgets"
    readonly property bool widgetDataMode: mode === "widgetdata"
    readonly property bool showPreview: !wallpaperGrid && !widgetsMode && !widgetDataMode && (root.isRagBangActive() || ((mode === "clipboard" || mode === "files") || (mode === "all" && current !== null && current.preview !== undefined))) && results.length > 0

    onResultsChanged: {
        if (selected >= results.length) selected = Math.max(0, results.length - 1);
        Qt.callLater(ensureVisible);
    }
    onCurrentChanged: previewDebounce.restart()

    function ensureVisible() {
        if (wallpaperGrid) wallGridView.ensureVisible(selected);
        else if (grid) gridView.positionViewAtIndex(selected, GridView.Contain);
        else if (selected === 0) listView.positionViewAtBeginning();
        else listView.positionViewAtIndex(selected, ListView.Contain);
    }

    onSelectedChanged: ensureVisible()

    function emptyText() {
        if (mode === "dmenu") return "No matching options";
        if (mode === "hidden") return "No hidden apps";
        if (mode === "clipboard") return "No clipboard history yet.\nEnable the cliphist watcher: wl-paste --type text --watch cliphist store";
        if (mode === "files") return fileIndexing ? "Indexing files, vectors & FTS5…" : "No matching files, images, or contents";
        if (mode === "emoji") return emojiData.length === 0 ? "Loading emoji…" : "No emoji found";
        if (mode === "wallpapers") return wallpaperLoading ? "Scanning wallpapers…" : "No matching wallpapers in " + tilde(Config.wallpaperDir || "~/Pictures/Wallpapers");
        return "No results";
    }

    // ------------------------------------------------------------------ actions
    function runAction(item, action) {
        if (!item || !action) return;
        const ck = item.key + "|" + action.label;
        if (action.confirm && confirmKey !== ck) {
            confirmKey = ck;
            confirmTimer.restart();
            return;
        }
        confirmKey = "";
        action.run();
        if (!action.keepOpen) dismiss();
    }

    function confirmPendingAction() {
        if (!confirmKey) return;
        const split = confirmKey.indexOf("|");
        const itemKey = split >= 0 ? confirmKey.slice(0, split) : confirmKey;
        const actionLabel = split >= 0 ? confirmKey.slice(split + 1) : "";
        if (actionLabel.indexOf("Clear All History") === 0) {
            confirmKey = "";
            if (confirmTimer.running) confirmTimer.stop();
            clearClipboardHistory();
            return;
        }
        let item = null;
        for (let i = 0; i < results.length; i++) if (results[i].key === itemKey) { item = results[i]; break; }
        if (!item) { confirmKey = ""; return; }
        const actions = item.actions || [];
        for (let i = 0; i < actions.length; i++) {
            if (actions[i].label !== actionLabel) continue;
            const action = actions[i];
            confirmKey = "";
            if (confirmTimer.running) confirmTimer.stop();
            action.run();
            if (!action.keepOpen) dismiss();
            return;
        }
        confirmKey = "";
    }

    function move(delta) {
        if (actionsOpen) {
            const n = current ? current.actions.length : 0;
            if (n > 0) actionIndex = (actionIndex + delta + n) % n;
            return;
        }
        const n = results.length;
        if (n === 0) return;
        if (grid || wallpaperGrid) selected = Math.max(0, Math.min(n - 1, selected + delta));
        else selected = (selected + delta + n) % n;
    }

    function handleKey(ev) {
        const ctrl = (ev.modifiers & Qt.ControlModifier) !== 0;
        const alt = (ev.modifiers & Qt.AltModifier) !== 0;
        const shift = (ev.modifiers & Qt.ShiftModifier) !== 0;
        ev.accepted = true;
        if (confirmKey.length > 0) {
            if (ev.key === Qt.Key_Return || ev.key === Qt.Key_Enter || ev.key === Qt.Key_Y) confirmPendingAction();
            else if (ev.key === Qt.Key_Escape || ev.key === Qt.Key_N) confirmKey = "";
            return;
        }
        // Dedicated keyboard-first bindings for integrated Wallpaper mode
        if (wallpaperGrid && !actionsOpen) {
            if (ctrl && ev.key === Qt.Key_T) {
                Theme.toggleMode();
                return;
            }
            if (ctrl && ev.key === Qt.Key_F) {
                wallpaperSearchActive = true;
                return;
            }
            if (!wallpaperSearchActive) {
                if (ev.key === Qt.Key_Slash) {
                    wallpaperSearchActive = true;
                    return;
                }
                if (ev.key === Qt.Key_Q) {
                    dismiss();
                    return;
                }
                if (ev.key === Qt.Key_H) { move(-1); return; }
                if (ev.key === Qt.Key_L) { move(1); return; }
                if (ev.key === Qt.Key_J) { move(wallGridCols); return; }
                if (ev.key === Qt.Key_K) { move(-wallGridCols); return; }
                if (ev.key === Qt.Key_R && !ctrl && !alt) { applyRandomWallpaper(false); return; }
                if (ev.key === Qt.Key_Space && current) {
                    runAction(current, current.actions[shift ? 1 : 0]);
                    return;
                }
            } else {
                if (ev.key === Qt.Key_Escape) {
                    if (searchInput.text.length > 0) searchInput.text = "";
                    wallpaperSearchActive = false;
                    return;
                }
                if (ev.key === Qt.Key_Down && searchInput.text.length === 0) {
                    wallpaperSearchActive = false;
                    move(wallGridCols);
                    return;
                }
            }
            if (ev.key === Qt.Key_Return || ev.key === Qt.Key_Enter) {
                if (current) {
                    wallpaperSearchActive = false;
                    runAction(current, current.actions[shift ? 1 : 0]);
                }
                return;
            }
            if (ev.key === Qt.Key_Down) { move(wallGridCols); return; }
            if (ev.key === Qt.Key_Up) { move(-wallGridCols); return; }
            if (ev.key === Qt.Key_Left && (!wallpaperSearchActive || searchInput.text.length === 0)) { move(-1); return; }
            if (ev.key === Qt.Key_Right && (!wallpaperSearchActive || searchInput.text.length === 0)) { move(1); return; }
            if (ev.key === Qt.Key_Home && !wallpaperSearchActive) { selected = 0; return; }
            if (ev.key === Qt.Key_End && !wallpaperSearchActive && results.length > 0) { selected = results.length - 1; return; }
            if (ev.key === Qt.Key_PageDown) { move(wallGridCols * 2); return; }
            if (ev.key === Qt.Key_PageUp) { move(-wallGridCols * 2); return; }
        }
        switch (ev.key) {
        case Qt.Key_Delete:
            if (!actionsOpen && mode === "clipboard" && current && current.rawLine) {
                deleteClipboardEntry(current.rawLine);
                return;
            }
            break;
        case Qt.Key_D:
            if (ctrl && mode === "clipboard" && clipLines.length > 0) {
                actionsOpen = false;
                runAction(current || { key: "clip:all" }, {
                    label: "Clear All History (Ctrl+D)",
                    confirm: true,
                    keepOpen: true,
                    run: () => root.clearClipboardHistory()
                });
                return;
            }
            break;
        case Qt.Key_Comma:
            if (ctrl && mode !== "dmenu") {
                dismiss();
                Quickshell.execDetached(["quickshell", "ipc", "call", "settings", "openSection", "overview"]);
                return;
            }
            break;
        case Qt.Key_Escape:
            if (widgetDataMode && widgetDataCtxOpen) { widgetDataCtxOpen = false; return; }
            if (widgetsMode && widgetsViewLoader.item && widgetsViewLoader.item.ctxOpen) { widgetsViewLoader.item.ctxOpen = false; return; }
            if (widgetsMode && widgetsViewLoader.item && widgetsViewLoader.item.isEditing) { widgetsViewLoader.item.closeEditor(); return; }
            if (actionsOpen) actionsOpen = false; else dismiss();
            return;
        case Qt.Key_Return:
        case Qt.Key_Enter:
            if (current) {
                if (actionsOpen) {
                    const a = current.actions[actionIndex];
                    actionsOpen = false;
                    runAction(current, a);
                } else {
                    const idx = ctrl ? 1 : (alt ? 2 : 0);
                    runAction(current, current.actions[idx] || current.actions[0]);
                }
            }
            return;
        case Qt.Key_Down:
            move(grid ? gridCols : 1);
            return;
        case Qt.Key_Up:
            move(grid ? -gridCols : -1);
            return;
        case Qt.Key_PageDown: move(8); return;
        case Qt.Key_PageUp: move(-8); return;
        case Qt.Key_Left: if (grid && !actionsOpen) { move(-1); return; } break;
        case Qt.Key_Right: if (grid && !actionsOpen) { move(1); return; } break;
        case Qt.Key_Tab: cycleMode(1); return;
        case Qt.Key_Backtab: cycleMode(-1); return;
        case Qt.Key_E:
            if (ctrl && current) {
                const targetPath = current.filePath || (current.preview && current.preview.path) || "";
                if (targetPath && targetPath.charAt(0) === "/") {
                    actionsOpen = false;
                    openInNeovim(targetPath, current.fileLine || 0);
                    dismiss();
                    return;
                }
            }
            break;
        case Qt.Key_C:
            if (ctrl && searchInput.selectedText.length === 0 && current) {
                const pathToCopy = current.copyPath || current.filePath || (current.preview && current.preview.path) || current.title || "";
                if (pathToCopy) {
                    Quickshell.execDetached(["wl-copy", String(pathToCopy)]);
                    Notify.status("Copied path: " + String(pathToCopy).slice(0, 60));
                    return;
                }
            }
            break;
        case Qt.Key_Y:
            if (ctrl && current) {
                const snippetToCopy = current.copySnippet || current.subtitle || current.title || "";
                if (snippetToCopy) {
                    Quickshell.execDetached(["wl-copy", String(snippetToCopy)]);
                    Notify.status("Copied snippet");
                    return;
                }
            }
            break;
        case Qt.Key_O:
            if (ctrl && current && current.preview) {
                const imgPath = current.preview.path || current.filePath || "";
                if (imgPath && !current.preview.isDir && isImageName(imgPath)) {
                    actionsOpen = false;
                    ocrImageFile(imgPath);
                    dismiss();
                    return;
                }
            }
            break;
        case Qt.Key_B:
        case Qt.Key_K:
            if (ctrl) { actionsOpen = !actionsOpen; actionIndex = 0; return; }
            break;
        case Qt.Key_N: if (ctrl) { move(1); return; } break;
        case Qt.Key_P:
            if (ctrl) {
                if (mode === "all" && !actionsOpen && current && current.key && (current.key.indexOf("app:") === 0 || current.key.indexOf("cmd:") === 0)) {
                    togglePinned(current.key);
                    return;
                }
                move(-1);
                return;
            }
            break;
        case Qt.Key_1: case Qt.Key_2: case Qt.Key_3: case Qt.Key_4: case Qt.Key_5: case Qt.Key_6: case Qt.Key_7:
            if (alt && mode !== "dmenu" && (ev.key - Qt.Key_1) < modeOrder.length) {
                setMode(modeOrder[ev.key - Qt.Key_1]);
                return;
            }
            break;
        case Qt.Key_Backspace:
            if (searchInput.text.length === 0 && mode !== "all" && mode !== "dmenu") { setMode("all"); return; }
            break;
        }
        ev.accepted = false;
    }

    function isRichDocName(p) { return Helpers.isRichDocName(p); }

    function loadRichDocPreview(path, pageNum, itKey, fallbackSnippet, extraMeta, setFn) {
        const scriptPath = Quickshell.shellPath("scripts/doc_preview.py");
        const pg = Math.max(1, Number(pageNum) || 1);
        runCapture(["python3", scriptPath, "file", String(path), "--page", String(pg), "--scale", "600"], function (raw) {
            try {
                const doc = JSON.parse(raw);
                if (!doc || doc.kind === "missing") return;
                const meta = [
                    ["Kind", String(doc.format || doc.kind || "Document")],
                    ["Size", String(doc.sizeText || "—")]
                ];
                if (doc.pageCount > 0) {
                    const unit = (doc.format === "PPTX" || doc.format === "ODP") ? "Slides"
                        : ((doc.format === "XLSX" || doc.format === "ODS") ? "Sheets" : "Pages");
                    meta.push([unit, String(doc.pageCount)]);
                }
                if (doc.mtime > 0) {
                    meta.push(["Modified", new Date(Number(doc.mtime) * 1000).toLocaleString()]);
                }
                if (Array.isArray(extraMeta)) {
                    for (let i = 0; i < extraMeta.length; i++) meta.push(extraMeta[i]);
                }
                meta.push(["Path", tilde(String(path))]);

                const body = String(doc.excerpt || fallbackSnippet || "");
                if (doc.thumbPath && doc.thumbPath.length > 0) {
                    setFn({
                        kind: "image",
                        isPage: doc.kind === "pdf",
                        key: itKey,
                        source: "file://" + doc.thumbPath,
                        ocrText: body,
                        meta: meta
                    });
                } else if (body.length > 0) {
                    setFn({
                        kind: "text",
                        key: itKey,
                        text: body,
                        meta: meta
                    });
                } else {
                    setFn({ kind: "info", key: itKey, meta: meta });
                }
            } catch (e) {}
        });
    }

    // ------------------------------------------------------------------ richer preview
    function loadPreview() {
        const it = current;
        if (!showPreview || !it || !it.preview) return;
        if (previewData.key === it.key) return;
        const pv = it.preview;
        const my = ++previewSeq;
        const set = (d) => { if (my === root.previewSeq) root.previewData = d; };

        if (pv.kind === "rag") {
            set({
                kind: "rag",
                key: it.key,
                status: pv.status || dsearch.ragStatus,
                answer: pv.answer !== undefined ? pv.answer : dsearch.ragAnswer,
                sources: Array.isArray(pv.sources) ? pv.sources : dsearch.ragSources,
                error: pv.error || dsearch.ragError
            });
        } else if (pv.type === "dsearch") {
            if (pv.kind === "calendar") {
                set({
                    kind: "text",
                    key: it.key,
                    text: String(pv.title || "") + "\n\n" + String(pv.snippet || pv.path || ""),
                    meta: [["Kind", "Calendar Event"], ["When", String(pv.path || "")]]
                });
                return;
            }
            const immediateMeta = [
                ["Kind", String(pv.kind || "file")],
                ["Path", tilde(String(pv.path || pv.id || ""))]
            ];
            const pvPath = String(pv.path || "");
            if (!pv.isDir && isImageName(pvPath)) {
                set({ kind: "image", key: it.key, source: "file://" + pvPath, ocrText: String(pv.snippet || ""), meta: immediateMeta });
            } else if (!pv.isDir && isRichDocName(pvPath)) {
                set({ kind: "text", key: it.key, text: String(pv.snippet || "Rendering document preview…"), meta: immediateMeta });
                loadRichDocPreview(pvPath, pv.page || 1, it.key, String(pv.snippet || ""), pv.page ? [["Match", "Page " + pv.page]] : [], set);
                return;
            } else {
                set({ kind: "text", key: it.key, text: String(pv.snippet || "Loading preview…"), meta: immediateMeta });
            }
            dsearch.fetchPreview(pv, function (data) {
                if (!data) return;
                const resolvedPath = String(data.path || data.url || pv.path || "");
                if (!data.isDir && isRichDocName(resolvedPath)) {
                    loadRichDocPreview(resolvedPath, pv.page || 1, it.key, String(data.excerpt || pv.snippet || ""), [], set);
                    return;
                }
                const meta = [["Kind", String(data.kind || pv.kind || "file")]];
                if (data.size) meta.push(["Size", humanSize(Number(data.size))]);
                if (data.mtime || data.updated_at) {
                    meta.push(["Updated", new Date(Number(data.mtime || data.updated_at) * 1000).toLocaleString()]);
                }
                if (data.site_name) meta.push(["Site", String(data.site_name)]);
                if (data.author) meta.push(["Author", String(data.author)]);
                meta.push(["Path", tilde(resolvedPath)]);

                const ocrCombined = [data.caption_text ? ("[Caption] " + data.caption_text) : "", data.ocr_text || ""].filter(s => s.length > 0).join("\n\n");
                if (!data.isDir && isImageName(resolvedPath)) {
                    set({ kind: "image", key: it.key, source: "file://" + resolvedPath, ocrText: ocrCombined || String(pv.snippet || ""), meta: meta });
                } else {
                    const body = String(data.excerpt || ocrCombined || pv.snippet || "");
                    set({ kind: body.length > 0 ? "text" : "info", key: it.key, text: body, meta: meta });
                }
            });
        } else if (pv.type === "clip") {
            if (pv.image) {
                const m = pv.meta;
                runCapture(["sh", "-c",
                    "d=\"${XDG_RUNTIME_DIR:-/tmp}/qs-launcher\"; mkdir -p \"$d\"; f=\"$d/clip-$1.img\"; [ -f \"$f\" ] || cliphist decode \"$1\" > \"$f\"; echo \"$f\"",
                    "_", pv.id], function (t) {
                    set({ kind: "image", key: it.key, source: "file://" + t.trim(),
                          meta: [["Type", "Image"], ["Format", m[2].toUpperCase()], ["Dimensions", m[3]], ["Size", m[1]]] });
                });
            } else {
                runCapture(["sh", "-c", "cliphist decode \"$1\" | head -c 8000", "_", pv.id], function (t) {
                    set({ kind: "text", key: it.key, text: t,
                          meta: [["Type", "Text"], ["Characters", String(pv.len)], ["Lines", String(t.split("\n").length)]] });
                });
            }
        }
    }

    // ------------------------------------------------------------------ UI
    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.42)
        opacity: root.open ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 140 } }
        MouseArea { anchors.fill: parent; onClicked: root.dismiss() }
    }

    // Constant 760x520 sharp-cornered frame across all modes
    Rectangle {
        id: card
        width: 760
        height: 520
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.round(parent.height * 0.14)
        radius: 0
        color: Theme.surface
        border.width: 1
        border.color: Theme.outline_variant
        clip: true

        opacity: root.open ? 1 : 0
        scale: root.open ? 1 : 0.98
        transformOrigin: Item.Top
        Behavior on opacity { NumberAnimation { duration: 130 } }
        Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }

        MouseArea { anchors.fill: parent }

        ColumnLayout {
            anchors.fill: parent
            spacing: 0

            // ---- search row
            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: 54

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 16
                    anchors.rightMargin: 16
                    spacing: 12

                    Text {
                        text: root.mode === "dmenu" ? "󰘳"
                            : (root.mode === "wallpapers" ? "󰸉"
                            : (root.mode === "widgets" ? "󰕮"
                            : (root.mode === "widgetdata" ? "󰆼"
                            : (root.mode === "settings" ? "󰒓"
                            : (root.query.charAt(0) === "!"
                                ? (root.currentBangType() === "dsearch-rag" ? "󰚩"
                                : (root.currentBangType() === "dsearch-filter" ? "󰍉"
                                : ((["cmd", "command", "sh", "shell"].indexOf(root.currentBangType()) >= 0) ? "󰆍" : "󰖟")))
                                : "󰍉")))))
                        font.family: Theme.fontFamily
                        font.pixelSize: 19
                        color: Theme.primary
                    }

                    TextInput {
                        id: searchInput
                        Layout.fillWidth: true
                        readOnly: root.wallpaperGrid && !root.wallpaperSearchActive
                        color: Theme.on_surface
                        selectionColor: Theme.primary
                        selectedTextColor: Theme.on_primary
                        font.family: Theme.fontFamily
                        font.pixelSize: 16
                        clip: true

                        MouseArea {
                            anchors.fill: parent
                            visible: root.wallpaperGrid && !root.wallpaperSearchActive
                            cursorShape: Qt.IBeamCursor
                            onClicked: {
                                root.wallpaperSearchActive = true;
                                searchInput.forceActiveFocus();
                            }
                        }

                        onTextChanged: {
                            if (root.mode === "all" && text.length === 1 && root.sigils[text] !== undefined) {
                                const m = root.sigils[text];
                                text = "";
                                root.setMode(m);
                                return;
                            }
                            root.query = text;
                            root.selected = 0;
                            root.actionsOpen = false;
                            root.dispatchDsearchForQuery(text);
                        }
                        Keys.onPressed: (ev) => root.handleKey(ev)

                        Text {
                            visible: searchInput.text.length === 0
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.mode === "dmenu" ? root.dmenuPrompt : root.modeMeta[root.mode].hint
                            color: Theme.on_surface_variant
                            font: searchInput.font
                            elide: Text.ElideRight
                            width: parent.width
                        }
                    }

                    Rectangle {
                        visible: searchInput.text.length > 0
                        Layout.preferredWidth: 22
                        Layout.preferredHeight: 22
                        radius: 0
                        color: clearMouse.containsMouse ? Theme.alpha(Theme.foreground, 0.14) : Theme.surface_variant
                        border.width: 1
                        border.color: Theme.outline_variant
                        Text { anchors.centerIn: parent; text: "✕"; font.pixelSize: 10; color: Theme.on_surface_variant }
                        MouseArea {
                            id: clearMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: { searchInput.text = ""; searchInput.forceActiveFocus(); }
                        }
                    }
                }
            }

            Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: Theme.outline_variant }

            // ---- body
            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 0

                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    ListView {
                        id: listView
                        anchors.fill: parent
                        anchors.margins: 6
                        visible: !root.grid && !root.wallpaperGrid && !root.widgetsMode && !root.widgetDataMode && root.results.length > 0
                        clip: true
                        model: root.results
                        boundsBehavior: Flickable.StopAtBounds
                        reuseItems: false

                        delegate: ResultDelegate {
                            width: listView.width
                            selectedIndex: root.selected
                            showSectionHeader: index === 0 || root.results[index - 1].section !== modelData.section
                            highlightFn: root.highlight
                            iconSrcFn: root.iconSrc
                            onHovered: (rowIndex) => root.selected = rowIndex
                            onActivated: (item) => root.runAction(item, item.actions[0])
                            onContextRequested: (rowIndex) => {
                                root.selected = rowIndex;
                                root.actionsOpen = true;
                                root.actionIndex = 0;
                            }
                        }
                    }

                    GridView {
                        id: gridView
                        anchors.fill: parent
                        anchors.margins: 8
                        visible: root.grid && !root.wallpaperGrid && root.results.length > 0
                        clip: true
                        model: root.results
                        boundsBehavior: Flickable.StopAtBounds
                        cellWidth: Math.floor(width / Math.max(1, Math.floor(width / 54)))
                        cellHeight: 52
                        onWidthChanged: root.gridCols = Math.max(1, Math.floor(width / 54))

                        delegate: Item {
                            id: cell
                            required property var modelData
                            required property int index
                            width: gridView.cellWidth
                            height: gridView.cellHeight

                            Rectangle {
                                anchors.fill: parent
                                anchors.margins: 2
                                radius: 0
                                color: index === root.selected ? Theme.alpha(Theme.primary, 0.20) : "transparent"
                                border.width: index === root.selected ? 1 : 0
                                border.color: Theme.alpha(Theme.primary, 0.6)
                                Text {
                                    anchors.centerIn: parent
                                    text: cell.modelData.glyph
                                    font.pixelSize: 26
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                                    onPositionChanged: root.selected = cell.index
                                    onClicked: (m) => {
                                        root.selected = cell.index;
                                        if (m.button === Qt.RightButton) {
                                            root.actionsOpen = true;
                                            root.actionIndex = 0;
                                        } else {
                                            root.runAction(cell.modelData, cell.modelData.actions[0]);
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // ---- Integrated Wallpaper Picker Grid (extracted to WallpaperPickerView.qml)
                    WallpaperPickerView {
                        id: wallGridView
                        anchors.fill: parent
                        anchors.margins: 8
                        visible: root.wallpaperGrid && root.results.length > 0
                        items: root.wallpaperGrid ? root.results : []
                        selectedIndex: root.selected
                        onWidthChanged: root.wallGridCols = cols
                        onItemHovered: (idx) => { root.selected = idx; }
                        onItemActivated: (item, actIdx) => {
                            if (item && item.actions && item.actions[actIdx]) {
                                root.runAction(item, item.actions[actIdx]);
                            }
                        }
                        onItemContextRequested: (idx) => {
                            root.selected = idx;
                            root.actionsOpen = true;
                            root.actionIndex = 0;
                        }
                    }

                    // ---- Integrated Desktop Widgets View (same 760x520 Launcher frame; lazy-loaded)
                    Loader {
                        id: widgetsViewLoader
                        anchors.fill: parent
                        active: root.widgetsMode
                        visible: root.widgetsMode
                        sourceComponent: WidgetsView {
                            anchors.fill: parent
                            searchQuery: root.widgetsMode ? root.query : ""
                        }
                    }

                    // ---- Integrated Agnostic Widget Data Inspector View (lazy-loaded)
                    Item {
                        anchors.fill: parent
                        visible: root.widgetDataMode

                        Flickable {
                            anchors.fill: parent
                            anchors.margins: 12
                            contentWidth: width
                            contentHeight: widgetDataLoader.item ? widgetDataLoader.item.implicitHeight : 0
                            boundsBehavior: Flickable.StopAtBounds
                            clip: true

                            Loader {
                                id: widgetDataLoader
                                width: parent.width
                                active: root.widgetDataMode
                                sourceComponent: WidgetDataView {
                                    width: parent ? parent.width : 0
                                    searchQuery: root.widgetDataMode ? root.query : ""
                                    onContextRequested: (title, actions) => {
                                        root.widgetDataCtxTitle = title;
                                        root.widgetDataCtxActions = actions;
                                        root.widgetDataCtxOpen = true;
                                    }
                                }
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            visible: root.widgetDataCtxOpen
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            z: 98
                            onClicked: root.widgetDataCtxOpen = false
                        }

                        Rectangle {
                            visible: root.widgetDataCtxOpen && root.widgetDataCtxActions.length > 0
                            z: 99
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            anchors.rightMargin: 14
                            anchors.bottomMargin: 10
                            width: 240
                            height: wdCtxCol.implicitHeight + 12
                            radius: 0
                            color: Theme.surface_variant
                            border.width: 1
                            border.color: Theme.outline

                            Column {
                                id: wdCtxCol
                                anchors.fill: parent
                                anchors.margins: 6
                                spacing: 2

                                Text {
                                    visible: root.widgetDataCtxTitle.length > 0
                                    leftPadding: 10
                                    topPadding: 3
                                    bottomPadding: 4
                                    text: root.widgetDataCtxTitle.toUpperCase()
                                    color: Theme.on_surface_variant
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 9
                                    font.bold: true
                                }

                                Repeater {
                                    model: root.widgetDataCtxActions
                                    delegate: Rectangle {
                                        id: wdAct
                                        required property var modelData
                                        width: wdCtxCol.width
                                        height: 30
                                        radius: 0
                                        color: wdActM.containsMouse ? Theme.alpha(Theme.primary, 0.22) : "transparent"
                                        border.width: wdActM.containsMouse ? 1 : 0
                                        border.color: Theme.alpha(Theme.primary, 0.5)
                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            anchors.left: parent.left
                                            anchors.leftMargin: 10
                                            text: wdAct.modelData.label
                                            color: wdAct.modelData.danger ? Theme.error : Theme.on_surface
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.fontSize
                                        }
                                        MouseArea {
                                            id: wdActM
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                const fn = wdAct.modelData.run;
                                                root.widgetDataCtxOpen = false;
                                                if (typeof fn === "function") fn();
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    Text {
                        anchors.centerIn: parent
                        visible: !root.widgetsMode && !root.widgetDataMode && root.results.length === 0
                        horizontalAlignment: Text.AlignHCenter
                        text: root.emptyText()
                        color: Theme.on_surface_variant
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSize
                    }
                }

                // ---- modular preview pane (file/image/OCR/web/streamed RAG SSE)
                PreviewPane {
                    visible: root.showPreview
                    Layout.preferredWidth: 295
                    Layout.fillHeight: true
                    previewData: root.previewData
                    onSourceClicked: (source) => root.openRagSource(source)
                }
            }

            Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: Theme.outline_variant }

            // ---- footer
            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 36
                Layout.leftMargin: 16
                Layout.rightMargin: 16
                spacing: 14

                Text {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: root.widgetDataMode
                          ? "Widget data · right-click for options · Esc Close"
                          : (root.widgetsMode
                          ? "Widgets · right-click for options · Esc Close"
                          : (root.wallpaperGrid
                          ? (root.results.length + " wallpapers · right-click Options · R Random · ^T " + (Theme.isDark ? "Light" : "Dark") + " · / Search")
                          : (root.grid && root.current ? (root.current.glyph + "  " + root.current.title)
                          : (root.results.length + (root.results.length === 1 ? " result" : " results")
                             + (root.fileIndexing ? " · indexing…" : (root.imageIndexing ? " · indexing images…" : ""))))))
                    color: Theme.on_surface_variant
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                }
                Text {
                    visible: root.current !== null
                    text: "↵  " + (root.current ? root.current.actions[0].label : "")
                    color: Theme.on_surface
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                }
                Text {
                    visible: root.current !== null && root.current.actions.length > 1
                    text: "⌃B  Options"
                    color: Theme.on_surface_variant
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                }
                Text {
                    visible: root.mode !== "dmenu"
                    text: "󰆼  Widget Data"
                    color: (root.widgetDataMode || footerWidgetDataM.containsMouse) ? Theme.primary : Theme.on_surface_variant
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    font.bold: root.widgetDataMode
                    MouseArea {
                        id: footerWidgetDataM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (root.widgetDataMode) {
                                root.setMode(root.lastNonWidgetDataMode || "all");
                            } else {
                                root.lastNonWidgetDataMode = root.mode;
                                root.setMode("widgetdata");
                            }
                        }
                    }
                }
                Text {
                    visible: root.mode !== "dmenu"
                    text: "⌃,  Settings"
                    color: footerSettingsM.containsMouse ? Theme.primary : Theme.on_surface_variant
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    MouseArea {
                        id: footerSettingsM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.dismiss();
                            Quickshell.execDetached(["quickshell", "ipc", "call", "settings", "openSection", "overview"]);
                        }
                    }
                }
            }
        }

        // Dismiss backdrop when options menu is open
        MouseArea {
            anchors.fill: parent
            visible: root.actionsOpen && root.current !== null
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            z: 98
            onClicked: root.actionsOpen = false
        }

        // ---- actions panel (Ctrl+B / Ctrl+K / right click)
        Rectangle {
            visible: root.actionsOpen && root.current !== null
            z: 99
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.rightMargin: 14
            anchors.bottomMargin: 44
            width: 280
            height: actionCol.implicitHeight + 12
            radius: 0
            color: Theme.surface_variant
            border.width: 1
            border.color: Theme.outline

            Column {
                id: actionCol
                anchors.fill: parent
                anchors.margins: 6
                spacing: 2

                Repeater {
                    model: root.current ? root.current.actions : []
                    delegate: Rectangle {
                        id: act
                        required property var modelData
                        required property int index
                        width: actionCol.width
                        height: 30
                        radius: 0
                        color: index === root.actionIndex ? Theme.alpha(Theme.primary, 0.22) : "transparent"
                        border.width: index === root.actionIndex ? 1 : 0
                        border.color: Theme.alpha(Theme.primary, 0.5)
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.left: parent.left
                            anchors.leftMargin: 10
                            text: act.modelData.label
                            color: act.modelData.confirm ? Theme.warning : Theme.on_surface
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSize
                        }
                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            onPositionChanged: root.actionIndex = act.index
                            onClicked: { root.actionsOpen = false; root.runAction(root.current, act.modelData); }
                        }
                    }
                }
            }
        }
    }

    Rectangle {
        id: launcherConfirmOverlay
        anchors.fill: parent
        visible: root.open && root.confirmKey.length > 0
        z: 1000
        color: Qt.rgba(0, 0, 0, 0.58)
        opacity: visible ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 130 } }
        MouseArea { anchors.fill: parent; onClicked: root.confirmKey = "" }

        Rectangle {
            anchors.centerIn: parent
            width: 320
            height: confirmColumn.implicitHeight + 34
            color: Theme.surface
            border.width: 1
            border.color: Theme.outline
            scale: launcherConfirmOverlay.visible ? 1 : 0.96
            Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
            MouseArea { anchors.fill: parent }

            ColumnLayout {
                id: confirmColumn
                anchors.fill: parent
                anchors.margins: 18
                spacing: 12
                Text { Layout.alignment: Qt.AlignHCenter; text: "󰀦"; font.family: Theme.fontFamily; font.pixelSize: 28; color: Theme.warning }
                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: "Confirm action?"
                    font.family: Theme.fontFamily; font.pixelSize: Theme.fontSize; font.bold: true; color: Theme.foreground
                }
                Text {
                    Layout.fillWidth: true
                    text: "" + root.confirmKey.slice(root.confirmKey.indexOf("|") + 1)
                    wrapMode: Text.WordWrap; horizontalAlignment: Text.AlignHCenter
                    font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; color: Theme.on_surface_variant
                }
                RowLayout {
                    Layout.alignment: Qt.AlignHCenter
                    spacing: 10
                    Rectangle {
                        Layout.preferredWidth: 100; Layout.preferredHeight: 32
                        color: Theme.surface_variant; border.width: 1; border.color: Theme.outline_variant
                        Text { anchors.centerIn: parent; text: "Cancel"; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; color: Theme.foreground }
                        MouseArea { anchors.fill: parent; onClicked: root.confirmKey = "" }
                    }
                    Rectangle {
                        Layout.preferredWidth: 100; Layout.preferredHeight: 32
                        color: Theme.alpha(Theme.error, 0.18); border.width: 1; border.color: Theme.error
                        Text { anchors.centerIn: parent; text: "Confirm"; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true; color: Theme.error }
                        MouseArea { anchors.fill: parent; onClicked: root.confirmPendingAction() }
                    }
                }
            }
        }
    }
}
