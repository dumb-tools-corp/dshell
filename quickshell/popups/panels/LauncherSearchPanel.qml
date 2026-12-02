import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../.."
import ".."

// Reusable Launcher & dsearch Settings panel composed inside SettingsCenter (General / All Settings)
// so every Launcher directory, file filter, and dsearch engine option is accessible in one place.
ColumnLayout {
    id: root

    property bool active: false
    property string searchQuery: ""

    readonly property string scriptPath: Config.configDir + "/scripts/dsearch_settings.py"
    readonly property string qLower: String(searchQuery || "").trim().toLowerCase()
    readonly property bool filtering: qLower.length > 0

    property bool dsLoaded: false
    property bool dsIncludeHidden: false
    property int dsDefaultLimit: 20
    property int dsScanDepth: 6
    property bool dsEmbeddings: false
    property bool dsImagesOcr: true
    property bool dsImagesCaptions: false
    property bool dsPdfEnabled: true
    property bool dsPauseBattery: true

    readonly property var presetGroups: [
        { id: "all",    label: "All",    exts: [] },
        { id: "docs",   label: "Docs",   exts: ["pdf", "md", "txt", "docx", "doc", "odt", "rtf", "org", "csv", "xlsx", "pptx"] },
        { id: "code",   label: "Code",   exts: ["rs", "py", "ts", "tsx", "js", "jsx", "qml", "lua", "c", "cpp", "h", "go", "sh", "json", "toml", "yaml", "yml", "html", "css"] },
        { id: "images", label: "Images", exts: ["png", "jpg", "jpeg", "webp", "svg", "gif", "bmp", "ico"] },
        { id: "media",  label: "Media",  exts: ["mp4", "mkv", "webm", "mov", "mp3", "flac", "wav", "ogg", "m4a"] }
    ]

    readonly property var commonNoisyExts: [
        "bak", "backup", "fos", "ini", "tmp", "part", "swp", "lock", "log", "cache", "avif", "pyc", "o", "db"
    ]

    spacing: 14

    function matchCard(keywords) {
        if (!filtering) return true;
        return String(keywords || "").toLowerCase().indexOf(qLower) >= 0;
    }

    function arraysEqual(a, b) {
        if (!Array.isArray(a) || !Array.isArray(b) || a.length !== b.length) return false;
        for (let i = 0; i < a.length; i++) if (String(a[i]).toLowerCase() !== String(b[i]).toLowerCase()) return false;
        return true;
    }

    function normalizedList(arr) {
        const out = [];
        const src = Array.isArray(arr) ? arr : [];
        for (let i = 0; i < src.length; i++) {
            const c = String(src[i] || "").trim().toLowerCase().replace(/^\.+/, "");
            if (c && out.indexOf(c) < 0) out.push(c);
        }
        return out;
    }

    function isExcluded(ext) {
        return normalizedList(Config.launcherExcludedExtensions).indexOf(String(ext || "").toLowerCase()) >= 0;
    }

    function toggleExcludedExt(ext) {
        const clean = String(ext || "").trim().toLowerCase().replace(/^\.+/, "");
        if (!clean) return;
        const list = normalizedList(Config.launcherExcludedExtensions);
        const idx = list.indexOf(clean);
        if (idx >= 0) list.splice(idx, 1);
        else list.push(clean);
        Config.set("launcherExcludedExtensions", list);
        setDsearchKey("search.excluded_extensions", JSON.stringify(list));
    }

    function addCustomExcluded() {
        const raw = customExclIn.text.trim();
        if (!raw) return;
        const parts = raw.split(/[\s,;]+/);
        const list = normalizedList(Config.launcherExcludedExtensions);
        for (let i = 0; i < parts.length; i++) {
            const c = parts[i].trim().toLowerCase().replace(/^\.+/, "");
            if (c && list.indexOf(c) < 0) list.push(c);
        }
        Config.set("launcherExcludedExtensions", list);
        setDsearchKey("search.excluded_extensions", JSON.stringify(list));
        customExclIn.text = "";
    }

    function resetFilters() {
        const defExcl = ["bak", "backup", "fos", "tmp", "part", "swp", "lock"];
        Config.set("launcherAllowedExtensions", []);
        Config.set("launcherExcludedExtensions", defExcl);
        setDsearchKey("search.excluded_extensions", JSON.stringify(defExcl));
        Notify.status("Launcher file filters reset to defaults");
    }

    function applyDsearchPayload(raw) {
        try {
            const d = JSON.parse(String(raw || "{}"));
            if (d.error) return;
            root.dsIncludeHidden = !!d.include_hidden;
            root.dsDefaultLimit = Number(d.default_limit) || 20;
            root.dsScanDepth = Number(d.scan_max_depth) || 6;
            root.dsEmbeddings = !!d.embeddings_enabled;
            root.dsImagesOcr = !!d.images_ocr;
            root.dsImagesCaptions = !!d.images_captions;
            root.dsPdfEnabled = !!d.pdf_enabled;
            root.dsPauseBattery = !!d.pause_on_battery;
            root.dsLoaded = true;
        } catch (e) {}
    }

    function refreshDsearch() {
        if (dsProc.running) return;
        dsProc.command = ["python3", root.scriptPath, "get"];
        dsProc.running = true;
    }

    property var _dsSetQueue: []

    function _flushDsearchQueue() {
        if (dsSetProc.running || root._dsSetQueue.length === 0) return;
        const q = root._dsSetQueue.slice();
        const next = q.shift();
        root._dsSetQueue = q;
        dsSetProc.command = ["python3", root.scriptPath, "set", next.key, next.val];
        dsSetProc.running = true;
    }

    function setDsearchKey(dottedKey, val) {
        const k = String(dottedKey);
        const v = String(val);
        // Optimistic local state update so rapid consecutive toggles reflect immediately.
        if (k === "search.include_hidden") root.dsIncludeHidden = !!val;
        else if (k === "indexing.embeddings_enabled") root.dsEmbeddings = !!val;
        else if (k === "indexing.images.ocr") root.dsImagesOcr = !!val;
        else if (k === "indexing.images.captions") root.dsImagesCaptions = !!val;
        else if (k === "indexing.pdf.enabled") root.dsPdfEnabled = !!val;
        else if (k === "resources.pause_on_battery") root.dsPauseBattery = !!val;
        else if (k === "search.default_limit") root.dsDefaultLimit = Number(val) || root.dsDefaultLimit;
        else if (k === "search.scan_max_depth") root.dsScanDepth = Number(val) || root.dsScanDepth;

        // Coalesce duplicate pending keys so the latest user value always wins.
        const q = root._dsSetQueue.filter(item => item.key !== k);
        q.push({ key: k, val: v });
        root._dsSetQueue = q;
        root._flushDsearchQueue();
    }

    onActiveChanged: if (active) refreshDsearch()
    Component.onCompleted: if (active) refreshDsearch()

    Process {
        id: dsProc
        stdout: StdioCollector { onStreamFinished: root.applyDsearchPayload(text) }
    }

    Process {
        id: dsSetProc
        stdout: StdioCollector {
            onStreamFinished: {
                if (root._dsSetQueue.length === 0) root.applyDsearchPayload(text);
            }
        }
        onExited: root._flushDsearchQueue()
    }

    // ---- LAUNCHER QUICK ACTIONS (Apps & Directories live in General Settings) ----
    SettingCard {
        visible: root.matchCard("launcher sync files index images bangs reload reindex dsearch")
        heading: "LAUNCHER & INDEX ACTIONS"
        detail: root.dsLoaded ? "dsearch online" : "dsearch offline"

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Repeater {
                model: [
                    { id: "sync",   glyph: "󰑓", label: "Sync Files" },
                    { id: "images", glyph: "󰋩", label: "Index Images" },
                    { id: "bangs",  glyph: "󰌌", label: "Reload Bangs" },
                    { id: "reset",  glyph: "󰕌", label: "Reset Filters" }
                ]
                delegate: Rectangle {
                    id: lActBtn
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.preferredHeight: 34
                    radius: Config.cornerRadius
                    color: lActM.containsMouse ? Theme.primary : Theme.surface
                    border.width: 1
                    border.color: lActM.containsMouse ? Theme.primary : Theme.outline_variant

                    Row {
                        anchors.centerIn: parent
                        spacing: 6
                        Text { text: lActBtn.modelData.glyph; color: lActM.containsMouse ? Theme.on_primary : Theme.primary; font.family: Theme.fontFamily; font.pixelSize: 13 }
                        Text { text: lActBtn.modelData.label; color: lActM.containsMouse ? Theme.on_primary : Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true }
                    }

                    MouseArea {
                        id: lActM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (lActBtn.modelData.id === "sync") {
                                Quickshell.execDetached(["quickshell", "ipc", "call", "launcher", "reindex"]);
                                Notify.status("Syncing file index…");
                            } else if (lActBtn.modelData.id === "images") {
                                Quickshell.execDetached(["dsearch", "index", "sync-images"]);
                                Notify.status("Indexing images (OCR & vision)…");
                            } else if (lActBtn.modelData.id === "bangs") {
                                Quickshell.execDetached(["quickshell", "ipc", "call", "launcher", "reloadConfig"]);
                                Notify.status("Launcher bangs reloaded");
                            } else if (lActBtn.modelData.id === "reset") {
                                root.resetFilters();
                            }
                        }
                    }
                }
            }
        }
    }

    // ---- VISIBLE & EXCLUDED FILE FILTERS ----
    SettingCard {
        visible: root.matchCard("launcher file filters extensions presets docs code images media exclude hide noisy")
        heading: "FILE FILTERS & EXCLUDED EXTENSIONS"
        detail: root.normalizedList(Config.launcherExcludedExtensions).length + " hidden"

        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Repeater {
                model: root.presetGroups
                delegate: Rectangle {
                    id: grpBtn
                    required property var modelData
                    readonly property bool active: root.arraysEqual(Config.launcherAllowedExtensions, modelData.exts)
                    Layout.fillWidth: true
                    Layout.preferredHeight: 30
                    radius: Config.cornerRadius
                    color: active ? Theme.primary : (grpM.containsMouse ? Theme.surface_variant : Theme.surface)
                    border.width: 1
                    border.color: active ? Theme.primary : Theme.outline_variant

                    Text {
                        anchors.centerIn: parent
                        text: grpBtn.modelData.label
                        color: grpBtn.active ? Theme.on_primary : Theme.foreground
                        font.family: Theme.fontFamily; font.pixelSize: 11; font.bold: grpBtn.active
                    }
                    MouseArea {
                        id: grpM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: Config.set("launcherAllowedExtensions", root.normalizedList(grpBtn.modelData.exts))
                    }
                }
            }
        }

        Divider {}

        Flow {
            Layout.fillWidth: true
            spacing: 6

            Repeater {
                model: {
                    const out = root.commonNoisyExts.slice();
                    const cur = root.normalizedList(Config.launcherExcludedExtensions);
                    for (let i = 0; i < cur.length; i++) {
                        if (out.indexOf(cur[i]) < 0) out.push(cur[i]);
                    }
                    return out;
                }
                delegate: Rectangle {
                    id: extChip
                    required property string modelData
                    readonly property bool hidden: root.isExcluded(modelData)
                    width: extRow.implicitWidth + 16
                    height: 26
                    radius: Config.cornerRadius
                    color: hidden
                        ? Theme.alpha(Theme.error, 0.18)
                        : (extM.containsMouse ? Theme.surface_variant : Theme.surface)
                    border.width: 1
                    border.color: hidden ? Theme.error : Theme.outline_variant

                    Row {
                        id: extRow
                        anchors.centerIn: parent
                        spacing: 5
                        Text {
                            text: extChip.hidden ? "✕" : "+"
                            color: extChip.hidden ? Theme.error : Theme.outline
                            font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true
                        }
                        Text {
                            text: "." + extChip.modelData
                            color: extChip.hidden ? Theme.foreground : Theme.on_surface_variant
                            font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: extChip.hidden
                        }
                    }
                    MouseArea {
                        id: extM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: root.toggleExcludedExt(extChip.modelData)
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 30
                radius: Config.cornerRadius
                color: Theme.background
                border.width: 1
                border.color: customExclIn.activeFocus ? Theme.primary : Theme.outline_variant

                TextInput {
                    id: customExclIn
                    anchors.fill: parent
                    anchors.leftMargin: 9; anchors.rightMargin: 9
                    verticalAlignment: TextInput.AlignVCenter
                    color: Theme.foreground
                    selectionColor: Theme.primary
                    selectedTextColor: Theme.on_primary
                    font.family: Theme.fontFamily; font.pixelSize: 11
                    onAccepted: root.addCustomExcluded()

                    Text {
                        visible: !customExclIn.text
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Add extensions to hide (e.g. sav, dat, map)…"
                        color: Theme.outline
                        font.family: Theme.fontFamily; font.pixelSize: 11
                    }
                }
            }

            Rectangle {
                Layout.preferredWidth: 64
                Layout.preferredHeight: 30
                radius: Config.cornerRadius
                color: addExM.containsMouse ? Theme.primary : Theme.surface
                border.width: 1; border.color: addExM.containsMouse ? Theme.primary : Theme.outline_variant
                Text {
                    anchors.centerIn: parent; text: "Hide"
                    color: addExM.containsMouse ? Theme.on_primary : Theme.foreground
                    font.family: Theme.fontFamily; font.pixelSize: 11; font.bold: true
                }
                MouseArea { id: addExM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.addCustomExcluded() }
            }
        }
    }

    // ---- DSEARCH ENGINE SETTINGS ----
    SettingCard {
        visible: root.matchCard("launcher dsearch search engine hidden dotfiles semantic vector embeddings ocr vision captions pdf battery limit depth")
        heading: "DSEARCH ENGINE & INDEXING"

        SettingToggleRow {
            title: "Include hidden dotfiles"
            subtitle: "Index and show files/folders starting with a dot"
            checked: root.dsIncludeHidden
            onToggled: root.setDsearchKey("search.include_hidden", !root.dsIncludeHidden)
        }
        Divider {}
        SettingToggleRow {
            title: "Semantic vector embeddings"
            subtitle: "Fuse MiniLM text & CLIP image vectors with lexical search"
            checked: root.dsEmbeddings
            onToggled: root.setDsearchKey("indexing.embeddings_enabled", !root.dsEmbeddings)
        }
        Divider {}
        SettingToggleRow {
            title: "Image OCR text extraction"
            subtitle: "Make printed text inside screenshots and photos searchable"
            checked: root.dsImagesOcr
            onToggled: root.setDsearchKey("indexing.images.ocr", !root.dsImagesOcr)
        }
        Divider {}
        SettingToggleRow {
            title: "Image vision captions"
            subtitle: "Generate natural-language descriptions for indexed images"
            checked: root.dsImagesCaptions
            onToggled: root.setDsearchKey("indexing.images.captions", !root.dsImagesCaptions)
        }
        Divider {}
        SettingToggleRow {
            title: "PDF indexing & OCR"
            subtitle: "Extract searchable text and page previews from PDFs"
            checked: root.dsPdfEnabled
            onToggled: root.setDsearchKey("indexing.pdf.enabled", !root.dsPdfEnabled)
        }
        Divider {}
        SettingToggleRow {
            title: "Pause background indexing on battery"
            subtitle: "Save laptop power when unplugged from AC"
            checked: root.dsPauseBattery
            onToggled: root.setDsearchKey("resources.pause_on_battery", !root.dsPauseBattery)
        }
        Divider {}
        SettingChoiceRow {
            title: "Max search results"
            subtitle: "Maximum hits returned per query"
            currentValue: root.dsDefaultLimit
            choices: [
                { label: "10", value: 10 },
                { label: "20", value: 20 },
                { label: "40", value: 40 },
                { label: "80", value: 80 }
            ]
            onPicked: (v) => root.setDsearchKey("search.default_limit", v)
        }
        Divider {}
        SettingChoiceRow {
            title: "Directory scan depth"
            subtitle: "Subfolder depth crawled by the indexer"
            currentValue: root.dsScanDepth
            choices: [
                { label: "4",  value: 4 },
                { label: "6",  value: 6 },
                { label: "8",  value: 8 },
                { label: "12", value: 12 }
            ]
            onPicked: (v) => root.setDsearchKey("search.scan_max_depth", v)
        }
    }
}
