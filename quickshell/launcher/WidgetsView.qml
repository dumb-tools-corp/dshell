import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../popups"
import "../widgets/WidgetCatalog.js" as Catalog
import ".."

// Clean, uncluttered Desktop Widgets manager inside Launcher's 760x520 frame.
Item {
    id: view

    property string searchQuery: ""
    property string activeCategory: "All"
    // Non-empty when editing settings for a widget id (e.g. "weather")
    property string editingTarget: ""

    readonly property bool isEditing: editingTarget.length > 0
    readonly property var editingMeta: editingTarget.length > 0 ? Catalog.byId(editingTarget) : null
    readonly property var editingSchema: (editingMeta && Array.isArray(editingMeta.settingsSchema)) ? editingMeta.settingsSchema : []
    property var schemaDraft: ({})
    property string _pickerTarget: "" // "gitRepo"

    // Right-click options menu state (matches Launcher's options menu across all modes)
    property bool ctxOpen: false
    property string ctxTitle: ""
    property var ctxActions: []

    // Pomodoro toggle draft state
    property bool pAutoBreak: false
    property bool pAutoFocus: false

    function savePomodoroSettings(notifyUser) {
        const cfg = {
            focus: Math.max(1, Math.min(180, parseInt(pFocusIn.text) || 25)),
            shortBreak: Math.max(1, Math.min(60, parseInt(pShortIn.text) || 5)),
            longBreak: Math.max(1, Math.min(90, parseInt(pLongIn.text) || 15)),
            longBreakInterval: Math.max(1, Math.min(12, parseInt(pLongEveryIn.text) || 4)),
            autoStartBreak: !!view.pAutoBreak,
            autoStartFocus: !!view.pAutoFocus
        };
        pFocusIn.text = String(cfg.focus);
        pShortIn.text = String(cfg.shortBreak);
        pLongIn.text = String(cfg.longBreak);
        pLongEveryIn.text = String(cfg.longBreakInterval);
        Config.setWidgetData("pomodoro_cfg", cfg);
        if (notifyUser) Notify.status("Pomodoro settings saved");
    }

    function openWidgetContext(meta) {
        if (!meta) return;
        const cfg = view.widgetState(meta.id);
        const isOn = !!cfg.enabled;
        const isExp = !!cfg.expanded;
        const acts = [
            {
                label: isOn ? "Remove from Desktop" : "Add to Desktop",
                run: () => Config.toggleWidget(meta.id)
            }
        ];
        if (isOn) {
            acts.push({
                label: isExp ? "Switch to Compact Size" : "Switch to Expanded Size",
                run: () => {
                    const def = Config.defaultWidgetConfig(meta.id);
                    const nextE = !isExp;
                    Config.updateWidget(meta.id, {
                        expanded: nextE,
                        width: nextE ? def.expandedWidth : def.compactWidth,
                        height: nextE ? def.expandedHeight : def.compactHeight
                    });
                }
            });
            acts.push({
                label: "Move to Free Space",
                run: () => {
                    const spot = Config.findFreeDesktopSpot(cfg.width || cfg.compactWidth, cfg.height || cfg.compactHeight, meta.id, "");
                    Config.updateWidget(meta.id, { x: spot.x, y: spot.y });
                    Notify.status("Moved " + meta.name + " to free space");
                }
            });
        }
        if (meta.hasSettings) {
            acts.push({
                label: "Settings…",
                run: () => view.openWidgetSettings(meta.id)
            });
        }
        view.ctxTitle = meta.name;
        view.ctxActions = acts;
        view.ctxOpen = true;
    }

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
                    if (view._pickerTarget === "gitRepo") {
                        const chosen = Config.tildePath(String(paths[0]));
                        gitRepoIn.text = chosen;
                        Config.setWidgetData("git_repo", chosen);
                        Notify.status("Git repo path updated");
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

    readonly property int activeWidgetCount: {
        const _rev = Config.desktopLayoutRevision;
        let c = 0;
        for (let i = 0; i < Catalog.WIDGETS.length; i++) {
            if (Config.getWidgetConfig(Catalog.WIDGETS[i].id).enabled) c++;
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

    function populateEditorFields(target) {
        if (target === "weather") {
            wCityIn.text = String(Config.desktopWeatherCity || "");
        } else if (target === "pomodoro") {
            const p = Config.getWidgetData("pomodoro_cfg", { focus: 25, shortBreak: 5, longBreak: 15, longBreakInterval: 4, autoStartBreak: false, autoStartFocus: false });
            pFocusIn.text = String(p.focus || 25);
            pShortIn.text = String(p.shortBreak || 5);
            pLongIn.text = String(p.longBreak || 15);
            pLongEveryIn.text = String(p.longBreakInterval || 4);
            view.pAutoBreak = !!p.autoStartBreak;
            view.pAutoFocus = !!p.autoStartFocus;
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

    function categoryLabel(cat) {
        if (cat === "Active") {
            return view.activeWidgetCount > 0 ? ("Active (" + view.activeWidgetCount + ")") : "Active";
        }
        return cat;
    }

    readonly property var filteredWidgets: {
        const _rev = Config.desktopLayoutRevision;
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

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 10

        // ---- Single Clean Category Bar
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

                            // Clicking the card body toggles the widget; right-click opens options menu
                            MouseArea {
                                id: wCardMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                cursorShape: Qt.PointingHandCursor
                                onClicked: (ev) => {
                                    if (ev.button === Qt.RightButton) view.openWidgetContext(wCard.modelData);
                                    else Config.toggleWidget(wCard.modelData.id);
                                }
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

                // Calm empty state
                Item {
                    visible: view.filteredWidgets.length === 0
                    Layout.fillWidth: true
                    Layout.preferredHeight: 160

                    Column {
                        anchors.centerIn: parent
                        spacing: 6
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: "󰕮"
                            color: Theme.outline
                            font.family: Theme.fontFamily
                            font.pixelSize: 28
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: view.activeCategory === "Active"
                                  ? "No widgets enabled"
                                  : "No matching widgets"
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
                    Layout.fillWidth: true; spacing: 12
                    Text { text: "Timer durations & long break cycle"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall }
                    RowLayout {
                        Layout.fillWidth: true; spacing: 10
                        ColumnLayout {
                            Layout.fillWidth: true; spacing: 4
                            Text { text: "Focus (min)"; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10 }
                            Rectangle { Layout.fillWidth: true; height: 32; radius: Config.cornerRadius; color: Theme.surface; border.width: 1; border.color: pFocusIn.activeFocus ? Theme.primary : Theme.outline_variant; TextInput { id: pFocusIn; anchors.fill: parent; anchors.margins: 8; verticalAlignment: Text.AlignVCenter; color: Theme.foreground; font.family: Theme.fontFamily; selectByMouse: true; onAccepted: view.savePomodoroSettings(true) } }
                        }
                        ColumnLayout {
                            Layout.fillWidth: true; spacing: 4
                            Text { text: "Short Break (min)"; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10 }
                            Rectangle { Layout.fillWidth: true; height: 32; radius: Config.cornerRadius; color: Theme.surface; border.width: 1; border.color: pShortIn.activeFocus ? Theme.primary : Theme.outline_variant; TextInput { id: pShortIn; anchors.fill: parent; anchors.margins: 8; verticalAlignment: Text.AlignVCenter; color: Theme.foreground; font.family: Theme.fontFamily; selectByMouse: true; onAccepted: view.savePomodoroSettings(true) } }
                        }
                        ColumnLayout {
                            Layout.fillWidth: true; spacing: 4
                            Text { text: "Long Break (min)"; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10 }
                            Rectangle { Layout.fillWidth: true; height: 32; radius: Config.cornerRadius; color: Theme.surface; border.width: 1; border.color: pLongIn.activeFocus ? Theme.primary : Theme.outline_variant; TextInput { id: pLongIn; anchors.fill: parent; anchors.margins: 8; verticalAlignment: Text.AlignVCenter; color: Theme.foreground; font.family: Theme.fontFamily; selectByMouse: true; onAccepted: view.savePomodoroSettings(true) } }
                        }
                        ColumnLayout {
                            Layout.fillWidth: true; spacing: 4
                            Text { text: "Long break every"; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10 }
                            Rectangle { Layout.fillWidth: true; height: 32; radius: Config.cornerRadius; color: Theme.surface; border.width: 1; border.color: pLongEveryIn.activeFocus ? Theme.primary : Theme.outline_variant; TextInput { id: pLongEveryIn; anchors.fill: parent; anchors.margins: 8; verticalAlignment: Text.AlignVCenter; color: Theme.foreground; font.family: Theme.fontFamily; selectByMouse: true; onAccepted: view.savePomodoroSettings(true) } }
                        }
                    }

                    Rectangle { Layout.fillWidth: true; height: 1; color: Theme.outline_variant }

                    RowLayout {
                        Layout.fillWidth: true
                        ColumnLayout {
                            Layout.fillWidth: true; spacing: 1
                            Text { text: "Auto-start breaks"; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall }
                            Text { text: "Start short or long break automatically when a focus session finishes"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 10 }
                        }
                        ToggleSwitch {
                            checked: view.pAutoBreak
                            onToggled: {
                                view.pAutoBreak = !view.pAutoBreak;
                                view.savePomodoroSettings(false);
                            }
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        ColumnLayout {
                            Layout.fillWidth: true; spacing: 1
                            Text { text: "Auto-start next focus"; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall }
                            Text { text: "Start the next focus session automatically after a break finishes"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 10 }
                        }
                        ToggleSwitch {
                            checked: view.pAutoFocus
                            onToggled: {
                                view.pAutoFocus = !view.pAutoFocus;
                                view.savePomodoroSettings(false);
                            }
                        }
                    }

                    Rectangle {
                        width: 120; height: 30; radius: Config.cornerRadius; color: Theme.primary
                        Text { anchors.centerIn: parent; text: "Save Settings"; color: Theme.on_primary; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true }
                        MouseArea {
                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onClicked: view.savePomodoroSettings(true)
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

                // 7. Generic Schema-Driven Widget Settings Editor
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

    // ---- Right-click Options Menu overlay (matches Launcher options menu across all modes)
    MouseArea {
        anchors.fill: parent
        visible: view.ctxOpen
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        z: 98
        onClicked: view.ctxOpen = false
    }

    Rectangle {
        visible: view.ctxOpen && view.ctxActions.length > 0
        z: 99
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.rightMargin: 14
        anchors.bottomMargin: 10
        width: 260
        height: ctxCol.implicitHeight + 12
        radius: 0
        color: Theme.surface_variant
        border.width: 1
        border.color: Theme.outline

        Column {
            id: ctxCol
            anchors.fill: parent
            anchors.margins: 6
            spacing: 2

            Text {
                visible: view.ctxTitle.length > 0
                leftPadding: 10
                topPadding: 3
                bottomPadding: 4
                text: view.ctxTitle.toUpperCase()
                color: Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: 9
                font.bold: true
            }

            Repeater {
                model: view.ctxActions
                delegate: Rectangle {
                    id: ctxAct
                    required property var modelData
                    width: ctxCol.width
                    height: 30
                    radius: 0
                    color: ctxActM.containsMouse ? Theme.alpha(Theme.primary, 0.22) : "transparent"
                    border.width: ctxActM.containsMouse ? 1 : 0
                    border.color: Theme.alpha(Theme.primary, 0.5)
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.leftMargin: 10
                        text: ctxAct.modelData.label
                        color: ctxAct.modelData.danger ? Theme.error : Theme.on_surface
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSize
                    }
                    MouseArea {
                        id: ctxActM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            const fn = ctxAct.modelData.run;
                            view.ctxOpen = false;
                            if (typeof fn === "function") fn();
                        }
                    }
                }
            }
        }
    }
}
