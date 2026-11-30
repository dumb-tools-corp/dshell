import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../popups"
import ".."

// Sharp-cornered Launcher Search & dsearch Settings view inside Launcher's 760x520 frame.
// Lets the user configure which filetypes show/hide in Launcher + live dsearch engine settings.
Item {
    id: view

    signal closeRequested()
    signal filtersChanged()
    signal syncFilesRequested()
    signal syncImagesRequested()

    readonly property string scriptPath: Config.configDir + "/scripts/dsearch_settings.py"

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
        { id: "all",    label: "All Types", exts: [] },
        { id: "docs",   label: "Docs",      exts: ["pdf", "md", "txt", "docx", "doc", "odt", "rtf", "org", "csv", "xlsx", "pptx"] },
        { id: "code",   label: "Code",      exts: ["rs", "py", "ts", "tsx", "js", "jsx", "qml", "lua", "c", "cpp", "h", "go", "sh", "json", "toml", "yaml", "yml", "html", "css"] },
        { id: "images", label: "Images",    exts: ["png", "jpg", "jpeg", "webp", "svg", "gif", "bmp", "ico"] },
        { id: "media",  label: "Media",     exts: ["mp4", "mkv", "webm", "mov", "mp3", "flac", "wav", "ogg", "m4a"] }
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
        const list = normalizedList(Config.launcherExcludedExtensions);
        return list.indexOf(String(ext || "").toLowerCase()) >= 0;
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

    function setAllowedGroup(exts) {
        const clean = normalizedList(exts);
        Config.set("launcherAllowedExtensions", clean);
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

    Process {
        id: dsProc
        stdout: StdioCollector {
            onStreamFinished: view.applyDsearchPayload(text)
        }
    }

    Process {
        id: dsSetProc
        stdout: StdioCollector {
            onStreamFinished: view.applyDsearchPayload(text)
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 14
        spacing: 10

        // Header
        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            Rectangle {
                width: 26; height: 26; radius: 0
                color: backM.containsMouse ? Theme.surface_variant : "transparent"
                border.width: 1; border.color: Theme.outline_variant
                Text { anchors.centerIn: parent; text: "‹"; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 15 }
                MouseArea { id: backM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: view.closeRequested() }
            }

            Text { text: "󰒓"; color: Theme.primary; font.family: Theme.fontFamily; font.pixelSize: 15 }

            Text {
                Layout.fillWidth: true
                text: "Search & dsearch Settings"
                color: Theme.foreground
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSize
                font.bold: true
            }

            Rectangle {
                width: syncLbl.implicitWidth + 16; height: 24; radius: 0
                color: syncM.containsMouse ? Theme.primary : Theme.surface_variant
                border.width: 1; border.color: Theme.outline_variant
                Text {
                    id: syncLbl; anchors.centerIn: parent
                    text: "󰑓 Sync Index"
                    color: syncM.containsMouse ? Theme.on_primary : Theme.foreground
                    font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true
                }
                MouseArea { id: syncM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: view.syncFilesRequested() }
            }
        }

        Rectangle { Layout.fillWidth: true; height: 1; color: Theme.outline_variant }

        Flickable {
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            contentWidth: width
            contentHeight: bodyCol.implicitHeight + 12
            boundsBehavior: Flickable.StopAtBounds

            ColumnLayout {
                id: bodyCol
                width: parent.width
                spacing: 12

                // ---- SECTION 1: SHOW ONLY FILETYPE PRESETS ----
                Text {
                    text: "SHOW FILETYPES IN LAUNCHER"
                    color: Theme.on_surface_variant
                    font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true
                }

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
                            height: 28
                            radius: 0
                            color: active ? Theme.primary : (grpM.containsMouse ? Theme.surface_variant : Theme.alpha(Theme.background, 0.5))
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

                // ---- SECTION 2: EXCLUDED / HIDDEN EXTENSIONS ----
                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        Layout.fillWidth: true
                        text: "HIDE FILETYPES (EXCLUDED FROM LAUNCHER & DSEARCH)"
                        color: Theme.on_surface_variant
                        font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true
                    }
                    Text {
                        text: view.normalizedList(Config.launcherExcludedExtensions).length + " hidden"
                        color: Theme.outline
                        font.family: Theme.fontFamily; font.pixelSize: 10
                    }
                }

                Flow {
                    Layout.fillWidth: true
                    spacing: 6

                    // Union of common noisy extensions + any user-added custom excluded extensions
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
                            width: extRow.implicitWidth + 14
                            height: 24
                            radius: 0
                            color: hidden
                                ? Theme.alpha(Theme.error, 0.20)
                                : (extM.containsMouse ? Theme.surface_variant : Theme.alpha(Theme.background, 0.45))
                            border.width: 1
                            border.color: hidden ? Theme.error : Theme.outline_variant

                            Row {
                                id: extRow
                                anchors.centerIn: parent
                                spacing: 4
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

                // Add custom extension to hide
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Rectangle {
                        Layout.fillWidth: true
                        height: 28
                        radius: 0
                        color: Theme.background
                        border.width: 1
                        border.color: customExclIn.activeFocus ? Theme.primary : Theme.outline_variant

                        TextInput {
                            id: customExclIn
                            anchors.fill: parent
                            anchors.leftMargin: 8; anchors.rightMargin: 8
                            verticalAlignment: Text.AlignVCenter
                            color: Theme.foreground
                            font.family: Theme.fontFamily; font.pixelSize: 11
                            onAccepted: view.addCustomExcluded()
                            Text {
                                visible: !customExclIn.text
                                anchors.verticalCenter: parent.verticalCenter
                                text: "Hide more extensions (e.g. sav, dat, map) and press Enter…"
                                color: Theme.outline
                                font.family: Theme.fontFamily; font.pixelSize: 11
                            }
                        }
                    }

                    Rectangle {
                        width: 68; height: 28; radius: 0
                        color: addExM.containsMouse ? Theme.primary : Theme.surface_variant
                        border.width: 1; border.color: Theme.outline_variant
                        Text {
                            anchors.centerIn: parent; text: "Hide"
                            color: addExM.containsMouse ? Theme.on_primary : Theme.foreground
                            font.family: Theme.fontFamily; font.pixelSize: 11; font.bold: true
                        }
                        MouseArea { id: addExM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: view.addCustomExcluded() }
                    }
                }

                Rectangle { Layout.fillWidth: true; height: 1; color: Theme.outline_variant }

                // ---- SECTION 3: DSEARCH ENGINE SETTINGS ----
                Text {
                    text: "DSEARCH INDEXER & SEARCH CONFIG (~/.config/dsearch/config.toml)"
                    color: Theme.on_surface_variant
                    font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true
                }

                // Two-column grid of dsearch toggles
                GridLayout {
                    Layout.fillWidth: true
                    columns: 2
                    columnSpacing: 18
                    rowSpacing: 8

                    RowLayout {
                        Layout.fillWidth: true
                        Text { Layout.fillWidth: true; text: "Include hidden dotfiles"; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 11 }
                        ToggleSwitch {
                            checked: view.dsIncludeHidden
                            onToggled: view.setDsearchKey("search.include_hidden", !view.dsIncludeHidden)
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Text { Layout.fillWidth: true; text: "Semantic vector embeddings"; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 11 }
                        ToggleSwitch {
                            checked: view.dsEmbeddings
                            onToggled: view.setDsearchKey("indexing.embeddings_enabled", !view.dsEmbeddings)
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Text { Layout.fillWidth: true; text: "Image OCR text extraction"; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 11 }
                        ToggleSwitch {
                            checked: view.dsImagesOcr
                            onToggled: view.setDsearchKey("indexing.images.ocr", !view.dsImagesOcr)
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Text { Layout.fillWidth: true; text: "Image Vision captions"; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 11 }
                        ToggleSwitch {
                            checked: view.dsImagesCaptions
                            onToggled: view.setDsearchKey("indexing.images.captions", !view.dsImagesCaptions)
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Text { Layout.fillWidth: true; text: "PDF indexing & OCR"; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 11 }
                        ToggleSwitch {
                            checked: view.dsPdfEnabled
                            onToggled: view.setDsearchKey("indexing.pdf.enabled", !view.dsPdfEnabled)
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Text { Layout.fillWidth: true; text: "Pause indexing on battery"; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 11 }
                        ToggleSwitch {
                            checked: view.dsPauseBattery
                            onToggled: view.setDsearchKey("resources.pause_on_battery", !view.dsPauseBattery)
                        }
                    }
                }

                // Result limit & Scan depth selectors
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 16

                    RowLayout {
                        spacing: 6
                        Text { text: "Max results:"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 11 }
                        Repeater {
                            model: [10, 20, 40, 80]
                            delegate: Rectangle {
                                id: limBtn
                                required property int modelData
                                readonly property bool sel: view.dsDefaultLimit === modelData
                                width: 32; height: 22; radius: 0
                                color: sel ? Theme.primary : Theme.surface_variant
                                border.width: 1; border.color: sel ? Theme.primary : Theme.outline_variant
                                Text { anchors.centerIn: parent; text: String(limBtn.modelData); color: limBtn.sel ? Theme.on_primary : Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: limBtn.sel }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: view.setDsearchKey("search.default_limit", limBtn.modelData) }
                            }
                        }
                    }

                    RowLayout {
                        spacing: 6
                        Text { text: "Scan depth:"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 11 }
                        Repeater {
                            model: [4, 6, 8, 12]
                            delegate: Rectangle {
                                id: depBtn
                                required property int modelData
                                readonly property bool sel: view.dsScanDepth === modelData
                                width: 30; height: 22; radius: 0
                                color: sel ? Theme.primary : Theme.surface_variant
                                border.width: 1; border.color: sel ? Theme.primary : Theme.outline_variant
                                Text { anchors.centerIn: parent; text: String(depBtn.modelData); color: depBtn.sel ? Theme.on_primary : Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: depBtn.sel }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: view.setDsearchKey("search.scan_max_depth", depBtn.modelData) }
                            }
                        }
                    }
                }
            }
        }
    }
}
