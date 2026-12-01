import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../popups"
import "../widgets/WidgetCatalog.js" as Catalog
import ".."

// Clean, uncluttered Widgets & Desktop Folders manager inside Launcher's 760x520 frame.
Item {
    id: view

    property string searchQuery: ""
    property string activeCategory: "All"
    // Non-empty when editing settings for a widget id (e.g. "weather") or folder ("folder:<id>")
    property string editingTarget: ""

    readonly property bool isEditing: editingTarget.length > 0
    readonly property var editingMeta: (editingTarget.length > 0 && editingTarget.indexOf("folder:") !== 0) ? Catalog.byId(editingTarget) : null
    readonly property var editingSchema: (editingMeta && Array.isArray(editingMeta.settingsSchema)) ? editingMeta.settingsSchema : []
    property var schemaDraft: ({})
    property string _pickerTarget: "" // "addFolder" | "gitRepo" | "editFolder"

    function openNativeFolderPicker(target, title, acceptLabel, single, currentPath) {
        if (nativeFolderProc.running) return;
        view._pickerTarget = target;
        const cmd = ["python3", Quickshell.shellPath("scripts/pick_folder.py")];
        if (single) cmd.push("--single");
        if (title) { cmd.push("--title"); cmd.push(title); }
        if (acceptLabel) { cmd.push("--accept"); cmd.push(acceptLabel); }
        const cur = Config.expandHome(String(currentPath || "").trim());
        if (cur.length > 0) { cmd.push("--current"); cmd.push(cur); }
        ShellState.nativePickerActive = true;
        nativeFolderProc.command = cmd;
        nativeFolderProc.running = true;
    }

    Process {
        id: nativeFolderProc
        stdout: StdioCollector {
            onStreamFinished: {
                ShellState.nativePickerActive = false;
                try {
                    const obj = JSON.parse(String(text || "{}"));
                    const paths = Array.isArray(obj.paths) ? obj.paths : [];
                    if (paths.length === 0) return;
                    if (view._pickerTarget === "addFolder") {
                        if (!Config.desktopWidgetsEnabled) Config.set("desktopWidgetsEnabled", true);
                        for (let i = 0; i < paths.length; i++) {
                            Config.addDesktopFolder(String(paths[i]));
                        }
                        Notify.status(paths.length === 1 ? "Pinned folder to desktop" : ("Pinned " + paths.length + " folders to desktop"));
                    } else if (view._pickerTarget === "gitRepo") {
                        const chosen = Config.tildePath(String(paths[0]));
                        gitRepoIn.text = chosen;
                        Config.setWidgetData("git_repo", chosen);
                        Notify.status("Git repo path updated");
                    } else if (view._pickerTarget === "editFolder") {
                        const chosen = String(paths[0]);
                        fPathIn.text = Config.tildePath(chosen);
                        if (folderSettingsBox.fid) {
                            Config.updateDesktopFolder(folderSettingsBox.fid, { path: chosen });
                            Notify.status("Folder path updated");
                        }
                    }
                } catch (e) {}
            }
        }
        onExited: ShellState.nativePickerActive = false
    }

    Component.onDestruction: {
        if (nativeFolderProc.running) ShellState.nativePickerActive = false;
    }

    function saveSchemaDraft(notifyUser) {
        if (!editingTarget || editingSchema.length === 0) return;
        const clean = {};
        for (let i = 0; i < editingSchema.length; i++) {
            const f = editingSchema[i];
            let v = schemaDraft.hasOwnProperty(f.key) ? schemaDraft[f.key] : f.fallback;
            if (f.type === "number") {
                let n = parseInt(v);
                if (isNaN(n)) n = Number(f.fallback) || 0;
                if (f.min !== undefined) n = Math.max(f.min, n);
                if (f.max !== undefined) n = Math.min(f.max, n);
                clean[f.key] = n;
            } else if (f.type === "toggle") {
                clean[f.key] = !!v;
            } else {
                clean[f.key] = String(v !== undefined && v !== null ? v : (f.fallback || ""));
            }
        }
        schemaDraft = clean;
        Config.setWidgetData(editingTarget + "_cfg", clean);
        if (notifyUser) Notify.status((editingMeta ? editingMeta.name : "Widget") + " settings saved");
    }

    function updateSchemaField(key, val, autoSave) {
        const next = Object.assign({}, schemaDraft || {});
        next[key] = val;
        schemaDraft = next;
        if (autoSave) saveSchemaDraft(false);
    }

    readonly property var folderPresets: [
        { label: "Desktop",   path: Config.homeDir + "/Desktop",   icon: "󰟀" },
        { label: "Documents", path: Config.homeDir + "/Documents", icon: "󰈙" },
        { label: "Downloads", path: Config.homeDir + "/Downloads", icon: "󰉍" },
        { label: "Pictures",  path: Config.homeDir + "/Pictures",  icon: "󰉏" },
        { label: "Projects",  path: Config.homeDir + "/Projects",  icon: "󰲂" }
    ]

    readonly property int activeWidgetCount: {
        const _rev = Config.desktopLayoutRevision;
        let c = 0;
        for (let i = 0; i < Catalog.WIDGETS.length; i++) {
            if (Config.getWidgetConfig(Catalog.WIDGETS[i].id).enabled) c++;
        }
        return c;
    }

    readonly property int activeFolderCount: {
        const _rev = Config.desktopLayoutRevision;
        const list = Array.isArray(Config.desktopFolders) ? Config.desktopFolders : [];
        let c = 0;
        for (let i = 0; i < list.length; i++) {
            if (list[i] && list[i].enabled) c++;
        }
        return c;
    }

    function closeEditor() {
        editingTarget = "";
    }

    function openWidgetSettings(id) {
        editingTarget = id;
        populateEditorFields(id);
    }

    function openFolderSettings(folderId) {
        editingTarget = "folder:" + folderId;
        populateEditorFields(editingTarget);
    }

    function findFolderById(fid) {
        const _rev = Config.desktopLayoutRevision;
        const list = Array.isArray(Config.desktopFolders) ? Config.desktopFolders : [];
        for (let i = 0; i < list.length; i++) {
            if (list[i].id === fid) return list[i];
        }
        return null;
    }

    function populateEditorFields(target) {
        if (target === "weather") {
            wCityIn.text = String(Config.desktopWeatherCity || "");
        } else if (target === "pomodoro") {
            const p = Config.getWidgetData("pomodoro_cfg", { focus: 25, shortBreak: 5, longBreak: 15 });
            pFocusIn.text = String(p.focus || 25);
            pShortIn.text = String(p.shortBreak || 5);
            pLongIn.text = String(p.longBreak || 15);
        } else if (target === "habits") {
            const h = Config.getWidgetData("habits_names", ["Hydrate", "Deep Work", "Read", "Exercise", "Stretch"]);
            habitsIn.text = Array.isArray(h) ? h.join(", ") : "Hydrate, Deep Work, Read, Exercise, Stretch";
        } else if (target === "countdown") {
            const yr = new Date().getFullYear() + 1;
            const c = Config.getWidgetData("countdown", { label: "New Year " + yr, targetIso: yr + "-01-01" });
            cdLabelIn.text = String(c.label || "");
            cdDateIn.text = String(c.targetIso || "");
        } else if (target === "git") {
            gitRepoIn.text = String(Config.getWidgetData("git_repo", Config.homeDir + "/Projects/dsearch"));
        } else if (target === "water") {
            waterGoalIn.text = String(Config.getWidgetData("water_goal", 8));
        } else if (target.indexOf("folder:") === 0) {
            const f = findFolderById(target.slice(7));
            if (f) {
                fLabelIn.text = String(f.label || "");
                fPathIn.text = String(f.path || "");
            }
        } else {
            const meta = Catalog.byId(target);
            if (meta && Array.isArray(meta.settingsSchema)) {
                const saved = Config.getWidgetData(target + "_cfg", {});
                const draft = {};
                for (let i = 0; i < meta.settingsSchema.length; i++) {
                    const fld = meta.settingsSchema[i];
                    draft[fld.key] = (saved && typeof saved === "object" && saved.hasOwnProperty(fld.key))
                                     ? saved[fld.key]
                                     : fld.fallback;
                }
                schemaDraft = draft;
            }
        }
    }

    function widgetState(id) {
        const _rev = Config.desktopLayoutRevision;
        return Config.getWidgetConfig(id);
    }

    function isPresetPinned(path) {
        const _rev = Config.desktopLayoutRevision;
        const idx = Config.findFolderIndexByPath(path);
        if (idx < 0) return false;
        const list = Config.desktopFolders || [];
        return !!(list[idx] && list[idx].enabled);
    }

    function togglePresetFolder(preset) {
        const idx = Config.findFolderIndexByPath(preset.path);
        const list = Config.desktopFolders || [];
        if (idx >= 0 && list[idx]) {
            Config.updateDesktopFolder(list[idx].id, { enabled: !list[idx].enabled });
        } else {
            Config.addDesktopFolder(preset.path, preset.label, preset.icon, "primary");
        }
    }

    function submitCustomFolder() {
        const raw = customFolderIn.text.trim();
        if (raw.length === 0) return;
        Config.addDesktopFolder(raw, "", "󰉋", "primary");
        customFolderIn.text = "";
    }

    function categoryLabel(cat) {
        if (cat === "Active") {
            const total = view.activeWidgetCount + view.activeFolderCount;
            return total > 0 ? ("Active (" + total + ")") : "Active";
        }
        if (cat === "Folders") {
            return view.activeFolderCount > 0 ? ("Folders (" + view.activeFolderCount + ")") : "Folders";
        }
        return cat;
    }

    readonly property var filteredWidgets: {
        const _rev = Config.desktopLayoutRevision;
        if (activeCategory === "Folders") return [];
        const q = searchQuery.trim().toLowerCase();
        const cat = activeCategory;
        const out = [];
        for (let i = 0; i < Catalog.WIDGETS.length; i++) {
            const w = Catalog.WIDGETS[i];
            if (cat === "Active") {
                if (!Config.getWidgetConfig(w.id).enabled) continue;
            } else if (cat !== "All" && w.category !== cat) {
                continue;
            }
            if (q.length > 0) {
                const hay = (w.name + " " + w.category + " " + w.desc + " " + w.id).toLowerCase();
                if (hay.indexOf(q) < 0) continue;
            }
            out.push(w);
        }
        return out;
    }

    // Folders live cleanly on the Folders tab (plus Active tab for enabled folders,
    // and search results when the user actively searches for a folder).
    readonly property var filteredFolders: {
        const _rev = Config.desktopLayoutRevision;
        const list = Array.isArray(Config.desktopFolders) ? Config.desktopFolders : [];
        const q = searchQuery.trim().toLowerCase();
        if (activeCategory !== "Folders" && activeCategory !== "Active" && !(activeCategory === "All" && q.length > 0)) {
            return [];
        }
        return list.filter(f => {
            if (activeCategory === "Active" && !f.enabled) return false;
            if (q.length > 0) {
                const hay = (String(f.label || "") + " " + String(f.path || "") + " folder desktop").toLowerCase();
                if (hay.indexOf(q) < 0) return false;
            }
            return true;
        });
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 10

        // ---- Single Clean Top Bar (Tabs on left, Master switch + Reset on right)
        RowLayout {
            visible: !view.isEditing
            Layout.fillWidth: true
            spacing: 10

            Flickable {
                Layout.fillWidth: true
                Layout.preferredHeight: 28
                contentWidth: catStrip.implicitWidth
                contentHeight: height
                clip: true

                Row {
                    id: catStrip
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2

                    Repeater {
                        model: Catalog.CATEGORIES
                        delegate: Rectangle {
                            id: cPill
                            required property string modelData
                            readonly property bool sel: view.activeCategory === modelData

                            width: cLbl.implicitWidth + 16
                            height: 26
                            radius: Config.cornerRadius
                            color: sel
                                   ? Theme.alpha(Theme.primary, 0.16)
                                   : (cMouse.containsMouse ? Theme.alpha(Theme.foreground, 0.06) : "transparent")

                            Behavior on color { ColorAnimation { duration: 100 } }

                            Text {
                                id: cLbl
                                anchors.centerIn: parent
                                text: view.categoryLabel(cPill.modelData)
                                color: cPill.sel ? Theme.primary : Theme.on_surface_variant
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                font.bold: cPill.sel
                            }

                            MouseArea {
                                id: cMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: view.activeCategory = cPill.modelData
                            }
                        }
                    }
                }
            }

            Rectangle {
                width: 1
                height: 16
                color: Theme.outline_variant
            }

            // Compact master widgets toggle
            Row {
                spacing: 6

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: Config.desktopWidgetsEnabled ? "On" : "Off"
                    color: Config.desktopWidgetsEnabled ? Theme.foreground : Theme.on_surface_variant
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    font.bold: true
                }

                ToggleSwitch {
                    anchors.verticalCenter: parent.verticalCenter
                    checked: Config.desktopWidgetsEnabled
                    onToggled: Config.set("desktopWidgetsEnabled", !Config.desktopWidgetsEnabled)
                }
            }

            // Subtle ghost reset button
            Rectangle {
                width: 26
                height: 26
                radius: Config.cornerRadius
                color: rstM.containsMouse ? Theme.surface_variant : "transparent"

                Text {
                    anchors.centerIn: parent
                    text: "󰑐"
                    color: rstM.containsMouse ? Theme.foreground : Theme.on_surface_variant
                    font.family: Theme.fontFamily
                    font.pixelSize: 13
                }

                MouseArea {
                    id: rstM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        Config.resetDesktopLayout();
                        Notify.status("Widget layout reset");
                    }
                }
            }
        }

        Rectangle {
            visible: !view.isEditing
            Layout.fillWidth: true
            height: 1
            color: Theme.outline_variant
        }

        // ---- Layout Controls Strip (Layout Presets, Snap Guides, Save Custom, Reset Layout)
        RowLayout {
            visible: !view.isEditing
            Layout.fillWidth: true
            spacing: 6

            Text {
                text: "LAYOUT"
                color: Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: 10
                font.bold: true
            }

            Repeater {
                model: {
                    const _rev = Config.desktopLayoutRevision;
                    return Config.presetNames();
                }
                delegate: Rectangle {
                    id: presetBtn
                    required property string modelData
                    readonly property bool isCur: Config.activeLayoutPreset === modelData
                    implicitWidth: pbLbl.implicitWidth + 14
                    height: 24
                    radius: Config.cornerRadius
                    color: isCur ? Theme.primary : (pbM.containsMouse ? Theme.surface_variant : Theme.alpha(Theme.surface_variant, 0.5))
                    border.width: 1
                    border.color: isCur ? Theme.primary : Theme.outline_variant

                    Text {
                        id: pbLbl
                        anchors.centerIn: parent
                        text: presetBtn.modelData
                        color: presetBtn.isCur ? Theme.on_primary : Theme.foreground
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        font.bold: presetBtn.isCur
                    }
                    MouseArea {
                        id: pbM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            Config.applyLayoutPreset(presetBtn.modelData, "");
                            Notify.status("Applied layout: " + presetBtn.modelData);
                        }
                    }
                }
            }

            Rectangle {
                implicitWidth: savePBtnLbl.implicitWidth + 12
                height: 24
                radius: Config.cornerRadius
                color: savePM.containsMouse ? Theme.surface_variant : "transparent"
                border.width: 1
                border.color: Theme.outline_variant
                Text {
                    id: savePBtnLbl
                    anchors.centerIn: parent
                    text: "󰆓 Save"
                    color: Theme.on_surface_variant
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                }
                MouseArea {
                    id: savePM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        Config.saveLayoutPreset("Custom", "");
                        Notify.status("Saved current layout as 'Custom'");
                    }
                }
            }

            Item { Layout.fillWidth: true }

            Rectangle {
                implicitWidth: snapBtnLbl.implicitWidth + 14
                height: 24
                radius: Config.cornerRadius
                color: Config.desktopGridSnap ? Theme.alpha(Theme.primary, 0.2) : (snapPM.containsMouse ? Theme.surface_variant : "transparent")
                border.width: 1
                border.color: Config.desktopGridSnap ? Theme.primary : Theme.outline_variant
                Text {
                    id: snapBtnLbl
                    anchors.centerIn: parent
                    text: Config.desktopGridSnap ? "󰋁 Snap: On" : "󰋁 Snap: Off"
                    color: Config.desktopGridSnap ? Theme.primary : Theme.on_surface_variant
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    font.bold: Config.desktopGridSnap
                }
                MouseArea {
                    id: snapPM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: Config.set("desktopGridSnap", !Config.desktopGridSnap)
                }
            }

            Rectangle {
                implicitWidth: resetBtnLbl.implicitWidth + 14
                height: 24
                radius: Config.cornerRadius
                color: resetPM.containsMouse ? Theme.alpha(Theme.error, 0.2) : "transparent"
                border.width: 1
                border.color: Theme.outline_variant
                Text {
                    id: resetBtnLbl
                    anchors.centerIn: parent
                    text: "󰑐 Reset"
                    color: resetPM.containsMouse ? Theme.error : Theme.on_surface_variant
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                }
                MouseArea {
                    id: resetPM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        Config.resetDesktopLayout();
                        Notify.status("Widget layout reset");
                    }
                }
            }
        }

        Rectangle {
            visible: !view.isEditing
            Layout.fillWidth: true
            height: 1
            color: Theme.outline_variant
        }

        // ---- Main Scrollable Content
        Flickable {
            visible: !view.isEditing
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentWidth: width
            contentHeight: listCol.implicitHeight
            boundsBehavior: Flickable.StopAtBounds
            clip: true

            ColumnLayout {
                id: listCol
                width: parent.width
                spacing: 12

                // ---- Dedicated Folders Add Bar (only shown on the Folders tab)
                ColumnLayout {
                    visible: view.activeCategory === "Folders"
                    Layout.fillWidth: true
                    spacing: 8

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Repeater {
                            model: view.folderPresets
                            delegate: Rectangle {
                                id: preChip
                                required property var modelData
                                readonly property bool pinned: view.isPresetPinned(modelData.path)

                                width: preRow.implicitWidth + 14
                                height: 28
                                radius: Config.cornerRadius
                                color: pinned
                                       ? Theme.alpha(Theme.primary, 0.16)
                                       : (preM.containsMouse ? Theme.surface_variant : Theme.alpha(Theme.surface_variant, 0.45))
                                border.width: 1
                                border.color: pinned ? Theme.alpha(Theme.primary, 0.5) : Theme.outline_variant

                                Row {
                                    id: preRow
                                    anchors.centerIn: parent
                                    spacing: 5
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: preChip.modelData.icon
                                        color: preChip.pinned ? Theme.primary : Theme.on_surface_variant
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 12
                                    }
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: preChip.modelData.label
                                        color: preChip.pinned ? Theme.foreground : Theme.on_surface_variant
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 10
                                        font.bold: preChip.pinned
                                    }
                                }

                                MouseArea {
                                    id: preM
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: view.togglePresetFolder(preChip.modelData)
                                }
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            height: 28
                            radius: Config.cornerRadius
                            color: Theme.alpha(Theme.surface_variant, 0.55)
                            border.width: 1
                            border.color: customFolderIn.activeFocus ? Theme.primary : Theme.outline_variant

                            TextInput {
                                id: customFolderIn
                                anchors.fill: parent
                                anchors.leftMargin: 8
                                anchors.rightMargin: 8
                                verticalAlignment: Text.AlignVCenter
                                color: Theme.foreground
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                selectByMouse: true
                                clip: true
                                onAccepted: view.submitCustomFolder()

                                Text {
                                    anchors.fill: parent
                                    verticalAlignment: Text.AlignVCenter
                                    visible: parent.text.length === 0
                                    text: "Add ~/path…"
                                    color: Theme.outline
                                    font: parent.font
                                }
                            }
                        }

                        Rectangle {
                            width: browseAddRow.implicitWidth + 12
                            height: 28
                            radius: Config.cornerRadius
                            color: browseAddM.containsMouse ? Theme.primary : Theme.surface_variant
                            border.width: 1
                            border.color: browseAddM.containsMouse ? Theme.primary : Theme.outline_variant

                            Row {
                                id: browseAddRow
                                anchors.centerIn: parent
                                spacing: 4
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "󰉋"
                                    color: browseAddM.containsMouse ? Theme.on_primary : Theme.primary
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 12
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "Browse"
                                    color: browseAddM.containsMouse ? Theme.on_primary : Theme.foreground
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 10
                                    font.bold: true
                                }
                            }

                            MouseArea {
                                id: browseAddM
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: view.openNativeFolderPicker("addFolder", "Add Folder to Desktop", "Add to Desktop", false, customFolderIn.text)
                            }
                        }

                        Rectangle {
                            width: 30
                            height: 28
                            radius: Config.cornerRadius
                            color: addFM.containsMouse ? Theme.primary : Theme.alpha(Theme.primary, 0.16)
                            border.width: 1
                            border.color: Theme.alpha(Theme.primary, 0.5)

                            Text {
                                anchors.centerIn: parent
                                text: "+"
                                color: addFM.containsMouse ? Theme.on_primary : Theme.primary
                                font.bold: true
                                font.pixelSize: 14
                            }

                            MouseArea {
                                id: addFM
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: view.submitCustomFolder()
                            }
                        }
                    }
                }

                // ---- Widgets 2-Column Grid (Primary Focus)
                GridLayout {
                    visible: view.filteredWidgets.length > 0
                    Layout.fillWidth: true
                    columns: 2
                    columnSpacing: 10
                    rowSpacing: 10

                    Repeater {
                        model: view.filteredWidgets
                        delegate: Rectangle {
                            id: wCard
                            required property var modelData
                            readonly property var cfg: view.widgetState(modelData.id)
                            readonly property bool isOn: !!cfg.enabled
                            readonly property bool isExp: !!cfg.expanded
                            readonly property bool configurable: !!modelData.hasSettings

                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            implicitHeight: wCol.implicitHeight + 20
                            radius: Config.cornerRadius
                            color: isOn
                                   ? Theme.alpha(Theme.surface_variant, wCardMouse.containsMouse ? 0.85 : 0.68)
                                   : Theme.alpha(Theme.surface_variant, wCardMouse.containsMouse ? 0.50 : 0.28)
                            border.width: 1
                            border.color: isOn ? Theme.alpha(Theme.primary, 0.40) : Theme.outline_variant

                            Behavior on color { ColorAnimation { duration: 100 } }
                            Behavior on border.color { ColorAnimation { duration: 100 } }

                            // Clicking the card body toggles the widget
                            MouseArea {
                                id: wCardMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: Config.toggleWidget(wCard.modelData.id)
                            }

                            ColumnLayout {
                                id: wCol
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.margins: 10
                                spacing: 7

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 10

                                    Rectangle {
                                        Layout.preferredWidth: 32
                                        Layout.preferredHeight: 32
                                        radius: Config.cornerRadius
                                        color: wCard.isOn
                                               ? Theme.alpha(Theme.primary, 0.16)
                                               : Theme.alpha(Theme.foreground, 0.05)

                                        Text {
                                            anchors.centerIn: parent
                                            text: wCard.modelData.icon
                                            color: wCard.isOn ? Theme.primary : Theme.on_surface_variant
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 16
                                        }
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 1

                                        Text {
                                            Layout.fillWidth: true
                                            text: wCard.modelData.name
                                            color: Theme.foreground
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.fontSizeSmall
                                            font.bold: true
                                            elide: Text.ElideRight
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            text: wCard.modelData.category + (wCard.isOn ? (wCard.isExp ? " · Expanded" : " · Compact") : "")
                                            color: wCard.isOn ? Theme.primary : Theme.outline
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 9
                                            elide: Text.ElideRight
                                        }
                                    }

                                    // Ghost settings button (only for configurable widgets)
                                    Rectangle {
                                        visible: wCard.configurable
                                        width: 24
                                        height: 24
                                        radius: Config.cornerRadius
                                        color: penM.containsMouse ? Theme.alpha(Theme.primary, 0.20) : "transparent"

                                        Text {
                                            anchors.centerIn: parent
                                            text: "󰏫"
                                            color: penM.containsMouse ? Theme.primary : Theme.on_surface_variant
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 12
                                        }

                                        MouseArea {
                                            id: penM
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: view.openWidgetSettings(wCard.modelData.id)
                                        }
                                    }

                                    // Ghost compact/expand button (only when enabled)
                                    Rectangle {
                                        visible: wCard.isOn
                                        width: 24
                                        height: 24
                                        radius: Config.cornerRadius
                                        color: expM.containsMouse ? Theme.alpha(Theme.foreground, 0.10) : "transparent"

                                        Text {
                                            anchors.centerIn: parent
                                            text: wCard.isExp ? "󰊔" : "󰊓"
                                            color: expM.containsMouse ? Theme.foreground : Theme.on_surface_variant
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 12
                                        }

                                        MouseArea {
                                            id: expM
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                const def = Config.defaultWidgetConfig(wCard.modelData.id);
                                                const nextE = !wCard.isExp;
                                                Config.updateWidget(wCard.modelData.id, {
                                                    expanded: nextE,
                                                    width: nextE ? def.expandedWidth : def.compactWidth,
                                                    height: nextE ? def.expandedHeight : def.compactHeight
                                                });
                                            }
                                        }
                                    }

                                    ToggleSwitch {
                                        checked: wCard.isOn
                                        onToggled: Config.toggleWidget(wCard.modelData.id)
                                    }
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: wCard.modelData.desc
                                    wrapMode: Text.Wrap
                                    maximumLineCount: 2
                                    elide: Text.ElideRight
                                    color: Theme.alpha(Theme.on_surface_variant, 0.88)
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 10
                                }
                            }
                        }
                    }
                }

                // ---- Folders 2-Column Grid (Folders tab, Active tab, or matching search)
                ColumnLayout {
                    visible: view.filteredFolders.length > 0
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        visible: view.activeCategory !== "Folders"
                        text: "PINNED FOLDERS"
                        color: Theme.on_surface_variant
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        font.bold: true
                        font.letterSpacing: 0.6
                    }

                    GridLayout {
                        Layout.fillWidth: true
                        columns: 2
                        columnSpacing: 10
                        rowSpacing: 8

                        Repeater {
                            model: view.filteredFolders
                            delegate: Rectangle {
                                id: fCard
                                required property var modelData
                                readonly property bool isOn: !!modelData.enabled

                                Layout.fillWidth: true
                                Layout.preferredWidth: 1
                                implicitHeight: 54
                                radius: Config.cornerRadius
                                color: isOn ? Theme.alpha(Theme.surface_variant, 0.68) : Theme.alpha(Theme.surface_variant, 0.28)
                                border.width: 1
                                border.color: isOn ? Theme.alpha(Theme.primary, 0.40) : Theme.outline_variant

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 10
                                    spacing: 8

                                    Rectangle {
                                        Layout.preferredWidth: 30
                                        Layout.preferredHeight: 30
                                        radius: Config.cornerRadius
                                        color: fCard.isOn ? Theme.alpha(Theme.primary, 0.16) : Theme.alpha(Theme.foreground, 0.05)

                                        Text {
                                            anchors.centerIn: parent
                                            text: String(fCard.modelData.icon || "󰉋")
                                            color: fCard.isOn ? Theme.primary : Theme.on_surface_variant
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 15
                                        }
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 1
                                        Text {
                                            Layout.fillWidth: true
                                            text: String(fCard.modelData.label || "Folder")
                                            color: Theme.foreground
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.fontSizeSmall
                                            font.bold: true
                                            elide: Text.ElideRight
                                        }
                                        Text {
                                            Layout.fillWidth: true
                                            text: Config.tildePath(fCard.modelData.path)
                                            color: Theme.on_surface_variant
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 9
                                            elide: Text.ElideMiddle
                                        }
                                    }

                                    Rectangle {
                                        width: 24; height: 24; radius: Config.cornerRadius
                                        color: fPenM.containsMouse ? Theme.alpha(Theme.primary, 0.20) : "transparent"
                                        Text {
                                            anchors.centerIn: parent
                                            text: "󰏫"
                                            color: fPenM.containsMouse ? Theme.primary : Theme.on_surface_variant
                                            font.family: Theme.fontFamily; font.pixelSize: 12
                                        }
                                        MouseArea {
                                            id: fPenM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onClicked: view.openFolderSettings(fCard.modelData.id)
                                        }
                                    }

                                    ToggleSwitch {
                                        checked: fCard.isOn
                                        onToggled: Config.updateDesktopFolder(fCard.modelData.id, { enabled: !fCard.isOn })
                                    }

                                    Rectangle {
                                        width: 22; height: 22; radius: Config.cornerRadius
                                        color: fDelM.containsMouse ? Theme.alpha(Theme.error, 0.20) : "transparent"
                                        Text {
                                            anchors.centerIn: parent
                                            text: "󰆴"
                                            color: fDelM.containsMouse ? Theme.error : Theme.outline
                                            font.family: Theme.fontFamily; font.pixelSize: 12
                                        }
                                        MouseArea {
                                            id: fDelM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onClicked: Config.removeDesktopFolder(fCard.modelData.id)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // Calm empty state
                Item {
                    visible: view.filteredWidgets.length === 0 && view.filteredFolders.length === 0
                    Layout.fillWidth: true
                    Layout.preferredHeight: 160

                    Column {
                        anchors.centerIn: parent
                        spacing: 6
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: view.activeCategory === "Folders" ? "󰉋" : "󰕮"
                            color: Theme.outline
                            font.family: Theme.fontFamily
                            font.pixelSize: 28
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: view.activeCategory === "Active"
                                  ? "No widgets or folders enabled"
                                  : (view.activeCategory === "Folders" ? "No desktop folders pinned" : "No matching widgets")
                            color: Theme.on_surface_variant
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                        }
                    }
                }
            }
        }

        // ---- Inline Settings Editor View (opened via pen icon 󰏫)
        Rectangle {
            visible: view.isEditing
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: Config.cornerRadius
            color: Theme.alpha(Theme.surface_variant, 0.45)
            border.width: 1
            border.color: Theme.outline_variant

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 14
                spacing: 12

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    Rectangle {
                        width: backLbl.implicitWidth + 16
                        height: 26
                        radius: Config.cornerRadius
                        color: backM.containsMouse ? Theme.alpha(Theme.primary, 0.18) : Theme.surface
                        border.width: 1
                        border.color: Theme.outline_variant

                        Text {
                            id: backLbl
                            anchors.centerIn: parent
                            text: "󰁍 Back"
                            color: Theme.primary
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                            font.bold: true
                        }
                        MouseArea {
                            id: backM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: view.closeEditor()
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        text: {
                            if (view.editingTarget.indexOf("folder:") === 0) return "Desktop Folder Settings";
                            const meta = Catalog.byId(view.editingTarget);
                            return meta ? (meta.name + " Settings") : "Widget Settings";
                        }
                        color: Theme.foreground
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeLarge
                        font.bold: true
                    }
                }

                Rectangle { Layout.fillWidth: true; height: 1; color: Theme.outline_variant }

                // 1. Weather Settings
                ColumnLayout {
                    visible: view.editingTarget === "weather"
                    Layout.fillWidth: true; spacing: 10
                    Text { text: "City / Location (leave blank for automatic IP detection)"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall }
                    RowLayout {
                        Layout.fillWidth: true; spacing: 8
                        Rectangle {
                            Layout.fillWidth: true; height: 32; radius: Config.cornerRadius; color: Theme.surface; border.width: 1; border.color: Theme.outline_variant
                            TextInput { id: wCityIn; anchors.fill: parent; anchors.margins: 8; verticalAlignment: Text.AlignVCenter; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSize; selectByMouse: true }
                        }
                        Rectangle {
                            width: 72; height: 32; radius: Config.cornerRadius; color: Theme.primary
                            Text { anchors.centerIn: parent; text: "Save"; color: Theme.on_primary; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { Config.set("desktopWeatherCity", wCityIn.text.trim()); Notify.status("Weather location saved"); } }
                        }
                    }
                    RowLayout {
                        spacing: 8
                        Text { text: "Temperature units:"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall }
                        Rectangle {
                            width: 48; height: 28; radius: Config.cornerRadius; color: Config.desktopWeatherUnits === "c" ? Theme.primary : Theme.surface; border.width: 1; border.color: Theme.outline_variant
                            Text { anchors.centerIn: parent; text: "°C"; color: Config.desktopWeatherUnits === "c" ? Theme.on_primary : Theme.foreground; font.bold: true }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Config.set("desktopWeatherUnits", "c") }
                        }
                        Rectangle {
                            width: 48; height: 28; radius: Config.cornerRadius; color: Config.desktopWeatherUnits === "f" ? Theme.primary : Theme.surface; border.width: 1; border.color: Theme.outline_variant
                            Text { anchors.centerIn: parent; text: "°F"; color: Config.desktopWeatherUnits === "f" ? Theme.on_primary : Theme.foreground; font.bold: true }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Config.set("desktopWeatherUnits", "f") }
                        }
                    }
                }

                // 2. Pomodoro Settings
                ColumnLayout {
                    visible: view.editingTarget === "pomodoro"
                    Layout.fillWidth: true; spacing: 10
                    Text { text: "Timer durations (minutes)"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall }
                    RowLayout {
                        Layout.fillWidth: true; spacing: 10
                        ColumnLayout {
                            Layout.fillWidth: true; spacing: 4
                            Text { text: "Focus"; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10 }
                            Rectangle { Layout.fillWidth: true; height: 32; radius: Config.cornerRadius; color: Theme.surface; border.width: 1; border.color: Theme.outline_variant; TextInput { id: pFocusIn; anchors.fill: parent; anchors.margins: 8; verticalAlignment: Text.AlignVCenter; color: Theme.foreground; font.family: Theme.fontFamily } }
                        }
                        ColumnLayout {
                            Layout.fillWidth: true; spacing: 4
                            Text { text: "Short Break"; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10 }
                            Rectangle { Layout.fillWidth: true; height: 32; radius: Config.cornerRadius; color: Theme.surface; border.width: 1; border.color: Theme.outline_variant; TextInput { id: pShortIn; anchors.fill: parent; anchors.margins: 8; verticalAlignment: Text.AlignVCenter; color: Theme.foreground; font.family: Theme.fontFamily } }
                        }
                        ColumnLayout {
                            Layout.fillWidth: true; spacing: 4
                            Text { text: "Long Break"; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10 }
                            Rectangle { Layout.fillWidth: true; height: 32; radius: Config.cornerRadius; color: Theme.surface; border.width: 1; border.color: Theme.outline_variant; TextInput { id: pLongIn; anchors.fill: parent; anchors.margins: 8; verticalAlignment: Text.AlignVCenter; color: Theme.foreground; font.family: Theme.fontFamily } }
                        }
                    }
                    Rectangle {
                        width: 110; height: 30; radius: Config.cornerRadius; color: Theme.primary
                        Text { anchors.centerIn: parent; text: "Save Durations"; color: Theme.on_primary; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true }
                        MouseArea {
                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                Config.setWidgetData("pomodoro_cfg", {
                                    focus: Math.max(1, parseInt(pFocusIn.text) || 25),
                                    shortBreak: Math.max(1, parseInt(pShortIn.text) || 5),
                                    longBreak: Math.max(1, parseInt(pLongIn.text) || 15)
                                });
                                Notify.status("Pomodoro durations saved");
                            }
                        }
                    }
                }

                // 3. Habits Settings
                ColumnLayout {
                    visible: view.editingTarget === "habits"
                    Layout.fillWidth: true; spacing: 10
                    Text { text: "Habit names (comma-separated, up to 6)"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall }
                    Rectangle {
                        Layout.fillWidth: true; height: 34; radius: Config.cornerRadius; color: Theme.surface; border.width: 1; border.color: Theme.outline_variant
                        TextInput { id: habitsIn; anchors.fill: parent; anchors.margins: 8; verticalAlignment: Text.AlignVCenter; color: Theme.foreground; font.family: Theme.fontFamily; selectByMouse: true }
                    }
                    Rectangle {
                        width: 100; height: 30; radius: Config.cornerRadius; color: Theme.primary
                        Text { anchors.centerIn: parent; text: "Save Habits"; color: Theme.on_primary; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true }
                        MouseArea {
                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                const arr = habitsIn.text.split(",").map(s => s.trim()).filter(s => s.length > 0).slice(0, 6);
                                if (arr.length > 0) {
                                    Config.setWidgetData("habits_names", arr);
                                    Notify.status("Habits updated");
                                }
                            }
                        }
                    }
                }

                // 4. Countdown Settings
                ColumnLayout {
                    visible: view.editingTarget === "countdown"
                    Layout.fillWidth: true; spacing: 10
                    Text { text: "Event Title & Target Date (YYYY-MM-DD)"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall }
                    RowLayout {
                        Layout.fillWidth: true; spacing: 8
                        Rectangle { Layout.fillWidth: true; height: 32; radius: Config.cornerRadius; color: Theme.surface; border.width: 1; border.color: Theme.outline_variant; TextInput { id: cdLabelIn; anchors.fill: parent; anchors.margins: 8; verticalAlignment: Text.AlignVCenter; color: Theme.foreground; font.family: Theme.fontFamily; selectByMouse: true } }
                        Rectangle { Layout.preferredWidth: 130; height: 32; radius: Config.cornerRadius; color: Theme.surface; border.width: 1; border.color: Theme.outline_variant; TextInput { id: cdDateIn; anchors.fill: parent; anchors.margins: 8; verticalAlignment: Text.AlignVCenter; color: Theme.foreground; font.family: Theme.fontFamily; selectByMouse: true } }
                        Rectangle {
                            width: 72; height: 32; radius: Config.cornerRadius; color: Theme.primary
                            Text { anchors.centerIn: parent; text: "Save"; color: Theme.on_primary; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true }
                            MouseArea {
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (/^\d{4}-\d{2}-\d{2}$/.test(cdDateIn.text.trim())) {
                                        Config.setWidgetData("countdown", { label: cdLabelIn.text.trim() || "Target", targetIso: cdDateIn.text.trim() });
                                        Notify.status("Countdown updated");
                                    }
                                }
                            }
                        }
                    }
                }

                // 5. Git Repo Settings
                ColumnLayout {
                    visible: view.editingTarget === "git"
                    Layout.fillWidth: true; spacing: 10
                    Text { text: "Local Git Repository Path"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall }
                    RowLayout {
                        Layout.fillWidth: true; spacing: 8
                        Rectangle { Layout.fillWidth: true; height: 32; radius: Config.cornerRadius; color: Theme.surface; border.width: 1; border.color: Theme.outline_variant; TextInput { id: gitRepoIn; anchors.fill: parent; anchors.margins: 8; verticalAlignment: Text.AlignVCenter; color: Theme.foreground; font.family: Theme.fontFamily; selectByMouse: true } }
                        Rectangle {
                            width: gitPickRow.implicitWidth + 14; height: 32; radius: Config.cornerRadius
                            color: gitPickM.containsMouse ? Theme.primary : Theme.surface_variant
                            border.width: 1; border.color: gitPickM.containsMouse ? Theme.primary : Theme.outline_variant
                            Row {
                                id: gitPickRow; anchors.centerIn: parent; spacing: 5
                                Text { text: "󰉋"; color: gitPickM.containsMouse ? Theme.on_primary : Theme.primary; font.family: Theme.fontFamily; font.pixelSize: 13 }
                                Text { text: "Browse"; color: gitPickM.containsMouse ? Theme.on_primary : Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true }
                            }
                            MouseArea {
                                id: gitPickM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: view.openNativeFolderPicker("gitRepo", "Select Git Repository Folder", "Select", true, gitRepoIn.text)
                            }
                        }
                        Rectangle {
                            width: 72; height: 32; radius: Config.cornerRadius; color: Theme.primary
                            Text { anchors.centerIn: parent; text: "Save"; color: Theme.on_primary; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { Config.setWidgetData("git_repo", gitRepoIn.text.trim()); Notify.status("Git repo path updated"); } }
                        }
                    }
                }

                // 6. Hydration Settings
                ColumnLayout {
                    visible: view.editingTarget === "water"
                    Layout.fillWidth: true; spacing: 10
                    Text { text: "Daily Hydration Goal (number of 250ml glasses)"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall }
                    RowLayout {
                        spacing: 8
                        Rectangle { Layout.preferredWidth: 100; height: 32; radius: Config.cornerRadius; color: Theme.surface; border.width: 1; border.color: Theme.outline_variant; TextInput { id: waterGoalIn; anchors.fill: parent; anchors.margins: 8; verticalAlignment: Text.AlignVCenter; color: Theme.foreground; font.family: Theme.fontFamily; selectByMouse: true } }
                        Rectangle {
                            width: 72; height: 32; radius: Config.cornerRadius; color: Theme.primary
                            Text { anchors.centerIn: parent; text: "Save"; color: Theme.on_primary; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { Config.setWidgetData("water_goal", Math.max(1, Math.min(20, parseInt(waterGoalIn.text) || 8))); Notify.status("Hydration goal updated"); } }
                        }
                    }
                }

                // 7. Desktop Folder Settings (Label, Path, Icon Picker, Color Picker)
                ColumnLayout {
                    id: folderSettingsBox
                    visible: view.editingTarget.indexOf("folder:") === 0
                    readonly property string fid: visible ? view.editingTarget.slice(7) : ""
                    readonly property var folderObj: visible ? view.findFolderById(fid) : null
                    Layout.fillWidth: true; spacing: 10

                    RowLayout {
                        Layout.fillWidth: true; spacing: 8
                        Rectangle { Layout.preferredWidth: 160; height: 30; radius: Config.cornerRadius; color: Theme.surface; border.width: 1; border.color: Theme.outline_variant; TextInput { id: fLabelIn; anchors.fill: parent; anchors.margins: 6; verticalAlignment: Text.AlignVCenter; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; selectByMouse: true } }
                        Rectangle { Layout.fillWidth: true; height: 30; radius: Config.cornerRadius; color: Theme.surface; border.width: 1; border.color: Theme.outline_variant; TextInput { id: fPathIn; anchors.fill: parent; anchors.margins: 6; verticalAlignment: Text.AlignVCenter; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; selectByMouse: true } }
                        Rectangle {
                            width: fPickRow.implicitWidth + 14; height: 30; radius: Config.cornerRadius
                            color: fPickM.containsMouse ? Theme.primary : Theme.surface_variant
                            border.width: 1; border.color: fPickM.containsMouse ? Theme.primary : Theme.outline_variant
                            Row {
                                id: fPickRow; anchors.centerIn: parent; spacing: 5
                                Text { text: "󰉋"; color: fPickM.containsMouse ? Theme.on_primary : Theme.primary; font.family: Theme.fontFamily; font.pixelSize: 13 }
                                Text { text: "Browse"; color: fPickM.containsMouse ? Theme.on_primary : Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true }
                            }
                            MouseArea {
                                id: fPickM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: view.openNativeFolderPicker("editFolder", "Select Folder", "Select", true, fPathIn.text)
                            }
                        }
                        Rectangle {
                            width: 64; height: 30; radius: Config.cornerRadius; color: Theme.primary
                            Text { anchors.centerIn: parent; text: "Save"; color: Theme.on_primary; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true }
                            MouseArea {
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (!folderSettingsBox.fid) return;
                                    Config.updateDesktopFolder(folderSettingsBox.fid, {
                                        label: fLabelIn.text.trim() || "Folder",
                                        path: Config.expandHome(fPathIn.text.trim() || "~/Desktop")
                                    });
                                    Notify.status("Folder updated");
                                }
                            }
                        }
                    }

                    Text { text: "Choose Folder Icon"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true }
                    GridLayout {
                        Layout.fillWidth: true
                        columns: 8; columnSpacing: 6; rowSpacing: 6
                        Repeater {
                            model: Catalog.FOLDER_ICONS
                            delegate: Rectangle {
                                required property var modelData
                                readonly property bool sel: !!folderSettingsBox.folderObj && folderSettingsBox.folderObj.icon === modelData.glyph
                                Layout.fillWidth: true; height: 36; radius: Config.cornerRadius
                                color: sel ? Theme.alpha(Theme.primary, 0.25) : Theme.surface
                                border.width: 1; border.color: sel ? Theme.primary : Theme.outline_variant
                                Text { anchors.centerIn: parent; text: parent.modelData.glyph; color: parent.sel ? Theme.primary : Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 18 }
                                MouseArea {
                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: if (folderSettingsBox.fid) Config.updateDesktopFolder(folderSettingsBox.fid, { icon: parent.modelData.glyph })
                                }
                            }
                        }
                    }

                    Text { text: "Choose Folder Accent Color"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true }
                    RowLayout {
                        spacing: 8
                        Repeater {
                            model: Catalog.FOLDER_COLORS
                            delegate: Rectangle {
                                required property string modelData
                                readonly property color cVal: Catalog.resolveFolderColor(modelData)
                                readonly property bool sel: !!folderSettingsBox.folderObj
                                    && Catalog.resolveFolderColor(folderSettingsBox.folderObj.colorKey).toLowerCase() === modelData.toLowerCase()
                                width: 26; height: 26; radius: Config.cornerRadius
                                color: cVal
                                border.width: sel ? 2 : 1; border.color: sel ? Theme.foreground : Theme.outline_variant
                                MouseArea {
                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: if (folderSettingsBox.fid) Config.updateDesktopFolder(folderSettingsBox.fid, { colorKey: parent.modelData })
                                }
                            }
                        }
                    }
                }

                // 8. Generic Schema-Driven Widget Settings Editor
                Flickable {
                    visible: view.editingSchema.length > 0
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    contentWidth: width
                    contentHeight: schemaCol.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    ColumnLayout {
                        id: schemaCol
                        width: parent.width
                        spacing: 12

                        Repeater {
                            model: view.editingSchema
                            delegate: ColumnLayout {
                                id: sField
                                required property var modelData
                                Layout.fillWidth: true
                                spacing: 6

                                RowLayout {
                                    Layout.fillWidth: true
                                    visible: sField.modelData.type === "toggle"

                                    Text {
                                        Layout.fillWidth: true
                                        text: sField.modelData.label
                                        color: Theme.foreground
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSizeSmall
                                    }

                                    ToggleSwitch {
                                        checked: !!(view.schemaDraft && view.schemaDraft.hasOwnProperty(sField.modelData.key)
                                                    ? view.schemaDraft[sField.modelData.key]
                                                    : sField.modelData.fallback)
                                        onToggled: view.updateSchemaField(sField.modelData.key, !checked, true)
                                    }
                                }

                                Text {
                                    visible: sField.modelData.type !== "toggle"
                                    text: sField.modelData.label
                                    color: Theme.on_surface_variant
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeSmall
                                }

                                Rectangle {
                                    visible: sField.modelData.type === "text" || sField.modelData.type === "number"
                                    Layout.fillWidth: true
                                    height: 32
                                    radius: Config.cornerRadius
                                    color: Theme.surface
                                    border.width: 1
                                    border.color: sfInput.activeFocus ? Theme.primary : Theme.outline_variant

                                    TextInput {
                                        id: sfInput
                                        anchors.fill: parent
                                        anchors.margins: 8
                                        verticalAlignment: Text.AlignVCenter
                                        color: Theme.foreground
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSize
                                        selectByMouse: true
                                        clip: true
                                        text: String(view.schemaDraft && view.schemaDraft.hasOwnProperty(sField.modelData.key)
                                                     ? view.schemaDraft[sField.modelData.key]
                                                     : (sField.modelData.fallback !== undefined ? sField.modelData.fallback : ""))
                                        onTextEdited: view.updateSchemaField(sField.modelData.key, text, false)
                                        onAccepted: view.saveSchemaDraft(true)
                                    }
                                }

                                Flow {
                                    visible: sField.modelData.type === "choice"
                                    Layout.fillWidth: true
                                    spacing: 6

                                    Repeater {
                                        model: Array.isArray(sField.modelData.choices) ? sField.modelData.choices : []
                                        delegate: Rectangle {
                                            id: chBtn
                                            required property string modelData
                                            readonly property bool sel: String(view.schemaDraft && view.schemaDraft.hasOwnProperty(sField.modelData.key)
                                                                               ? view.schemaDraft[sField.modelData.key]
                                                                               : sField.modelData.fallback) === modelData
                                            height: 28
                                            width: chLbl.implicitWidth + 18
                                            radius: Config.cornerRadius
                                            color: sel ? Theme.primary : Theme.surface
                                            border.width: 1
                                            border.color: sel ? Theme.primary : Theme.outline_variant

                                            Text {
                                                id: chLbl
                                                anchors.centerIn: parent
                                                text: chBtn.modelData
                                                color: chBtn.sel ? Theme.on_primary : Theme.foreground
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 10
                                                font.bold: chBtn.sel
                                            }

                                            MouseArea {
                                                anchors.fill: parent
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: view.updateSchemaField(sField.modelData.key, chBtn.modelData, true)
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Rectangle {
                                width: 112
                                height: 32
                                radius: Config.cornerRadius
                                color: saveSchemaM.containsMouse ? Qt.lighter(Theme.primary, 1.1) : Theme.primary
                                Text {
                                    anchors.centerIn: parent
                                    text: "Save Settings"
                                    color: Theme.on_primary
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 10
                                    font.bold: true
                                }
                                MouseArea {
                                    id: saveSchemaM
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: view.saveSchemaDraft(true)
                                }
                            }

                            Rectangle {
                                width: 96
                                height: 32
                                radius: Config.cornerRadius
                                color: defSchemaM.containsMouse ? Theme.surface_variant : Theme.surface
                                border.width: 1
                                border.color: Theme.outline_variant
                                Text {
                                    anchors.centerIn: parent
                                    text: "Defaults"
                                    color: Theme.on_surface_variant
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 10
                                }
                                MouseArea {
                                    id: defSchemaM
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        const defs = {};
                                        for (let i = 0; i < view.editingSchema.length; i++) {
                                            defs[view.editingSchema[i].key] = view.editingSchema[i].fallback;
                                        }
                                        view.schemaDraft = defs;
                                        view.saveSchemaDraft(true);
                                    }
                                }
                            }
                        }
                    }
                }

                Item { Layout.fillHeight: true; visible: view.editingSchema.length === 0 }
            }
        }
    }
}
