import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../popups"
import ".."

// Dedicated Launcher Settings view (first-class mode: "settings") inside Launcher's 760x520 frame.
// Uses a two-column sidebar + grouped-cards layout with live search filtering, clear typography,
// generous spacing, and zero hardcoded colors.
Item {
    id: view

    property string searchQuery: ""

    signal filtersChanged()
    signal syncFilesRequested()
    signal syncImagesRequested()
    signal reloadBangsRequested()

    readonly property string scriptPath: Config.configDir + "/scripts/dsearch_settings.py"
    readonly property string qLower: String(searchQuery || "").trim().toLowerCase()
    readonly property bool filtering: qLower.length > 0

    property int activeTab: 0 // 0=General, 1=File Filters, 2=Search Engine, 3=Appearance & Bar

    readonly property var navItems: [
        { id: "general",    glyph: "󰒓", label: "General",       desc: "Apps, directories & launcher actions" },
        { id: "filters",    glyph: "󰈲", label: "File Filters",  desc: "Control visible & hidden file types" },
        { id: "dsearch",    glyph: "󰍉", label: "Search Engine", desc: "Indexing, OCR, embeddings & limits" },
        { id: "appearance", glyph: "󰏘", label: "Bar & Theme",   desc: "Geometry, typography, night light & schedule" }
    ]

    function stepCategory(delta) {
        activeTab = (activeTab + delta + navItems.length) % navItems.length;
        contentFlick.contentY = 0;
    }

    function matchesSearch(keywords) {
        if (!filtering) return true;
        return String(keywords || "").toLowerCase().indexOf(qLower) >= 0;
    }

    function showSection(tabIdx, keywords) {
        if (filtering) return matchesSearch(keywords);
        return activeTab === tabIdx;
    }

    // ---- dsearch live state ----
    property bool dsLoaded: false
    property bool dsIncludeHidden: false
    property int dsDefaultLimit: 20
    property int dsScanDepth: 6
    property bool dsEmbeddings: false
    property bool dsImagesOcr: true
    property bool dsImagesCaptions: false
    property bool dsPdfEnabled: true
    property bool dsPauseBattery: true
    property var dsExcludedExts: []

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
        view.filtersChanged();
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
        view.filtersChanged();
    }

    function resetFilters() {
        const defExcl = ["bak", "backup", "fos", "tmp", "part", "swp", "lock"];
        Config.set("launcherAllowedExtensions", []);
        Config.set("launcherExcludedExtensions", defExcl);
        setDsearchKey("search.excluded_extensions", JSON.stringify(defExcl));
        view.filtersChanged();
        Notify.status("File filters reset to defaults");
    }

    function setAllowedGroup(exts) {
        Config.set("launcherAllowedExtensions", normalizedList(exts));
        view.filtersChanged();
    }

    function applyDsearchPayload(raw) {
        try {
            const d = JSON.parse(String(raw || "{}"));
            if (d.error) return;
            view.dsIncludeHidden = !!d.include_hidden;
            view.dsDefaultLimit = Number(d.default_limit) || 20;
            view.dsScanDepth = Number(d.scan_max_depth) || 6;
            view.dsEmbeddings = !!d.embeddings_enabled;
            view.dsImagesOcr = !!d.images_ocr;
            view.dsImagesCaptions = !!d.images_captions;
            view.dsPdfEnabled = !!d.pdf_enabled;
            view.dsPauseBattery = !!d.pause_on_battery;
            view.dsExcludedExts = Array.isArray(d.excluded_extensions) ? d.excluded_extensions : [];
            view.dsLoaded = true;
        } catch (e) {}
    }

    function refreshDsearch() {
        if (dsProc.running) return;
        dsProc.command = ["python3", view.scriptPath, "get"];
        dsProc.running = true;
    }

    function setDsearchKey(dottedKey, val) {
        dsSetProc.command = ["python3", view.scriptPath, "set", String(dottedKey), String(val)];
        dsSetProc.running = true;
    }

    onVisibleChanged: {
        if (visible) refreshDsearch();
    }
    Component.onCompleted: if (visible) refreshDsearch()

    Process {
        id: dsProc
        stdout: StdioCollector { onStreamFinished: view.applyDsearchPayload(text) }
    }

    Process {
        id: dsSetProc
        stdout: StdioCollector { onStreamFinished: view.applyDsearchPayload(text) }
    }

    // =========================================================================
    // TWO-COLUMN SETTINGS SHELL (Sidebar Rail + Scrollable Content Pane)
    // =========================================================================
    RowLayout {
        anchors.fill: parent
        spacing: 0

        // ---- Left Category Navigation Rail ----
        Rectangle {
            Layout.preferredWidth: 172
            Layout.fillHeight: true
            color: Theme.alpha(Theme.background, 0.35)

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 10
                spacing: 4

                Text {
                    Layout.leftMargin: 6
                    Layout.bottomMargin: 4
                    text: "SETTINGS"
                    color: Theme.outline
                    font.family: Theme.fontFamily
                    font.pixelSize: 9
                    font.bold: true
                    font.letterSpacing: 1.0
                }

                Repeater {
                    model: view.navItems
                    delegate: Rectangle {
                        id: navRow
                        required property var modelData
                        required property int index
                        readonly property bool isCur: !view.filtering && view.activeTab === index

                        Layout.fillWidth: true
                        height: 36
                        radius: Config.cornerRadius
                        color: isCur ? Theme.alpha(Theme.primary, 0.16)
                             : (navM.containsMouse ? Theme.alpha(Theme.foreground, 0.06) : "transparent")
                        border.width: isCur ? 1 : 0
                        border.color: Theme.alpha(Theme.primary, 0.45)

                        // Left active accent indicator
                        Rectangle {
                            visible: navRow.isCur
                            anchors.left: parent.left
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            width: 3
                            color: Theme.primary
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 8
                            spacing: 9

                            Text {
                                text: navRow.modelData.glyph
                                color: navRow.isCur ? Theme.primary : Theme.on_surface_variant
                                font.family: Theme.fontFamily
                                font.pixelSize: 14
                            }

                            Text {
                                Layout.fillWidth: true
                                text: navRow.modelData.label
                                elide: Text.ElideRight
                                color: navRow.isCur ? Theme.foreground : Theme.on_surface_variant
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeSmall
                                font.bold: navRow.isCur
                            }

                            Text {
                                visible: navRow.modelData.id === "filters" && view.normalizedList(Config.launcherExcludedExtensions).length > 0
                                text: String(view.normalizedList(Config.launcherExcludedExtensions).length)
                                color: navRow.isCur ? Theme.primary : Theme.outline
                                font.family: Theme.fontFamily
                                font.pixelSize: 9
                                font.bold: true
                            }
                        }

                        MouseArea {
                            id: navM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                view.activeTab = navRow.index;
                                contentFlick.contentY = 0;
                            }
                        }
                    }
                }

                Item { Layout.fillHeight: true }

                // Subtle status footer in rail
                Rectangle {
                    Layout.fillWidth: true
                    height: 1
                    color: Theme.outline_variant
                }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.leftMargin: 4
                    Layout.topMargin: 4
                    spacing: 6

                    Rectangle {
                        width: 6; height: 6; radius: Config.cornerRadius
                        color: view.dsLoaded ? Theme.success : Theme.outline
                    }

                    Text {
                        Layout.fillWidth: true
                        text: view.dsLoaded ? "dsearch synced" : "dsearch offline"
                        color: Theme.on_surface_variant
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                    }
                }
            }
        }

        // Vertical rail divider
        Rectangle {
            Layout.preferredWidth: 1
            Layout.fillHeight: true
            color: Theme.outline_variant
        }

        // ---- Right Content Pane ----
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 0

            // Sticky section header
            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: 54

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 16
                    anchors.rightMargin: 16
                    spacing: 10

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2

                        Text {
                            text: view.filtering
                                  ? ("Matching \"" + view.searchQuery.trim() + "\"")
                                  : view.navItems[view.activeTab].label
                            color: Theme.foreground
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSize
                            font.bold: true
                        }

                        Text {
                            text: view.filtering
                                  ? "Showing settings matching your query across all sections"
                                  : view.navItems[view.activeTab].desc
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                            color: Theme.on_surface_variant
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                        }
                    }

                    // Contextual primary button per section
                    Rectangle {
                        visible: !view.filtering && view.activeTab === 1
                        width: rstLbl.implicitWidth + 18; height: 28; radius: Config.cornerRadius
                        color: rstM.containsMouse ? Theme.surface_variant : "transparent"
                        border.width: 1; border.color: Theme.outline_variant
                        Text {
                            id: rstLbl; anchors.centerIn: parent
                            text: "Reset Defaults"
                            color: Theme.foreground
                            font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true
                        }
                        MouseArea { id: rstM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: view.resetFilters() }
                    }

                    Rectangle {
                        visible: !view.filtering && view.activeTab === 2
                        width: syncLbl.implicitWidth + 18; height: 28; radius: Config.cornerRadius
                        color: syncM.containsMouse ? Qt.lighter(Theme.primary, 1.1) : Theme.primary
                        Text {
                            id: syncLbl; anchors.centerIn: parent
                            text: "󰑓  Sync Index"
                            color: Theme.on_primary
                            font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true
                        }
                        MouseArea { id: syncM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: view.syncFilesRequested() }
                    }
                }
            }

            Rectangle { Layout.fillWidth: true; height: 1; color: Theme.outline_variant }

            // Scrollable cards viewport
            Flickable {
                id: contentFlick
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                contentWidth: width
                contentHeight: bodyCol.implicitHeight + 28
                boundsBehavior: Flickable.StopAtBounds

                ColumnLayout {
                    id: bodyCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 14
                    spacing: 12

                    // ========================================================
                    // TAB 0: GENERAL
                    // ========================================================
                    SettingCard {
                        visible: view.showSection(0, "general terminal wallpaper screenshot capture recording directory path folder")
                        heading: "APPS & DIRECTORIES"

                        SettingTextRow {
                            label: "Terminal"
                            value: Config.terminalCmd
                            placeholder: "ghostty"
                            onCommitted: (v) => Config.set("terminalCmd", v)
                        }

                        SettingTextRow {
                            label: "Wallpapers"
                            value: Config.tildePath(Config.wallpaperDir)
                            placeholder: "~/Pictures/Wallpapers"
                            onCommitted: (v) => Config.set("wallpaperDir", Config.expandHome(v))
                        }

                        SettingTextRow {
                            label: "Screenshots"
                            value: Config.tildePath(Config.captureSaveDir)
                            placeholder: "~/Pictures/Screenshots"
                            onCommitted: (v) => Config.set("captureSaveDir", Config.expandHome(v))
                        }

                        SettingTextRow {
                            label: "Recordings"
                            value: Config.tildePath(Config.recordingSaveDir)
                            placeholder: "~/Videos/Recordings"
                            onCommitted: (v) => Config.set("recordingSaveDir", Config.expandHome(v))
                        }
                    }

                    SettingCard {
                        visible: view.showSection(0, "general quick actions bangs reindex reload images sync")
                        heading: "LAUNCHER ACTIONS"

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Repeater {
                                model: [
                                    { id: "sync",   glyph: "󰑓", label: "Sync Files" },
                                    { id: "images", glyph: "󰋩", label: "Index Images" },
                                    { id: "bangs",  glyph: "󰌌", label: "Reload Bangs" }
                                ]
                                delegate: Rectangle {
                                    id: actBtn
                                    required property var modelData
                                    Layout.fillWidth: true
                                    height: 34
                                    radius: Config.cornerRadius
                                    color: actM.containsMouse ? Theme.primary : Theme.surface
                                    border.width: 1
                                    border.color: actM.containsMouse ? Theme.primary : Theme.outline_variant

                                    Row {
                                        anchors.centerIn: parent
                                        spacing: 6
                                        Text { text: actBtn.modelData.glyph; color: actM.containsMouse ? Theme.on_primary : Theme.primary; font.family: Theme.fontFamily; font.pixelSize: 13 }
                                        Text { text: actBtn.modelData.label; color: actM.containsMouse ? Theme.on_primary : Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 11; font.bold: true }
                                    }

                                    MouseArea {
                                        id: actM
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (actBtn.modelData.id === "sync") view.syncFilesRequested();
                                            else if (actBtn.modelData.id === "images") view.syncImagesRequested();
                                            else if (actBtn.modelData.id === "bangs") view.reloadBangsRequested();
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // ========================================================
                    // TAB 1: FILE FILTERS
                    // ========================================================
                    SettingCard {
                        visible: view.showSection(1, "file filters types presets docs code images media allowed show")
                        heading: "VISIBLE FILE TYPES"
                        detail: Config.launcherAllowedExtensions.length === 0 ? "All types" : (Config.launcherAllowedExtensions.length + " extensions")

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            Repeater {
                                model: view.presetGroups
                                delegate: Rectangle {
                                    id: grpBtn
                                    required property var modelData
                                    readonly property bool active: view.arraysEqual(Config.launcherAllowedExtensions, modelData.exts)
                                    Layout.fillWidth: true
                                    height: 32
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
                                        onClicked: view.setAllowedGroup(grpBtn.modelData.exts)
                                    }
                                }
                            }
                        }
                    }

                    SettingCard {
                        visible: view.showSection(1, "file filters hide exclude extensions noisy bak tmp swp lock")
                        heading: "EXCLUDED EXTENSIONS"
                        detail: view.normalizedList(Config.launcherExcludedExtensions).length + " hidden"

                        Flow {
                            Layout.fillWidth: true
                            spacing: 6

                            Repeater {
                                model: {
                                    const out = view.commonNoisyExts.slice();
                                    const cur = view.normalizedList(Config.launcherExcludedExtensions);
                                    for (let i = 0; i < cur.length; i++) {
                                        if (out.indexOf(cur[i]) < 0) out.push(cur[i]);
                                    }
                                    return out;
                                }
                                delegate: Rectangle {
                                    id: extChip
                                    required property string modelData
                                    readonly property bool hidden: view.isExcluded(modelData)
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
                                        onClicked: view.toggleExcludedExt(extChip.modelData)
                                    }
                                }
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            Rectangle {
                                Layout.fillWidth: true
                                height: 30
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
                                    onAccepted: view.addCustomExcluded()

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
                                width: 64; height: 30; radius: Config.cornerRadius
                                color: addExM.containsMouse ? Theme.primary : Theme.surface
                                border.width: 1; border.color: addExM.containsMouse ? Theme.primary : Theme.outline_variant
                                Text {
                                    anchors.centerIn: parent; text: "Hide"
                                    color: addExM.containsMouse ? Theme.on_primary : Theme.foreground
                                    font.family: Theme.fontFamily; font.pixelSize: 11; font.bold: true
                                }
                                MouseArea { id: addExM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: view.addCustomExcluded() }
                            }
                        }
                    }

                    // ========================================================
                    // TAB 2: SEARCH ENGINE (dsearch)
                    // ========================================================
                    SettingCard {
                        visible: view.showSection(2, "search engine dsearch hidden dotfiles semantic vector embeddings")
                        heading: "DISCOVERY & SEMANTIC SEARCH"

                        SettingToggleRow {
                            title: "Include hidden dotfiles"
                            subtitle: "Index and show files/folders starting with a dot"
                            checked: view.dsIncludeHidden
                            onToggled: view.setDsearchKey("search.include_hidden", !view.dsIncludeHidden)
                        }

                        Divider {}

                        SettingToggleRow {
                            title: "Semantic vector embeddings"
                            subtitle: "Fuse MiniLM text & CLIP image vectors with lexical search"
                            checked: view.dsEmbeddings
                            onToggled: view.setDsearchKey("indexing.embeddings_enabled", !view.dsEmbeddings)
                        }
                    }

                    SettingCard {
                        visible: view.showSection(2, "search engine dsearch ocr image vision captions pdf")
                        heading: "VISION & DOCUMENT EXTRACTION"

                        SettingToggleRow {
                            title: "Image OCR text extraction"
                            subtitle: "Make printed text inside screenshots and photos searchable"
                            checked: view.dsImagesOcr
                            onToggled: view.setDsearchKey("indexing.images.ocr", !view.dsImagesOcr)
                        }

                        Divider {}

                        SettingToggleRow {
                            title: "Image vision captions"
                            subtitle: "Generate natural-language descriptions for indexed images"
                            checked: view.dsImagesCaptions
                            onToggled: view.setDsearchKey("indexing.images.captions", !view.dsImagesCaptions)
                        }

                        Divider {}

                        SettingToggleRow {
                            title: "PDF indexing & OCR"
                            subtitle: "Extract searchable text and page previews from PDFs"
                            checked: view.dsPdfEnabled
                            onToggled: view.setDsearchKey("indexing.pdf.enabled", !view.dsPdfEnabled)
                        }
                    }

                    SettingCard {
                        visible: view.showSection(2, "search engine dsearch battery pause limit results scan depth performance")
                        heading: "PERFORMANCE & LIMITS"

                        SettingToggleRow {
                            title: "Pause background indexing on battery"
                            subtitle: "Save laptop power when unplugged from AC"
                            checked: view.dsPauseBattery
                            onToggled: view.setDsearchKey("resources.pause_on_battery", !view.dsPauseBattery)
                        }

                        Divider {}

                        SettingChoiceRow {
                            title: "Max search results"
                            subtitle: "Maximum hits returned per query"
                            currentValue: view.dsDefaultLimit
                            choices: [
                                { label: "10", value: 10 },
                                { label: "20", value: 20 },
                                { label: "40", value: 40 },
                                { label: "80", value: 80 }
                            ]
                            onPicked: (v) => view.setDsearchKey("search.default_limit", v)
                        }

                        Divider {}

                        SettingChoiceRow {
                            title: "Directory scan depth"
                            subtitle: "Subfolder depth crawled by the indexer"
                            currentValue: view.dsScanDepth
                            choices: [
                                { label: "4",  value: 4 },
                                { label: "6",  value: 6 },
                                { label: "8",  value: 8 },
                                { label: "12", value: 12 }
                            ]
                            onPicked: (v) => view.setDsearchKey("search.scan_max_depth", v)
                        }
                    }

                    // ========================================================
                    // TAB 3: BAR & THEME APPEARANCE
                    // ========================================================
                    SettingCard {
                        visible: view.showSection(3, "appearance bar height margin corner radius font scale transparent auto-hide")
                        heading: "BAR GEOMETRY & BEHAVIOUR"

                        SettingChoiceRow {
                            title: "Bar height"
                            currentValue: Config.barHeight
                            choices: [
                                { label: "22px", value: 22 },
                                { label: "26px", value: 26 },
                                { label: "30px", value: 30 },
                                { label: "34px", value: 34 }
                            ]
                            onPicked: (v) => Config.set("barHeight", v)
                        }

                        Divider {}

                        SettingChoiceRow {
                            title: "Bar outer margin"
                            subtitle: "Floating gap around the top bar"
                            currentValue: Config.barMargin
                            choices: [
                                { label: "0px", value: 0 },
                                { label: "4px", value: 4 },
                                { label: "8px", value: 8 },
                                { label: "11px", value: 11 }
                            ]
                            onPicked: (v) => Config.set("barMargin", v)
                        }

                        Divider {}

                        SettingChoiceRow {
                            title: "Corner radius"
                            currentValue: Config.cornerRadius
                            choices: [
                                { label: "Sharp", value: 0 },
                                { label: "4px",   value: 4 },
                                { label: "8px",   value: 8 },
                                { label: "12px",  value: 12 }
                            ]
                            onPicked: (v) => Config.set("cornerRadius", v)
                        }

                        Divider {}

                        SettingChoiceRow {
                            title: "Font scale"
                            currentValue: Config.fontScale
                            choices: [
                                { label: "0.9×", value: 0.9 },
                                { label: "1.0×", value: 1.0 },
                                { label: "1.1×", value: 1.1 },
                                { label: "1.2×", value: 1.2 }
                            ]
                            onPicked: (v) => Config.set("fontScale", v)
                        }

                        Divider {}

                        SettingToggleRow {
                            title: "Transparent top bar"
                            subtitle: "Blend bar with wallpaper using adaptive zone contrast"
                            checked: Config.barTransparent
                            onToggled: {
                                const next = !Config.barTransparent;
                                Config.set("barTransparent", next);
                                if (next && Config.barOpacity >= 0.7) Config.set("barOpacity", 0.0);
                                else if (!next && Config.barOpacity < 0.5) Config.set("barOpacity", 1.0);
                            }
                        }

                        Divider {}

                        SettingToggleRow {
                            title: "Auto-hide top bar"
                            subtitle: "Slide bar away when idle and reveal on top-edge hover"
                            checked: Config.autoHideBar
                            onToggled: Config.set("autoHideBar", !Config.autoHideBar)
                        }
                    }

                    SettingCard {
                        visible: view.showSection(3, "appearance theme dark light night light temperature kelvin schedule auto day")
                        heading: "THEME & NIGHT LIGHT"

                        SettingChoiceRow {
                            title: "Theme mode"
                            currentValue: Theme.mode
                            choices: [
                                { label: "Dark",  value: "dark" },
                                { label: "Light", value: "light" }
                            ]
                            onPicked: (v) => Theme.setMode(v)
                        }

                        Divider {}

                        SettingChoiceRow {
                            title: "Night Light temperature"
                            subtitle: NightLight.enabled ? "Active now" : "Applied when Night Light is enabled"
                            currentValue: NightLight.temp
                            choices: [
                                { label: "2700K", value: "2700K" },
                                { label: "3400K", value: "3400K" },
                                { label: "4200K", value: "4200K" }
                            ]
                            onPicked: (v) => NightLight.setTemp(v)
                        }

                        Divider {}

                        SettingToggleRow {
                            title: "Auto Day / Night schedule"
                            subtitle: "Switch theme & Night Light automatically (" + Config.dayThemeHour + ":00 – " + Config.nightThemeHour + ":00)"
                            checked: Config.autoThemeSchedule
                            onToggled: Config.set("autoThemeSchedule", !Config.autoThemeSchedule)
                        }
                    }
                }
            }
        }
    }
}
