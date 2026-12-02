import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import ".."
import "../popups"
import "../popups/panels"

// omaSettings-inspired General / All Settings overlay (960x640 centered modal).
// Does NOT replace Super+S — opened via `quickshell ipc call settings toggle`,
// Launcher ("All Settings"), or the Control Center General submenu.
//
// Features:
// - Live global search across Hyprland, Input, Appearance, Bar & Desktop, Displays, Network, Audio & Power
// - Live Hyprland tweaking via `HyprSettings` saved safely to ~/.config/hypr/conf/dshell-overrides.lua
// - Session change tracking with per-change Undo and Undo All
// - Reuses shared domain panels (DisplayPanel, WifiPanel, BluetoothPanel, AudioPanel, BatteryPanel)
Scope {
    id: root

    property bool open: false
    property bool _closing: false
    property string activeSection: "overview"
    property string searchQuery: ""

    property var dthemeStrengths: ({ global: 0.5, surfaces: 1.0, text: 1.0, accents: 0.0, semantic: 0.65 })
    property var wallpapers: []
    property string activeWallpaper: ""
    property bool dshellSyncRunning: false
    property string dshellSyncSummary: ""
    property var dshellSyncFiles: []

    function runDshellSync() {
        if (dshellSyncProc.running) return;
        root.dshellSyncRunning = true;
        root.dshellSyncSummary = "Running make -C ~/Projects/dshell sync…";
        root.dshellSyncFiles = [];
        dshellSyncProc.running = true;
    }

    Process {
        id: dshellSyncProc
        command: [
            "sh", "-c",
            "repo=\"$HOME/Projects/dshell\"; " +
            "if [ ! -f \"$repo/Makefile\" ]; then echo 'ERR: ~/Projects/dshell/Makefile not found'; exit 1; fi; " +
            "make -C \"$repo\" sync 2>&1; rc=$?; " +
            "echo '===DSHELL_GIT==='; " +
            "git -C \"$repo\" status --short 2>/dev/null || true; " +
            "echo '===DSHELL_RC==='; echo \"$rc\""
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                root.dshellSyncRunning = false;
                const raw = String(text || "");
                const gitSplit = raw.split("===DSHELL_GIT===");
                const makeOut = (gitSplit[0] || "").trim();
                const rest = gitSplit.length > 1 ? gitSplit[1] : "";
                const rcSplit = rest.split("===DSHELL_RC===");
                const gitLines = (rcSplit[0] || "").trim().split("\n").map(l => l.trim()).filter(l => l.length > 0);
                const rc = rcSplit.length > 1 ? parseInt(rcSplit[1].trim(), 10) : (makeOut.indexOf("ERR:") === 0 ? 1 : 0);

                if (rc !== 0) {
                    const firstErr = makeOut.split("\n").pop() || "Sync failed";
                    root.dshellSyncSummary = "Sync failed: " + firstErr;
                    root.dshellSyncFiles = [];
                    Notify.status("dshell sync failed");
                    return;
                }
                root.dshellSyncFiles = gitLines;
                if (gitLines.length === 0) {
                    root.dshellSyncSummary = "Synced · dshell repo is clean (no uncommitted changes)";
                    Notify.status("dshell synced · already up to date");
                } else {
                    root.dshellSyncSummary = "Synced · " + gitLines.length + " changed file" + (gitLines.length === 1 ? "" : "s") + " in ~/Projects/dshell";
                    Notify.status("dshell synced (" + gitLines.length + " changed)");
                }
            }
        }
    }

    readonly property var dthemePresets: [
        "vercel-black", "nord", "catppuccin", "tokyo-night", "gruvbox",
        "rose-pine", "dracula", "kanagawa", "everforest", "one-dark"
    ]

    readonly property var sections: [
        { id: "overview",   glyph: "󰒓", label: "General",         desc: "Apps, directories, quick actions, snapshot & session undo" },
        { id: "hyprland",   glyph: "󰖲", label: "Hyprland",        desc: "Window gaps, borders, rounding, blur & animations" },
        { id: "rules",      glyph: "󰖯", label: "Window Rules",    desc: "Per-app float, workspace, pin, size & opacity rules" },
        { id: "input",      glyph: "󰍽", label: "Input & Devices", desc: "Keyboard layout, repeat rate, pointer & touchpad" },
        { id: "keybinds",   glyph: "󰌌", label: "Keybinds",        desc: "Categorized shortcuts, conflicts & custom bindings" },
        { id: "appearance", glyph: "󰏘", label: "Appearance",      desc: "dtheme presets, strengths, wallpapers & Night Light" },
        { id: "bar",        glyph: "󱂬", label: "Bar & Desktop",   desc: "Top bar geometry, behaviour, modules & widgets" },
        { id: "displays",   glyph: "󰍹", label: "Displays",        desc: "Multi-monitor presets, placement, scale & brightness" },
        { id: "network",    glyph: "󰤨", label: "Network & BT",    desc: "Wired Ethernet, Wi-Fi, VPN / Tailscale & Bluetooth" },
        { id: "power",      glyph: "󰕾", label: "Audio & Power",   desc: "Mixer, battery saver, power profiles & Focus modes" },
        { id: "launcher",   glyph: "󰍉", label: "Launcher",        desc: "Directories, file filters & dsearch search engine" }
    ]

    function refreshAppearanceExtras() {
        if (!dthemeStrengthProc.running) dthemeStrengthProc.running = true;
        if (!wallListProc.running) {
            wallListProc.command = ["python3", Quickshell.shellPath("scripts/list_wallpapers.py"), Config.expandHome(Config.wallpaperDir)];
            wallListProc.running = true;
        }
    }

    Process {
        id: dthemeStrengthProc
        command: ["sh", "-c", "\"$1\" strength list 2>/dev/null || true", "sh", Theme.dthemeBin]
        stdout: StdioCollector {
            onStreamFinished: {
                const map = Object.assign({}, root.dthemeStrengths);
                const lines = String(text || "").split("\n");
                for (let i = 0; i < lines.length; i++) {
                    const m = lines[i].match(/^\s*(global|surfaces|text|accents|semantic|ansi)\s*=\s*([0-9.]+)/);
                    if (m) map[m[1]] = Number(m[2]);
                }
                root.dthemeStrengths = map;
            }
        }
    }

    Process {
        id: wallListProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const obj = JSON.parse(String(text || "{}"));
                    root.activeWallpaper = String(obj.active || "");
                    root.wallpapers = Array.isArray(obj.items) ? obj.items.slice(0, 12) : [];
                } catch (e) {}
            }
        }
    }

    readonly property var targetScreen: {
        const fm = Hyprland.focusedMonitor;
        if (fm) {
            for (let i = 0; i < Quickshell.screens.length; i++)
                if (Quickshell.screens[i].name === fm.name) return Quickshell.screens[i];
        }
        return Quickshell.screens.length > 0 ? Quickshell.screens[0] : null;
    }

    function refreshForSection(sec) {
        if (sec === "overview" || sec === "hyprland" || sec === "input" || sec === "rules") {
            if (typeof HyprSettings.refreshAll === "function") HyprSettings.refreshAll();
            else HyprSettings.refresh();
        }
        if (sec === "keybinds") Keybinds.refresh();
        if (sec === "appearance") root.refreshAppearanceExtras();
        if (sec === "displays" || sec === "overview") {
            Display.refresh();
            if (sec === "displays") Brightness.refresh();
        }
        if (sec === "network") WifiState.refreshDetails();
        if (sec === "power") Battery.refreshPowerProfile();
    }

    onActiveSectionChanged: {
        if (root.open) root.refreshForSection(root.activeSection);
    }

    function openPanel(section) {
        closeTimer.stop();
        root._closing = false;
        if (section && section.length > 0) {
            for (let i = 0; i < sections.length; i++) {
                if (sections[i].id === section) { root.activeSection = section; break; }
            }
        }
        root.searchQuery = "";
        root.refreshForSection(root.activeSection);
        root.open = true;
    }

    function closePanel() {
        if (!root.open) return;
        root.open = false;
        root._closing = true;
        closeTimer.restart();
    }

    function togglePanel(section) {
        if (root.open && (!section || root.activeSection === section)) closePanel();
        else openPanel(section || root.activeSection);
    }

    Timer {
        id: closeTimer
        interval: 160
        repeat: false
        onTriggered: root._closing = false
    }

    IpcHandler {
        target: "settings"
        function toggle(): void { root.togglePanel(""); }
        function open(): void { root.openPanel(""); }
        function openSection(section: string): void { root.openPanel(section); }
        function close(): void { root.closePanel(); }
    }

    LazyLoader {
        active: root.open || root._closing
        onActiveChanged: if (!active) Qt.callLater(gc)

        PanelWindow {
            id: win
            screen: root.targetScreen
            visible: !ShellState.nativePickerActive
            anchors { top: true; bottom: true; left: true; right: true }
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-settings-center"
            WlrLayershell.keyboardFocus: (root.open && !ShellState.nativePickerActive) ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

            property bool _shown: false
            readonly property string qLower: String(root.searchQuery || "").trim().toLowerCase()
            readonly property bool searching: qLower.length > 0

            function showCard(secId, keywords) {
                if (searching) return String(keywords || "").toLowerCase().indexOf(qLower) >= 0;
                return root.activeSection === secId;
            }

            function currentMeta() {
                for (let i = 0; i < root.sections.length; i++) {
                    if (root.sections[i].id === root.activeSection) return root.sections[i];
                }
                return root.sections[0];
            }

            Component.onCompleted: {
                if (root.open) Qt.callLater(() => { if (root.open) win._shown = true; });
            }
            Connections {
                target: root
                function onOpenChanged() {
                    if (root.open) Qt.callLater(() => { if (root.open) win._shown = true; });
                    else win._shown = false;
                }
            }

            Shortcut {
                sequence: "Escape"
                enabled: root.open
                onActivated: {
                    if (root.searchQuery.length > 0) root.searchQuery = "";
                    else root.closePanel();
                }
            }

            Shortcut {
                sequence: "Ctrl+F"
                enabled: root.open
                onActivated: globalSearchIn.forceActiveFocus()
            }

            // Dimmed backdrop scrim
            Rectangle {
                anchors.fill: parent
                color: Qt.rgba(0, 0, 0, 0.48)
                opacity: win._shown ? 1.0 : 0.0
                Behavior on opacity { NumberAnimation { duration: 150 } }
                MouseArea { anchors.fill: parent; onClicked: root.closePanel() }
            }

            // Main centered 960x640 settings frame
            Rectangle {
                id: frame
                width: Math.min(960, parent.width - 48)
                height: Math.min(640, parent.height - 64)
                anchors.centerIn: parent
                radius: Theme.popupRadius
                color: Theme.surface
                border.width: Theme.popupBorderWidth
                border.color: Theme.popupBorderColor
                clip: true

                opacity: win._shown ? 1.0 : 0.0
                scale: win._shown ? 1.0 : 0.975
                Behavior on opacity { NumberAnimation { duration: 165; easing.type: Easing.OutCubic } }
                Behavior on scale { NumberAnimation { duration: 185; easing.type: Easing.OutQuint } }

                MouseArea { anchors.fill: parent }

                ColumnLayout {
                    anchors.fill: parent
                    spacing: 0

                    // ========================================================
                    // TOP HEADER BAR (Title + Global Live Search + Undo Pill + Close)
                    // ========================================================
                    Item {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 54

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 16
                            anchors.rightMargin: 14
                            spacing: 12

                            Row {
                                spacing: 8
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "󰒓"
                                    color: Theme.primary
                                    font.family: Theme.fontFamily; font.pixelSize: 17
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "System Settings"
                                    color: Theme.foreground
                                    font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeLarge; font.bold: true
                                }
                            }

                            // Global live search input (omaSettings signature)
                            Rectangle {
                                Layout.fillWidth: true
                                Layout.maximumWidth: 380
                                Layout.alignment: Qt.AlignVCenter
                                height: 32
                                radius: Config.cornerRadius
                                color: Theme.background
                                border.width: 1
                                border.color: globalSearchIn.activeFocus ? Theme.primary : Theme.outline_variant

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 8
                                    spacing: 8

                                    Text {
                                        text: "󰍉"
                                        color: globalSearchIn.activeFocus ? Theme.primary : Theme.outline
                                        font.family: Theme.fontFamily; font.pixelSize: 13
                                    }

                                    TextInput {
                                        id: globalSearchIn
                                        Layout.fillWidth: true
                                        Component.onCompleted: { if (text !== root.searchQuery) text = root.searchQuery; }
                                        Connections {
                                            target: root
                                            function onSearchQueryChanged() {
                                                if (globalSearchIn.text !== root.searchQuery) globalSearchIn.text = root.searchQuery;
                                            }
                                        }
                                        onTextEdited: root.searchQuery = text
                                        color: Theme.foreground
                                        selectionColor: Theme.primary
                                        selectedTextColor: Theme.on_primary
                                        font.family: Theme.fontFamily; font.pixelSize: 12
                                        clip: true

                                        Text {
                                            visible: globalSearchIn.text.length === 0
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: "Search settings (gaps, blur, bar, touchpad, display…)   ⌃F"
                                            elide: Text.ElideRight
                                            width: parent.width
                                            color: Theme.outline
                                            font.family: Theme.fontFamily; font.pixelSize: 11
                                        }
                                    }

                                    Text {
                                        visible: root.searchQuery.length > 0
                                        text: "✕"
                                        color: Theme.on_surface_variant
                                        font.family: Theme.fontFamily; font.pixelSize: 11
                                        MouseArea {
                                            anchors.fill: parent; anchors.margins: -4
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: root.searchQuery = ""
                                        }
                                    }
                                }
                            }

                            Item { Layout.fillWidth: true }

                            // Session Undo Pill (appears whenever edits have been made)
                            Rectangle {
                                visible: HyprSettings.history.length > 0
                                width: undoRow.implicitWidth + 18
                                height: 28
                                radius: Config.cornerRadius
                                color: undoAllM.containsMouse ? Theme.warning : Theme.alpha(Theme.warning, 0.16)
                                border.width: 1
                                border.color: Theme.alpha(Theme.warning, 0.65)

                                Row {
                                    id: undoRow
                                    anchors.centerIn: parent
                                    spacing: 6
                                    Text {
                                        text: "󰕌"
                                        color: undoAllM.containsMouse ? Theme.on_primary : Theme.warning
                                        font.family: Theme.fontFamily; font.pixelSize: 12
                                    }
                                    Text {
                                        text: "Undo " + HyprSettings.history.length
                                        color: undoAllM.containsMouse ? Theme.on_primary : Theme.warning
                                        font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true
                                    }
                                }

                                MouseArea {
                                    id: undoAllM
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: HyprSettings.undoAll()
                                }
                            }

                            // Close button
                            Rectangle {
                                width: 28; height: 28; radius: Config.cornerRadius
                                color: closeM.containsMouse ? Theme.alpha(Theme.error, 0.2) : "transparent"
                                border.width: 1; border.color: closeM.containsMouse ? Theme.error : Theme.outline_variant
                                Text {
                                    anchors.centerIn: parent; text: "✕"
                                    color: closeM.containsMouse ? Theme.error : Theme.on_surface_variant
                                    font.family: Theme.fontFamily; font.pixelSize: 11
                                }
                                MouseArea {
                                    id: closeM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: root.closePanel()
                                }
                            }
                        }
                    }

                    Rectangle { Layout.fillWidth: true; height: 1; color: Theme.outline_variant }

                    // ========================================================
                    // BODY: LEFT NAVIGATION RAIL + RIGHT SCROLLABLE DETAIL PANE
                    // ========================================================
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        spacing: 0

                        // ---- Sidebar Navigation Rail ----
                        Rectangle {
                            Layout.preferredWidth: 200
                            Layout.fillHeight: true
                            color: Theme.alpha(Theme.background, 0.35)

                            ColumnLayout {
                                anchors.fill: parent
                                anchors.margins: 10
                                spacing: 4

                                Repeater {
                                    model: root.sections
                                    delegate: Rectangle {
                                        id: sNav
                                        required property var modelData
                                        readonly property bool isCur: !win.searching && root.activeSection === modelData.id

                                        Layout.fillWidth: true
                                        height: 36
                                        radius: Config.cornerRadius
                                        color: isCur ? Theme.alpha(Theme.primary, 0.16)
                                             : (sNavM.containsMouse ? Theme.alpha(Theme.foreground, 0.06) : "transparent")
                                        border.width: isCur ? 1 : 0
                                        border.color: Theme.alpha(Theme.primary, 0.45)

                                        Rectangle {
                                            visible: sNav.isCur
                                            anchors.left: parent.left; anchors.top: parent.top; anchors.bottom: parent.bottom
                                            width: 3; color: Theme.primary
                                        }

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 12; anchors.rightMargin: 10
                                            spacing: 10

                                            Text {
                                                text: sNav.modelData.glyph
                                                color: sNav.isCur ? Theme.primary : Theme.on_surface_variant
                                                font.family: Theme.fontFamily; font.pixelSize: 14
                                            }
                                            Text {
                                                Layout.fillWidth: true
                                                text: sNav.modelData.label
                                                elide: Text.ElideRight
                                                color: sNav.isCur ? Theme.foreground : Theme.on_surface_variant
                                                font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: sNav.isCur
                                            }
                                        }

                                        MouseArea {
                                            id: sNavM
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                root.searchQuery = "";
                                                root.activeSection = sNav.modelData.id;
                                                detailFlick.contentY = 0;
                                            }
                                        }
                                    }
                                }

                                Item { Layout.fillHeight: true }

                                Rectangle { Layout.fillWidth: true; height: 1; color: Theme.outline_variant }

                                Text {
                                    Layout.fillWidth: true
                                    Layout.leftMargin: 4
                                    Layout.topMargin: 4
                                    text: "Safe Hyprland layer:\nconf/dshell-overrides.lua"
                                    color: Theme.outline
                                    font.family: Theme.fontFamily; font.pixelSize: 9
                                    lineHeight: 1.3
                                }
                            }
                        }

                        Rectangle { Layout.preferredWidth: 1; Layout.fillHeight: true; color: Theme.outline_variant }

                        // ---- Right Content Area ----
                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            spacing: 0

                            // Section title strip
                            Item {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 52

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 18; anchors.rightMargin: 18
                                    spacing: 10

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 2
                                        Text {
                                            text: win.searching
                                                  ? ("Search results for \"" + root.searchQuery.trim() + "\"")
                                                  : win.currentMeta().label
                                            color: Theme.foreground
                                            font.family: Theme.fontFamily; font.pixelSize: Theme.fontSize; font.bold: true
                                        }
                                        Text {
                                            text: win.searching
                                                  ? "Live settings matching your filter across all categories"
                                                  : win.currentMeta().desc
                                            elide: Text.ElideRight
                                            Layout.fillWidth: true
                                            color: Theme.on_surface_variant
                                            font.family: Theme.fontFamily; font.pixelSize: 10
                                        }
                                    }

                                    Rectangle {
                                        visible: !win.searching && root.activeSection === "hyprland"
                                        width: rstHLbl.implicitWidth + 18; height: 28; radius: Config.cornerRadius
                                        color: rstHM.containsMouse ? Theme.error : Theme.surface_variant
                                        border.width: 1; border.color: rstHM.containsMouse ? Theme.error : Theme.outline_variant
                                        Text {
                                            id: rstHLbl; anchors.centerIn: parent
                                            text: "Reset Hyprland Overrides"
                                            color: rstHM.containsMouse ? Theme.on_primary : Theme.foreground
                                            font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true
                                        }
                                        MouseArea {
                                            id: rstHM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onClicked: HyprSettings.resetHyprOverrides()
                                        }
                                    }
                                }
                            }

                            Rectangle { Layout.fillWidth: true; height: 1; color: Theme.outline_variant }

                            Flickable {
                                id: detailFlick
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                clip: true
                                contentWidth: width
                                contentHeight: detailCol.implicitHeight + 32
                                boundsBehavior: Flickable.StopAtBounds

                                ColumnLayout {
                                    id: detailCol
                                    anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                                    anchors.margins: 16
                                    spacing: 14

                                    // ========================================
                                    // 1. GENERAL / OVERVIEW
                                    // ========================================
                                    SettingCard {
                                        visible: win.showCard("overview", "general overview apps directories terminal wallpaper screenshot capture recording directory path folder browse")
                                        heading: "APPS & DIRECTORIES"

                                        SettingTextRow {
                                            label: "Terminal"
                                            value: Config.terminalCmd
                                            placeholder: "ghostty"
                                            onCommitted: (v) => HyprSettings.setConfig("terminalCmd", v, "Terminal command")
                                        }

                                        SettingTextRow {
                                            label: "Wallpapers"
                                            value: Config.tildePath(Config.wallpaperDir)
                                            placeholder: "~/Pictures/Wallpapers"
                                            folderPicker: true
                                            pickerTitle: "Select Wallpapers Folder"
                                            onCommitted: (v) => HyprSettings.setConfig("wallpaperDir", Config.expandHome(v), "Wallpaper directory")
                                        }

                                        SettingTextRow {
                                            label: "Screenshots"
                                            value: Config.tildePath(Config.captureSaveDir)
                                            placeholder: "~/Pictures/Screenshots"
                                            folderPicker: true
                                            pickerTitle: "Select Screenshots Folder"
                                            onCommitted: (v) => HyprSettings.setConfig("captureSaveDir", Config.expandHome(v), "Screenshots directory")
                                        }

                                        SettingTextRow {
                                            label: "Recordings"
                                            value: Config.tildePath(Config.recordingSaveDir)
                                            placeholder: "~/Videos/Recordings"
                                            folderPicker: true
                                            pickerTitle: "Select Recordings Folder"
                                            onCommitted: (v) => HyprSettings.setConfig("recordingSaveDir", Config.expandHome(v), "Recordings directory")
                                        }
                                    }

                                    SettingCard {
                                        visible: win.showCard("overview", "general launcher actions sync files index images reload bangs reindex dsearch")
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
                                                    id: genActBtn
                                                    required property var modelData
                                                    Layout.fillWidth: true
                                                    height: 34; radius: Config.cornerRadius
                                                    color: genActM.containsMouse ? Theme.primary : Theme.surface
                                                    border.width: 1; border.color: genActM.containsMouse ? Theme.primary : Theme.outline_variant

                                                    Row {
                                                        anchors.centerIn: parent; spacing: 6
                                                        Text { text: genActBtn.modelData.glyph; color: genActM.containsMouse ? Theme.on_primary : Theme.primary; font.family: Theme.fontFamily; font.pixelSize: 13 }
                                                        Text { text: genActBtn.modelData.label; color: genActM.containsMouse ? Theme.on_primary : Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 11; font.bold: true }
                                                    }

                                                    MouseArea {
                                                        id: genActM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                        onClicked: {
                                                            if (genActBtn.modelData.id === "sync") {
                                                                Quickshell.execDetached(["quickshell", "ipc", "call", "launcher", "reindex"]);
                                                                Notify.status("Syncing file index…");
                                                            } else if (genActBtn.modelData.id === "images") {
                                                                Quickshell.execDetached(["dsearch", "index", "sync-images"]);
                                                                Notify.status("Indexing images (OCR & vision)…");
                                                            } else if (genActBtn.modelData.id === "bangs") {
                                                                Quickshell.execDetached(["quickshell", "ipc", "call", "launcher", "reloadConfig"]);
                                                                Notify.status("Launcher bangs reloaded");
                                                            }
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }

                                    GridLayout {
                                        visible: !win.searching && root.activeSection === "overview"
                                        Layout.fillWidth: true
                                        columns: 2
                                        columnSpacing: 12
                                        rowSpacing: 12

                                        Repeater {
                                            model: [
                                                {
                                                    sec: "hyprland", glyph: "󰖲", title: "Hyprland",
                                                    val: "Gaps " + HyprSettings.gapsIn + "/" + HyprSettings.gapsOut + " · Border " + HyprSettings.borderSize + "px",
                                                    sub: "Layout: " + HyprSettings.layout + " · Rounding " + HyprSettings.rounding + "px"
                                                },
                                                {
                                                    sec: "displays", glyph: "󰍹", title: "Displays",
                                                    val: Display.primarySummary,
                                                    sub: Display.count + " monitor" + (Display.count === 1 ? "" : "s") + " detected"
                                                },
                                                {
                                                    sec: "network", glyph: WifiState.networkIcon, title: "Network",
                                                    val: WifiState.primaryLabel,
                                                    sub: WifiState.wiredConnected
                                                         ? ("Wired " + (WifiState.wiredIp || WifiState.wiredInterface))
                                                         : (WifiState.anyVpnActive ? "VPN / Tunnel protected" : (WifiState.wifiIp || "Manage Wi-Fi & VPN"))
                                                },
                                                {
                                                    sec: "power", glyph: Battery.icon, title: "Power & Battery",
                                                    val: Battery.hasBattery ? (Battery.percentage + "% · " + Battery.powerProfileLabel) : ("AC · " + Battery.powerProfileLabel),
                                                    sub: FocusModes.activeMode ? ("Active mode: " + FocusModes.getMeta(FocusModes.activeMode).label) : Battery.statusText
                                                }
                                            ]
                                            delegate: Rectangle {
                                                id: ovTile
                                                required property var modelData
                                                Layout.fillWidth: true
                                                implicitHeight: 74
                                                radius: Config.cornerRadius
                                                color: ovM.containsMouse ? Theme.surface_variant : Theme.alpha(Theme.surface_variant, 0.50)
                                                border.width: 1
                                                border.color: ovM.containsMouse ? Theme.primary : Theme.outline_variant

                                                RowLayout {
                                                    anchors.fill: parent
                                                    anchors.margins: 14
                                                    spacing: 12

                                                    Text {
                                                        text: ovTile.modelData.glyph
                                                        color: Theme.primary
                                                        font.family: Theme.fontFamily; font.pixelSize: 20
                                                    }
                                                    ColumnLayout {
                                                        Layout.fillWidth: true
                                                        spacing: 2
                                                        Text { text: ovTile.modelData.title; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true }
                                                        Text { Layout.fillWidth: true; text: ovTile.modelData.val; elide: Text.ElideRight; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true }
                                                        Text { Layout.fillWidth: true; text: ovTile.modelData.sub; elide: Text.ElideRight; color: Theme.outline; font.family: Theme.fontFamily; font.pixelSize: 10 }
                                                    }
                                                    Text { text: "󰅂"; color: Theme.outline; font.family: Theme.fontFamily; font.pixelSize: 14 }
                                                }

                                                MouseArea {
                                                    id: ovM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                    onClicked: root.activeSection = ovTile.modelData.sec
                                                }
                                            }
                                        }
                                    }

                                    SettingCard {
                                        visible: !win.searching && root.activeSection === "overview"
                                        heading: "QUICK ACTIONS"

                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 8

                                            Repeater {
                                                model: [
                                                    { id: "reload",   glyph: "󰑐", label: "Reload Hyprland" },
                                                    { id: "theme",    glyph: Theme.isDark ? "󰖙" : "󰖔", label: Theme.isDark ? "Light Theme" : "Dark Theme" },
                                                    { id: "dshell",   glyph: "󰓦", label: root.dshellSyncRunning ? "Syncing…" : "Sync to dshell" },
                                                    { id: "keybinds", glyph: "󰌌", label: "Keybinds" },
                                                    { id: "launcher", glyph: "󰍉", label: "Launcher" }
                                                ]
                                                delegate: Rectangle {
                                                    id: qaBtn
                                                    required property var modelData
                                                    Layout.fillWidth: true
                                                    height: 34; radius: Config.cornerRadius
                                                    color: qaM.containsMouse ? Theme.primary : Theme.surface
                                                    border.width: 1; border.color: qaM.containsMouse ? Theme.primary : Theme.outline_variant

                                                    Row {
                                                        anchors.centerIn: parent; spacing: 6
                                                        Text { text: qaBtn.modelData.glyph; color: qaM.containsMouse ? Theme.on_primary : Theme.primary; font.family: Theme.fontFamily; font.pixelSize: 13 }
                                                        Text { text: qaBtn.modelData.label; color: qaM.containsMouse ? Theme.on_primary : Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 11; font.bold: true }
                                                    }

                                                    MouseArea {
                                                        id: qaM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                        onClicked: {
                                                            if (qaBtn.modelData.id === "reload") {
                                                                Quickshell.execDetached(["hyprctl", "reload"]);
                                                                Notify.status("Hyprland reloaded");
                                                            } else if (qaBtn.modelData.id === "theme") {
                                                                Theme.toggleMode();
                                                            } else if (qaBtn.modelData.id === "dshell") {
                                                                root.runDshellSync();
                                                            } else if (qaBtn.modelData.id === "keybinds") {
                                                                root.activeSection = "keybinds";
                                                                detailFlick.contentY = 0;
                                                            } else if (qaBtn.modelData.id === "launcher") {
                                                                root.activeSection = "launcher";
                                                                detailFlick.contentY = 0;
                                                            }
                                                        }
                                                    }
                                                }
                                            }
                                        }

                                        // Live 1-click dshell sync result banner
                                        Rectangle {
                                            visible: root.dshellSyncSummary.length > 0
                                            Layout.fillWidth: true
                                            implicitHeight: syncInfoCol.implicitHeight + 14
                                            radius: Config.cornerRadius
                                            color: Theme.background
                                            border.width: 1
                                            border.color: root.dshellSyncRunning ? Theme.primary : Theme.outline_variant

                                            ColumnLayout {
                                                id: syncInfoCol
                                                anchors.fill: parent
                                                anchors.margins: 8
                                                spacing: 4

                                                RowLayout {
                                                    Layout.fillWidth: true
                                                    Text {
                                                        Layout.fillWidth: true
                                                        text: root.dshellSyncSummary
                                                        color: root.dshellSyncRunning ? Theme.primary : Theme.foreground
                                                        font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true
                                                        elide: Text.ElideRight
                                                    }
                                                    Text {
                                                        visible: !root.dshellSyncRunning
                                                        text: "✕"
                                                        color: Theme.outline
                                                        font.family: Theme.fontFamily; font.pixelSize: 10
                                                        MouseArea {
                                                            anchors.fill: parent; anchors.margins: -4; cursorShape: Qt.PointingHandCursor
                                                            onClicked: { root.dshellSyncSummary = ""; root.dshellSyncFiles = []; }
                                                        }
                                                    }
                                                }

                                                Text {
                                                    visible: root.dshellSyncFiles.length > 0
                                                    Layout.fillWidth: true
                                                    text: root.dshellSyncFiles.slice(0, 8).join("\n")
                                                        + (root.dshellSyncFiles.length > 8 ? ("\n… +" + (root.dshellSyncFiles.length - 8) + " more") : "")
                                                    color: Theme.on_surface_variant
                                                    font.family: Theme.fontFamily; font.pixelSize: 9
                                                    lineHeight: 1.25
                                                    wrapMode: Text.WrapAnywhere
                                                }
                                            }
                                        }
                                    }

                                    // Session Changes & Per-Item Undo (omaSettings inspired)
                                    SettingCard {
                                        visible: !win.searching && root.activeSection === "overview"
                                        heading: "SESSION CHANGES & UNDO"
                                        detail: HyprSettings.history.length === 0 ? "Clean" : (HyprSettings.history.length + " tracked")

                                        Text {
                                            visible: HyprSettings.history.length === 0
                                            text: "No changes yet this session. Edits to Hyprland or shell settings appear here with one-click Undo."
                                            wrapMode: Text.WordWrap
                                            Layout.fillWidth: true
                                            color: Theme.on_surface_variant
                                            font.family: Theme.fontFamily; font.pixelSize: 11
                                        }

                                        Repeater {
                                            model: HyprSettings.history
                                            delegate: Rectangle {
                                                id: hRow
                                                required property var modelData
                                                Layout.fillWidth: true
                                                height: 36; radius: Config.cornerRadius
                                                color: Theme.surface
                                                border.width: 1; border.color: Theme.outline_variant

                                                RowLayout {
                                                    anchors.fill: parent
                                                    anchors.leftMargin: 10; anchors.rightMargin: 8
                                                    spacing: 8

                                                    Text {
                                                        Layout.fillWidth: true
                                                        text: hRow.modelData.label + ":  " + String(hRow.modelData.oldVal) + " → " + String(hRow.modelData.newVal)
                                                        elide: Text.ElideRight
                                                        color: Theme.foreground
                                                        font.family: Theme.fontFamily; font.pixelSize: 11
                                                    }

                                                    Rectangle {
                                                        width: 54; height: 22; radius: Config.cornerRadius
                                                        color: uOneM.containsMouse ? Theme.warning : "transparent"
                                                        border.width: 1; border.color: Theme.alpha(Theme.warning, 0.65)
                                                        Text {
                                                            anchors.centerIn: parent; text: "Undo"
                                                            color: uOneM.containsMouse ? Theme.on_primary : Theme.warning
                                                            font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true
                                                        }
                                                        MouseArea {
                                                            id: uOneM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                            onClicked: HyprSettings.undoOne(hRow.modelData.id)
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }

                                    // ========================================
                                    // 2. HYPRLAND (Lazy-loaded HyprlandSettingsPanel)
                                    // ========================================
                                    Loader {
                                        id: hyprTabLoader
                                        readonly property bool shouldShow: win.showCard("hyprland", "hyprland gaps in out border size rounding layout dwindle master scrolling monocle floating windows snap split tiling windows 11 drag edge quarter halves thirds columns assist layouts unsnap direction opacity active inactive dim blur passes size animations")
                                        visible: shouldShow
                                        active: root.open && shouldShow
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: item ? item.implicitHeight : 0
                                        sourceComponent: HyprlandSettingsPanel {
                                            width: hyprTabLoader.width
                                            searchQuery: win.searching ? root.searchQuery : ""
                                        }
                                    }

                                    // ========================================
                                    // 2B. WINDOW RULES (Lazy-loaded WindowRulesPanel)
                                    // ========================================
                                    Loader {
                                        id: rulesTabLoader
                                        readonly property bool shouldShow: win.showCard("rules", "window rules per app float center pin workspace opacity size blur class title hyprland")
                                        visible: shouldShow
                                        active: root.open && shouldShow
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: item ? item.implicitHeight : 0
                                        sourceComponent: WindowRulesPanel {
                                            width: rulesTabLoader.width
                                            searchQuery: win.searching ? root.searchQuery : ""
                                        }
                                    }

                                    // ========================================
                                    // 3. INPUT & DEVICES (Lazy-loaded InputSettingsPanel)
                                    // ========================================
                                    Loader {
                                        id: inputTabLoader
                                        readonly property bool shouldShow: win.showCard("input", "input keyboard layout repeat rate delay mouse pointer sensitivity follow focus touchpad natural scroll tap click")
                                        visible: shouldShow
                                        active: root.open && shouldShow
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: item ? item.implicitHeight : 0
                                        sourceComponent: InputSettingsPanel {
                                            width: inputTabLoader.width
                                            searchQuery: win.searching ? root.searchQuery : ""
                                        }
                                    }

                                    // ========================================
                                    // 4. KEYBINDS (Lazy-loaded Categorized + Custom Overrides)
                                    // ========================================
                                    Loader {
                                        id: keybindsTabLoader
                                        readonly property bool shouldShow: win.showCard("keybinds", "keybinds shortcuts hotkeys super tab bindings conflict custom lua")
                                        visible: shouldShow
                                        active: root.open && shouldShow
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: item ? item.implicitHeight : 0
                                        sourceComponent: KeybindsPanel {
                                            width: keybindsTabLoader.width
                                            active: root.open && keybindsTabLoader.shouldShow
                                            searchQuery: win.searching ? root.searchQuery : ""
                                        }
                                    }

                                    // ========================================
                                    // 5. APPEARANCE & THEME (Lazy-loaded AppearanceSettingsPanel)
                                    // ========================================
                                    Loader {
                                        id: appearanceTabLoader
                                        readonly property bool shouldShow: win.showCard("appearance", "appearance theme dark light corner radius font scale typography dtheme preset inspiration palette nord catppuccin tokyo gruvbox dracula vercel strength wallpaper background image picture awww night light warm kelvin temperature schedule day auto")
                                        visible: shouldShow
                                        active: root.open && shouldShow
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: item ? item.implicitHeight : 0
                                        sourceComponent: AppearanceSettingsPanel {
                                            width: appearanceTabLoader.width
                                            searchQuery: win.searching ? root.searchQuery : ""
                                            dthemePresets: root.dthemePresets
                                            dthemeStrengths: root.dthemeStrengths
                                            wallpapers: root.wallpapers
                                            activeWallpaper: root.activeWallpaper
                                            onStrengthUpdated: (k, v) => {
                                                const next = Object.assign({}, root.dthemeStrengths);
                                                next[k] = v;
                                                root.dthemeStrengths = next;
                                            }
                                            onWallpaperPicked: (p) => { root.activeWallpaper = p; }
                                            onFullPickerRequested: {
                                                root.closePanel();
                                                Quickshell.execDetached(["quickshell", "ipc", "call", "wallpaper", "open"]);
                                            }
                                        }
                                    }

                                    // ========================================
                                    // 6. BAR, DESKTOP & OSD (Lazy-loaded BarDesktopSettingsPanel)
                                    // ========================================
                                    Loader {
                                        id: barTabLoader
                                        readonly property bool shouldShow: win.showCard("bar", "bar editor height margin auto hide transparent smart contrast readability auto color text icons folder names opacity desktop widgets snap osd stack rotate focus preset modules left right order workspaces media activity clock tray caffeine wifi bluetooth notifications battery")
                                        visible: shouldShow
                                        active: root.open && shouldShow
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: item ? item.implicitHeight : 0
                                        sourceComponent: BarDesktopSettingsPanel {
                                            width: barTabLoader.width
                                            searchQuery: win.searching ? root.searchQuery : ""
                                        }
                                    }

                                    // ========================================
                                    // 6. DISPLAYS (Lazy-loaded DisplayPanel)
                                    // ========================================
                                    SettingCard {
                                        id: displayCard
                                        visible: win.showCard("displays", "display monitor resolution scale refresh rate extend mirror brightness ddc")
                                        Loader {
                                            id: displayTabLoader
                                            active: root.open && displayCard.visible
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: item ? item.implicitHeight : 0
                                            sourceComponent: DisplayPanel {
                                                width: displayTabLoader.width
                                                showBack: false
                                                active: root.open && displayCard.visible
                                            }
                                        }
                                    }

                                    // ========================================
                                    // 7. NETWORK & BLUETOOTH (Lazy-loaded shared panels)
                                    // ========================================
                                    SettingCard {
                                        id: wifiCard
                                        visible: win.showCard("network", "network wifi ethernet wired vpn wireguard tailscale hotspot internet")
                                        Loader {
                                            id: wifiTabLoader
                                            active: root.open && wifiCard.visible
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: item ? item.implicitHeight : 0
                                            sourceComponent: WifiPanel {
                                                width: wifiTabLoader.width
                                                showBack: false
                                                active: root.open && wifiCard.visible
                                            }
                                        }
                                    }

                                    SettingCard {
                                        id: btCard
                                        visible: win.showCard("network", "bluetooth devices headphones audio pair connect")
                                        Loader {
                                            id: btTabLoader
                                            active: root.open && btCard.visible
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: item ? item.implicitHeight : 0
                                            sourceComponent: BluetoothPanel {
                                                width: btTabLoader.width
                                                showBack: false
                                                active: root.open && btCard.visible
                                            }
                                        }
                                    }

                                    // ========================================
                                    // 8. AUDIO, POWER & CONTEXT MODES
                                    // ========================================
                                    SettingCard {
                                        visible: win.showCard("power", "focus presentation night context mode dnd pomodoro")
                                        heading: "CONTEXT MODES"
                                        detail: FocusModes.activeMode ? ("Active: " + FocusModes.getMeta(FocusModes.activeMode).label) : "Normal"

                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 8

                                            Repeater {
                                                model: ["focus", "presentation", "night"]
                                                delegate: Rectangle {
                                                    id: fmBtn
                                                    required property string modelData
                                                    readonly property var meta: FocusModes.getMeta(modelData)
                                                    readonly property bool isOn: FocusModes.activeMode === modelData

                                                    Layout.fillWidth: true
                                                    implicitHeight: 58
                                                    radius: Config.cornerRadius
                                                    color: isOn ? Theme.primary : (fmM.containsMouse ? Theme.surface_variant : Theme.surface)
                                                    border.width: 1
                                                    border.color: isOn ? Theme.primary : Theme.outline_variant

                                                    ColumnLayout {
                                                        anchors.fill: parent
                                                        anchors.margins: 8
                                                        spacing: 2
                                                        Row {
                                                            spacing: 6
                                                            Text { text: fmBtn.meta.icon; color: fmBtn.isOn ? Theme.on_primary : Theme.primary; font.family: Theme.fontFamily; font.pixelSize: 13 }
                                                            Text { text: fmBtn.meta.label; color: fmBtn.isOn ? Theme.on_primary : Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true }
                                                        }
                                                        Text {
                                                            Layout.fillWidth: true
                                                            text: fmBtn.meta.desc
                                                            elide: Text.ElideRight
                                                            color: fmBtn.isOn ? Theme.alpha(Theme.on_primary, 0.85) : Theme.on_surface_variant
                                                            font.family: Theme.fontFamily; font.pixelSize: 9
                                                        }
                                                    }

                                                    MouseArea {
                                                        id: fmM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                        onClicked: FocusModes.toggleMode(fmBtn.modelData)
                                                    }
                                                }
                                            }
                                        }
                                    }

                                    SettingCard {
                                        id: audioCard
                                        visible: win.showCard("power", "audio volume mixer output input microphone speaker streams")
                                        Loader {
                                            id: audioTabLoader
                                            active: root.open && audioCard.visible
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: item ? item.implicitHeight : 0
                                            sourceComponent: AudioPanel {
                                                width: audioTabLoader.width
                                                showBack: false
                                                onRequestDismiss: root.closePanel()
                                            }
                                        }
                                    }

                                    SettingCard {
                                        id: batteryCard
                                        visible: win.showCard("power", "battery power profile charge limit 80 saver balanced performance auto ac")
                                        Loader {
                                            id: batteryTabLoader
                                            active: root.open && batteryCard.visible
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: item ? item.implicitHeight : 0
                                            sourceComponent: BatteryPanel {
                                                width: batteryTabLoader.width
                                                showBack: false
                                                active: root.open && batteryCard.visible
                                            }
                                        }
                                    }

                                    // ========================================
                                    // 9. LAUNCHER & DSEARCH (Lazy-loaded LauncherSearchPanel)
                                    // ========================================
                                    Loader {
                                        id: launcherTabLoader
                                        readonly property bool shouldShow: win.showCard("launcher", "launcher dsearch search engine terminal wallpaper screenshot recording directory path file filters extensions exclude hide ocr vision captions pdf embeddings battery limit depth bangs reindex")
                                        visible: shouldShow
                                        active: root.open && shouldShow
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: item ? item.implicitHeight : 0
                                        sourceComponent: LauncherSearchPanel {
                                            width: launcherTabLoader.width
                                            active: root.open && launcherTabLoader.shouldShow
                                            searchQuery: win.searching ? root.searchQuery : ""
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
}
