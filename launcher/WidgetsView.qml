import QtQuick
import QtQuick.Layouts
import Quickshell
import "../popups"
import "../widgets/WidgetCatalog.js" as Catalog
import ".."

// Integrated Widgets & Desktop Folders manager inside Launcher's 760x520 frame.
// Displays a pen icon (󰏫) on every widget or folder with configurable settings.
Item {
    id: view

    property string searchQuery: ""
    property string activeCategory: "All"
    // Non-empty when editing settings for a widget id (e.g. "weather") or folder ("folder:<id>")
    property string editingTarget: ""

    readonly property bool isEditing: editingTarget.length > 0

    readonly property var folderPresets: [
        { label: "Desktop",   path: Config.homeDir + "/Desktop",   icon: "󰟀" },
        { label: "Documents", path: Config.homeDir + "/Documents", icon: "󰈙" },
        { label: "Downloads", path: Config.homeDir + "/Downloads", icon: "󰉍" },
        { label: "Pictures",  path: Config.homeDir + "/Pictures",  icon: "󰉏" },
        { label: "Projects",  path: Config.homeDir + "/Projects",  icon: "󰲂" }
    ]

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

    readonly property var filteredFolders: {
        const _rev = Config.desktopLayoutRevision;
        const list = Array.isArray(Config.desktopFolders) ? Config.desktopFolders : [];
        if (activeCategory !== "All" && activeCategory !== "Folders" && activeCategory !== "Active") return [];
        const q = searchQuery.trim().toLowerCase();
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
        anchors.margins: 10
        spacing: 8

        // ---- Top Controls & Category Bar (hidden while editing a specific widget's settings)
        ColumnLayout {
            visible: !view.isEditing
            Layout.fillWidth: true
            spacing: 7

            // Compact global toggles row
            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                // Desktop widgets master visibility
                Rectangle {
                    width: mRow.implicitWidth + 14; height: 24; radius: 0
                    color: Config.desktopWidgetsEnabled ? Theme.alpha(Theme.primary, 0.18) : Theme.surface_variant
                    border.width: 1; border.color: Config.desktopWidgetsEnabled ? Theme.primary : Theme.outline_variant
                    Row {
                        id: mRow; anchors.centerIn: parent; spacing: 5
                        Text { text: Config.desktopWidgetsEnabled ? "󰈈" : "󰈉"; color: Config.desktopWidgetsEnabled ? Theme.primary : Theme.outline; font.family: Theme.fontFamily; font.pixelSize: 11 }
                        Text { text: Config.desktopWidgetsEnabled ? "Widgets On" : "Widgets Off"; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10 }
                    }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Config.set("desktopWidgetsEnabled", !Config.desktopWidgetsEnabled) }
                }

                // Hide/show bottom-right desktop "Widgets" button
                Rectangle {
                    width: bRow.implicitWidth + 14; height: 24; radius: 0
                    color: Config.showDesktopWidgetsButton ? Theme.alpha(Theme.secondary, 0.16) : Theme.surface_variant
                    border.width: 1; border.color: Config.showDesktopWidgetsButton ? Theme.secondary : Theme.outline_variant
                    Row {
                        id: bRow; anchors.centerIn: parent; spacing: 5
                        Text { text: "󰕮"; color: Config.showDesktopWidgetsButton ? Theme.secondary : Theme.outline; font.family: Theme.fontFamily; font.pixelSize: 11 }
                        Text { text: Config.showDesktopWidgetsButton ? "Desk Btn: Shown" : "Desk Btn: Hidden"; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10 }
                    }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Config.set("showDesktopWidgetsButton", !Config.showDesktopWidgetsButton) }
                }

                // Auto-hide top bar toggle
                Rectangle {
                    width: aRow.implicitWidth + 14; height: 24; radius: 0
                    color: Config.autoHideBar ? Theme.alpha(Theme.color6, 0.18) : Theme.surface_variant
                    border.width: 1; border.color: Config.autoHideBar ? Theme.color6 : Theme.outline_variant
                    Row {
                        id: aRow; anchors.centerIn: parent; spacing: 5
                        Text { text: "󰘔"; color: Config.autoHideBar ? Theme.color6 : Theme.outline; font.family: Theme.fontFamily; font.pixelSize: 11 }
                        Text { text: Config.autoHideBar ? "Bar: Auto-Hide" : "Bar: Pinned"; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10 }
                    }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Config.set("autoHideBar", !Config.autoHideBar) }
                }

                Item { Layout.fillWidth: true }

                Rectangle {
                    width: rstRow.implicitWidth + 12; height: 24; radius: 0
                    color: rstM.containsMouse ? Theme.surface_variant : "transparent"
                    border.width: 1; border.color: Theme.outline_variant
                    Row {
                        id: rstRow; anchors.centerIn: parent; spacing: 4
                        Text { text: "󰑐"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 11 }
                        Text { text: "Reset"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 10 }
                    }
                    MouseArea { id: rstM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Config.resetDesktopLayout() }
                }
            }

            // Category filter pills
            Flickable {
                Layout.fillWidth: true
                Layout.preferredHeight: 26
                contentWidth: catStrip.implicitWidth
                contentHeight: height
                clip: true

                Row {
                    id: catStrip
                    spacing: 4
                    Repeater {
                        model: Catalog.CATEGORIES
                        delegate: Rectangle {
                            id: cPill
                            required property string modelData
                            readonly property bool sel: view.activeCategory === modelData
                            width: cLbl.implicitWidth + 14
                            height: 24
                            color: sel ? Theme.alpha(Theme.primary, 0.22) : Theme.surface_variant
                            border.width: 1
                            border.color: sel ? Theme.primary : Theme.outline_variant
                            Text {
                                id: cLbl
                                anchors.centerIn: parent
                                text: cPill.modelData
                                color: cPill.sel ? Theme.primary : Theme.on_surface_variant
                                font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: cPill.sel
                            }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: view.activeCategory = cPill.modelData }
                        }
                    }
                }
            }
        }

        // ---- Main Scrollable Listing (Widgets + Desktop Folders)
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
                spacing: 8

                // Desktop Folders quick-add bar (shown on Folders or All tab)
                ColumnLayout {
                    visible: view.activeCategory === "Folders" || (view.activeCategory === "All" && view.searchQuery.trim().length === 0)
                    Layout.fillWidth: true
                    spacing: 6

                    Text {
                        text: "DESKTOP FOLDERS  (CLICK ON DESKTOP TO OPEN IN FILES · RIGHT-CLICK OR 󰏫 TO CHANGE ICON)"
                        color: Theme.on_surface_variant
                        font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true; font.letterSpacing: 0.5
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 5

                        Repeater {
                            model: view.folderPresets
                            delegate: Rectangle {
                                id: preChip
                                required property var modelData
                                readonly property bool pinned: view.isPresetPinned(modelData.path)
                                width: preRow.implicitWidth + 12
                                height: 24
                                color: pinned ? Theme.alpha(Theme.primary, 0.2) : Theme.surface_variant
                                border.width: 1; border.color: pinned ? Theme.primary : Theme.outline_variant
                                Row {
                                    id: preRow; anchors.centerIn: parent; spacing: 4
                                    Text { text: preChip.modelData.icon; color: preChip.pinned ? Theme.primary : Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 11 }
                                    Text { text: preChip.modelData.label; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10 }
                                }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: view.togglePresetFolder(preChip.modelData) }
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true; height: 24
                            color: Theme.surface_variant
                            border.width: 1; border.color: customFolderIn.activeFocus ? Theme.primary : Theme.outline_variant
                            TextInput {
                                id: customFolderIn
                                anchors.fill: parent; anchors.leftMargin: 6; anchors.rightMargin: 6
                                verticalAlignment: Text.AlignVCenter
                                color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10
                                selectByMouse: true; clip: true
                                onAccepted: view.submitCustomFolder()
                                Text { anchors.fill: parent; verticalAlignment: Text.AlignVCenter; visible: parent.text.length === 0; text: "Add ~/path…"; color: Theme.outline; font: parent.font }
                            }
                        }

                        Rectangle {
                            width: 34; height: 24
                            color: addFM.containsMouse ? Theme.primary : Theme.alpha(Theme.primary, 0.2)
                            border.width: 1; border.color: Theme.primary
                            Text { anchors.centerIn: parent; text: "+"; color: addFM.containsMouse ? Theme.on_primary : Theme.foreground; font.bold: true }
                            MouseArea { id: addFM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: view.submitCustomFolder() }
                        }
                    }

                    // Active / configured folder rows
                    Repeater {
                        model: view.filteredFolders
                        delegate: Rectangle {
                            id: fCard
                            required property var modelData
                            Layout.fillWidth: true
                            implicitHeight: 42
                            color: Theme.alpha(Theme.surface_variant, fCard.modelData.enabled ? 0.85 : 0.42)
                            border.width: 1; border.color: fCard.modelData.enabled ? Theme.alpha(Theme.primary, 0.5) : Theme.outline_variant

                            RowLayout {
                                anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10; spacing: 10
                                Text {
                                    text: String(fCard.modelData.icon || "󰉋")
                                    color: Theme.primary
                                    font.family: Theme.fontFamily; font.pixelSize: 17
                                }
                                ColumnLayout {
                                    Layout.fillWidth: true; spacing: 0
                                    Text { text: String(fCard.modelData.label || "Folder"); color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true }
                                    Text { text: Config.tildePath(fCard.modelData.path); color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 9; elide: Text.ElideMiddle; Layout.fillWidth: true }
                                }
                                // Pen icon to edit folder icon, color & label
                                Rectangle {
                                    width: 26; height: 26
                                    color: fPenM.containsMouse ? Theme.alpha(Theme.primary, 0.25) : Theme.surface
                                    border.width: 1; border.color: fPenM.containsMouse ? Theme.primary : Theme.outline_variant
                                    Text { anchors.centerIn: parent; text: "󰏫"; color: Theme.primary; font.family: Theme.fontFamily; font.pixelSize: 12 }
                                    MouseArea {
                                        id: fPenM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                        onClicked: view.openFolderSettings(fCard.modelData.id)
                                    }
                                }
                                ToggleSwitch {
                                    checked: !!fCard.modelData.enabled
                                    onToggled: Config.updateDesktopFolder(fCard.modelData.id, { enabled: !fCard.modelData.enabled })
                                }
                                Rectangle {
                                    width: 24; height: 24
                                    color: fDelM.containsMouse ? Theme.alpha(Theme.error, 0.22) : "transparent"
                                    Text { anchors.centerIn: parent; text: "󰆴"; color: fDelM.containsMouse ? Theme.error : Theme.outline; font.family: Theme.fontFamily; font.pixelSize: 12 }
                                    MouseArea { id: fDelM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Config.removeDesktopFolder(fCard.modelData.id) }
                                }
                            }
                        }
                    }
                }

                // Widgets 2-column grid
                GridLayout {
                    visible: view.filteredWidgets.length > 0
                    Layout.fillWidth: true
                    columns: 2
                    columnSpacing: 8
                    rowSpacing: 8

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
                            implicitHeight: wCol.implicitHeight + 16
                            color: isOn ? Theme.alpha(Theme.surface_variant, 0.88) : Theme.alpha(Theme.surface_variant, 0.42)
                            border.width: 1
                            border.color: isOn ? Theme.alpha(Theme.primary, 0.55) : Theme.outline_variant

                            ColumnLayout {
                                id: wCol
                                anchors.fill: parent
                                anchors.margins: 8
                                spacing: 5

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 8

                                    Rectangle {
                                        width: 28; height: 28
                                        color: wCard.isOn ? Theme.alpha(Theme.primary, 0.18) : Theme.surface
                                        border.width: 1; border.color: wCard.isOn ? Theme.alpha(Theme.primary, 0.45) : Theme.outline_variant
                                        Text { anchors.centerIn: parent; text: wCard.modelData.icon; color: wCard.isOn ? Theme.primary : Theme.outline; font.family: Theme.fontFamily; font.pixelSize: 15 }
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true; spacing: 0
                                        Text {
                                            text: wCard.modelData.name
                                            color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true
                                            elide: Text.ElideRight; Layout.fillWidth: true
                                        }
                                        Text {
                                            text: wCard.modelData.category + (wCard.isOn ? (wCard.isExp ? " · Expanded" : " · Compact") : "")
                                            color: wCard.isOn ? Theme.primary : Theme.outline
                                            font.family: Theme.fontFamily; font.pixelSize: 9
                                        }
                                    }

                                    // Pen icon indicator when this widget has specific settings
                                    Rectangle {
                                        visible: wCard.configurable
                                        width: 24; height: 24
                                        color: penM.containsMouse ? Theme.alpha(Theme.primary, 0.25) : Theme.surface
                                        border.width: 1; border.color: penM.containsMouse ? Theme.primary : Theme.outline_variant
                                        Text { anchors.centerIn: parent; text: "󰏫"; color: Theme.primary; font.family: Theme.fontFamily; font.pixelSize: 11 }
                                        MouseArea {
                                            id: penM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onClicked: view.openWidgetSettings(wCard.modelData.id)
                                        }
                                    }

                                    // Compact / Expand quick switch when enabled
                                    Rectangle {
                                        visible: wCard.isOn
                                        width: 24; height: 24
                                        color: expM.containsMouse ? Theme.alpha(Theme.primary, 0.2) : Theme.surface
                                        border.width: 1; border.color: Theme.outline_variant
                                        Text { anchors.centerIn: parent; text: wCard.isExp ? "󰊔" : "󰊓"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 11 }
                                        MouseArea {
                                            id: expM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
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
                                    color: Theme.on_surface_variant
                                    font.family: Theme.fontFamily; font.pixelSize: 10
                                }
                            }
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
            color: Theme.alpha(Theme.surface_variant, 0.55)
            border.width: 1; border.color: Theme.outline_variant

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 14
                spacing: 12

                RowLayout {
                    Layout.fillWidth: true; spacing: 10
                    Rectangle {
                        width: backLbl.implicitWidth + 14; height: 26
                        color: backM.containsMouse ? Theme.alpha(Theme.primary, 0.2) : Theme.surface
                        border.width: 1; border.color: Theme.outline_variant
                        Text { id: backLbl; anchors.centerIn: parent; text: "󰁍 Back"; color: Theme.primary; font.family: Theme.fontFamily; font.pixelSize: 11; font.bold: true }
                        MouseArea { id: backM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: view.closeEditor() }
                    }
                    Text {
                        Layout.fillWidth: true
                        text: {
                            if (view.editingTarget.indexOf("folder:") === 0) return "Desktop Folder Settings";
                            const meta = Catalog.byId(view.editingTarget);
                            return meta ? (meta.name + " Settings") : "Widget Settings";
                        }
                        color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeLarge; font.bold: true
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
                            Layout.fillWidth: true; height: 32; color: Theme.surface; border.width: 1; border.color: Theme.outline_variant
                            TextInput { id: wCityIn; anchors.fill: parent; anchors.margins: 8; verticalAlignment: Text.AlignVCenter; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSize; selectByMouse: true }
                        }
                        Rectangle {
                            width: 72; height: 32; color: Theme.primary
                            Text { anchors.centerIn: parent; text: "Save"; color: Theme.on_primary; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { Config.set("desktopWeatherCity", wCityIn.text.trim()); Notify.status("Weather location saved"); } }
                        }
                    }
                    RowLayout {
                        spacing: 8
                        Text { text: "Temperature units:"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall }
                        Rectangle {
                            width: 48; height: 28; color: Config.desktopWeatherUnits === "c" ? Theme.primary : Theme.surface; border.width: 1; border.color: Theme.outline_variant
                            Text { anchors.centerIn: parent; text: "°C"; color: Config.desktopWeatherUnits === "c" ? Theme.on_primary : Theme.foreground; font.bold: true }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Config.set("desktopWeatherUnits", "c") }
                        }
                        Rectangle {
                            width: 48; height: 28; color: Config.desktopWeatherUnits === "f" ? Theme.primary : Theme.surface; border.width: 1; border.color: Theme.outline_variant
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
                            Rectangle { Layout.fillWidth: true; height: 32; color: Theme.surface; border.width: 1; border.color: Theme.outline_variant; TextInput { id: pFocusIn; anchors.fill: parent; anchors.margins: 8; verticalAlignment: Text.AlignVCenter; color: Theme.foreground; font.family: Theme.fontFamily } }
                        }
                        ColumnLayout {
                            Layout.fillWidth: true; spacing: 4
                            Text { text: "Short Break"; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10 }
                            Rectangle { Layout.fillWidth: true; height: 32; color: Theme.surface; border.width: 1; border.color: Theme.outline_variant; TextInput { id: pShortIn; anchors.fill: parent; anchors.margins: 8; verticalAlignment: Text.AlignVCenter; color: Theme.foreground; font.family: Theme.fontFamily } }
                        }
                        ColumnLayout {
                            Layout.fillWidth: true; spacing: 4
                            Text { text: "Long Break"; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10 }
                            Rectangle { Layout.fillWidth: true; height: 32; color: Theme.surface; border.width: 1; border.color: Theme.outline_variant; TextInput { id: pLongIn; anchors.fill: parent; anchors.margins: 8; verticalAlignment: Text.AlignVCenter; color: Theme.foreground; font.family: Theme.fontFamily } }
                        }
                    }
                    Rectangle {
                        width: 110; height: 30; color: Theme.primary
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
                        Layout.fillWidth: true; height: 34; color: Theme.surface; border.width: 1; border.color: Theme.outline_variant
                        TextInput { id: habitsIn; anchors.fill: parent; anchors.margins: 8; verticalAlignment: Text.AlignVCenter; color: Theme.foreground; font.family: Theme.fontFamily; selectByMouse: true }
                    }
                    Rectangle {
                        width: 100; height: 30; color: Theme.primary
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
                        Rectangle { Layout.fillWidth: true; height: 32; color: Theme.surface; border.width: 1; border.color: Theme.outline_variant; TextInput { id: cdLabelIn; anchors.fill: parent; anchors.margins: 8; verticalAlignment: Text.AlignVCenter; color: Theme.foreground; font.family: Theme.fontFamily; selectByMouse: true } }
                        Rectangle { Layout.preferredWidth: 130; height: 32; color: Theme.surface; border.width: 1; border.color: Theme.outline_variant; TextInput { id: cdDateIn; anchors.fill: parent; anchors.margins: 8; verticalAlignment: Text.AlignVCenter; color: Theme.foreground; font.family: Theme.fontFamily; selectByMouse: true } }
                        Rectangle {
                            width: 72; height: 32; color: Theme.primary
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
                        Rectangle { Layout.fillWidth: true; height: 32; color: Theme.surface; border.width: 1; border.color: Theme.outline_variant; TextInput { id: gitRepoIn; anchors.fill: parent; anchors.margins: 8; verticalAlignment: Text.AlignVCenter; color: Theme.foreground; font.family: Theme.fontFamily; selectByMouse: true } }
                        Rectangle {
                            width: 72; height: 32; color: Theme.primary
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
                        Rectangle { Layout.preferredWidth: 100; height: 32; color: Theme.surface; border.width: 1; border.color: Theme.outline_variant; TextInput { id: waterGoalIn; anchors.fill: parent; anchors.margins: 8; verticalAlignment: Text.AlignVCenter; color: Theme.foreground; font.family: Theme.fontFamily; selectByMouse: true } }
                        Rectangle {
                            width: 72; height: 32; color: Theme.primary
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
                        Rectangle { Layout.preferredWidth: 180; height: 30; color: Theme.surface; border.width: 1; border.color: Theme.outline_variant; TextInput { id: fLabelIn; anchors.fill: parent; anchors.margins: 6; verticalAlignment: Text.AlignVCenter; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; selectByMouse: true } }
                        Rectangle { Layout.fillWidth: true; height: 30; color: Theme.surface; border.width: 1; border.color: Theme.outline_variant; TextInput { id: fPathIn; anchors.fill: parent; anchors.margins: 6; verticalAlignment: Text.AlignVCenter; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; selectByMouse: true } }
                        Rectangle {
                            width: 64; height: 30; color: Theme.primary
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
                                Layout.fillWidth: true; height: 36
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
                        spacing: 10
                        Repeater {
                            model: Catalog.FOLDER_COLORS
                            delegate: Rectangle {
                                required property string modelData
                                readonly property color cVal: {
                                    if (modelData === "secondary") return Theme.secondary;
                                    if (modelData === "warning") return Theme.warning;
                                    if (modelData === "success") return Theme.success;
                                    if (modelData === "color6") return Theme.color6;
                                    if (modelData === "error") return Theme.error;
                                    if (modelData === "foreground") return Theme.foreground;
                                    return Theme.primary;
                                }
                                readonly property bool sel: !!folderSettingsBox.folderObj && folderSettingsBox.folderObj.colorKey === modelData
                                width: 26; height: 26; radius: 13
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

                Item { Layout.fillHeight: true }
            }
        }
    }
}
