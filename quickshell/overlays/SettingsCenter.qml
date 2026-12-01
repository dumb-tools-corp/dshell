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
        { id: "overview",   glyph: "󰕮", label: "Overview",        desc: "System snapshot, quick actions & session undo" },
        { id: "hyprland",   glyph: "󰖲", label: "Hyprland",        desc: "Window gaps, borders, rounding, blur & animations" },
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
        if (sec === "overview" || sec === "hyprland" || sec === "input") HyprSettings.refresh();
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

        PanelWindow {
            id: win
            screen: root.targetScreen
            anchors { top: true; bottom: true; left: true; right: true }
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-settings-center"
            WlrLayershell.keyboardFocus: root.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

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
                                        text: root.searchQuery
                                        onTextChanged: root.searchQuery = text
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
                                    // 1. OVERVIEW
                                    // ========================================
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
                                    // 2. HYPRLAND (Layout, Gaps, Borders, Opacity, Blur, Animations)
                                    // ========================================
                                    SettingCard {
                                        visible: win.showCard("hyprland", "hyprland gaps in out border size rounding layout dwindle master windows")
                                        heading: "GAPS, BORDERS & LAYOUT"
                                        detail: "Live via hyprctl"

                                        SettingStepperRow {
                                            title: "Inner window gaps (gaps_in)"
                                            subtitle: "Space between adjacent tiled windows"
                                            value: HyprSettings.gapsIn; minVal: 0; maxVal: 32; step: 1; suffix: "px"
                                            onChanged: (v) => HyprSettings.setHypr("general.gaps_in", v, "Inner gaps")
                                        }
                                        Divider {}
                                        SettingStepperRow {
                                            title: "Outer screen gaps (gaps_out)"
                                            subtitle: "Distance from bar & screen edges (popups sync automatically)"
                                            value: HyprSettings.gapsOut; minVal: 0; maxVal: 40; step: 1; suffix: "px"
                                            onChanged: (v) => HyprSettings.setHypr("general.gaps_out", v, "Outer gaps")
                                        }
                                        Divider {}
                                        SettingStepperRow {
                                            title: "Window border width"
                                            subtitle: "Thickness of focused & unfocused window borders"
                                            value: HyprSettings.borderSize; minVal: 0; maxVal: 6; step: 1; suffix: "px"
                                            onChanged: (v) => HyprSettings.setHypr("general.border_size", v, "Border size")
                                        }
                                        Divider {}
                                        SettingStepperRow {
                                            title: "Window corner rounding"
                                            subtitle: "Corner radius of tiled & floating windows"
                                            value: HyprSettings.rounding; minVal: 0; maxVal: 24; step: 2; suffix: "px"
                                            onChanged: (v) => HyprSettings.setHypr("decoration.rounding", v, "Window rounding")
                                        }
                                        Divider {}
                                        SettingChoiceRow {
                                            title: "Tiling layout"
                                            currentValue: HyprSettings.layout
                                            choices: [
                                                { label: "Dwindle", value: "dwindle" },
                                                { label: "Master",  value: "master" }
                                            ]
                                            onPicked: (v) => HyprSettings.setHypr("general.layout", v, "Hyprland layout")
                                        }
                                    }

                                    SettingCard {
                                        visible: win.showCard("hyprland", "hyprland opacity active inactive dim blur passes size animations")
                                        heading: "OPACITY, BLUR & ANIMATIONS"

                                        SettingStepperRow {
                                            title: "Active window opacity"
                                            value: HyprSettings.activeOpacity; minVal: 0.5; maxVal: 1.0; step: 0.02; decimals: 2
                                            onChanged: (v) => HyprSettings.setHypr("decoration.active_opacity", v, "Active opacity")
                                        }
                                        Divider {}
                                        SettingStepperRow {
                                            title: "Inactive window opacity"
                                            value: HyprSettings.inactiveOpacity; minVal: 0.5; maxVal: 1.0; step: 0.02; decimals: 2
                                            onChanged: (v) => HyprSettings.setHypr("decoration.inactive_opacity", v, "Inactive opacity")
                                        }
                                        Divider {}
                                        SettingToggleRow {
                                            title: "Dim inactive windows"
                                            subtitle: "Subtly darken unfocused windows"
                                            checked: HyprSettings.dimInactive
                                            onToggled: HyprSettings.setHypr("decoration.dim_inactive", !HyprSettings.dimInactive, "Dim inactive")
                                        }
                                        Divider {}
                                        SettingStepperRow {
                                            visible: HyprSettings.dimInactive
                                            title: "Inactive dim strength"
                                            value: HyprSettings.dimStrength; minVal: 0.0; maxVal: 0.5; step: 0.05; decimals: 2
                                            onChanged: (v) => HyprSettings.setHypr("decoration.dim_strength", v, "Dim strength")
                                        }
                                        Divider { visible: HyprSettings.dimInactive }
                                        SettingToggleRow {
                                            title: "Background blur"
                                            subtitle: "Dual-kawase blur behind translucent windows"
                                            checked: HyprSettings.blurEnabled
                                            onToggled: HyprSettings.setHypr("decoration.blur.enabled", !HyprSettings.blurEnabled, "Blur enabled")
                                        }
                                        Divider { visible: HyprSettings.blurEnabled }
                                        SettingStepperRow {
                                            visible: HyprSettings.blurEnabled
                                            title: "Blur size"
                                            value: HyprSettings.blurSize; minVal: 1; maxVal: 20; step: 1
                                            onChanged: (v) => HyprSettings.setHypr("decoration.blur.size", v, "Blur size")
                                        }
                                        Divider { visible: HyprSettings.blurEnabled }
                                        SettingStepperRow {
                                            visible: HyprSettings.blurEnabled
                                            title: "Blur passes"
                                            value: HyprSettings.blurPasses; minVal: 1; maxVal: 5; step: 1
                                            onChanged: (v) => HyprSettings.setHypr("decoration.blur.passes", v, "Blur passes")
                                        }
                                        Divider {}
                                        SettingToggleRow {
                                            title: "Compositor animations"
                                            subtitle: "Window open, close & workspace slide transitions"
                                            checked: HyprSettings.animationsEnabled
                                            onToggled: HyprSettings.setHypr("animations.enabled", !HyprSettings.animationsEnabled, "Animations")
                                        }
                                    }

                                    // ========================================
                                    // 3. INPUT & DEVICES
                                    // ========================================
                                    SettingCard {
                                        visible: win.showCard("input", "input keyboard layout repeat rate delay mouse sensitivity follow touchpad natural scroll tap click")
                                        heading: "KEYBOARD"

                                        SettingChoiceRow {
                                            title: "Keyboard layout"
                                            currentValue: HyprSettings.kbLayout
                                            choices: [
                                                { label: "US", value: "us" },
                                                { label: "UK", value: "gb" },
                                                { label: "DE", value: "de" },
                                                { label: "FR", value: "fr" }
                                            ]
                                            onPicked: (v) => HyprSettings.setHypr("input.kb_layout", v, "Keyboard layout")
                                        }
                                        Divider {}
                                        SettingStepperRow {
                                            title: "Key repeat rate"
                                            subtitle: "Repeats per second when holding a key"
                                            value: HyprSettings.repeatRate; minVal: 15; maxVal: 60; step: 5; suffix: "/s"
                                            onChanged: (v) => HyprSettings.setHypr("input.repeat_rate", v, "Repeat rate")
                                        }
                                        Divider {}
                                        SettingStepperRow {
                                            title: "Key repeat delay"
                                            subtitle: "Delay before key repeat starts"
                                            value: HyprSettings.repeatDelay; minVal: 150; maxVal: 800; step: 50; suffix: "ms"
                                            onChanged: (v) => HyprSettings.setHypr("input.repeat_delay", v, "Repeat delay")
                                        }
                                    }

                                    SettingCard {
                                        visible: win.showCard("input", "input mouse pointer sensitivity follow focus touchpad natural scroll tap click")
                                        heading: "POINTER & TOUCHPAD"

                                        SettingChoiceRow {
                                            title: "Focus follows mouse"
                                            subtitle: "How pointer hover changes active window focus"
                                            currentValue: HyprSettings.followMouse
                                            choices: [
                                                { label: "Click",  value: 0 },
                                                { label: "Hover",  value: 1 },
                                                { label: "Strict", value: 2 }
                                            ]
                                            onPicked: (v) => HyprSettings.setHypr("input.follow_mouse", v, "Follow mouse")
                                        }
                                        Divider {}
                                        SettingStepperRow {
                                            title: "Pointer sensitivity"
                                            subtitle: "Acceleration offset (-1.0 to +1.0)"
                                            value: HyprSettings.sensitivity; minVal: -1.0; maxVal: 1.0; step: 0.1; decimals: 1
                                            onChanged: (v) => HyprSettings.setHypr("input.sensitivity", v, "Pointer sensitivity")
                                        }
                                        Divider {}
                                        SettingToggleRow {
                                            title: "Touchpad natural scrolling"
                                            subtitle: "Content follows finger direction"
                                            checked: HyprSettings.naturalScroll
                                            onToggled: HyprSettings.setHypr("input.touchpad.natural_scroll", !HyprSettings.naturalScroll, "Natural scroll")
                                        }
                                        Divider {}
                                        SettingToggleRow {
                                            title: "Touchpad tap-to-click"
                                            subtitle: "Single tap acts as left click"
                                            checked: HyprSettings.tapToClick
                                            onToggled: HyprSettings.setHypr("input.touchpad.tap_to_click", !HyprSettings.tapToClick, "Tap to click")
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
                                    // 5. APPEARANCE & THEME
                                    // ========================================
                                    SettingCard {
                                        visible: win.showCard("appearance", "appearance theme dark light corner radius font scale typography dtheme")
                                        heading: "THEME & TYPOGRAPHY"

                                        SettingChoiceRow {
                                            title: "Theme mode"
                                            subtitle: "Generated by dtheme across Hyprland, Quickshell & GTK"
                                            currentValue: Theme.mode
                                            choices: [
                                                { label: "Dark",  value: "dark" },
                                                { label: "Light", value: "light" }
                                            ]
                                            onPicked: (v) => Theme.setMode(v)
                                        }
                                        Divider {}
                                        SettingChoiceRow {
                                            title: "Shell corner radius"
                                            subtitle: "Applies to popups, cards, tiles & floating bar"
                                            currentValue: Config.cornerRadius
                                            choices: [
                                                { label: "Sharp", value: 0 },
                                                { label: "4px",   value: 4 },
                                                { label: "8px",   value: 8 },
                                                { label: "12px",  value: 12 }
                                            ]
                                            onPicked: (v) => HyprSettings.setConfig("cornerRadius", v, "Shell corner radius")
                                        }
                                        Divider {}
                                        SettingChoiceRow {
                                            title: "UI font scale"
                                            currentValue: Config.fontScale
                                            choices: [
                                                { label: "0.9×", value: 0.9 },
                                                { label: "1.0×", value: 1.0 },
                                                { label: "1.1×", value: 1.1 },
                                                { label: "1.2×", value: 1.2 }
                                            ]
                                            onPicked: (v) => HyprSettings.setConfig("fontScale", v, "Font scale")
                                        }
                                    }

                                    SettingCard {
                                        visible: win.showCard("appearance", "dtheme preset inspiration palette nord catppuccin tokyo gruvbox dracula vercel strength wallpaper")
                                        heading: "DTHEME INSPIRATION PRESETS"
                                        detail: "Active: " + Theme.inspiration

                                        Flow {
                                            Layout.fillWidth: true
                                            spacing: 6

                                            Repeater {
                                                model: root.dthemePresets
                                                delegate: Rectangle {
                                                    id: preChip
                                                    required property string modelData
                                                    readonly property bool sel: Theme.inspiration === modelData
                                                    width: preLbl.implicitWidth + 16
                                                    height: 26; radius: Config.cornerRadius
                                                    color: sel ? Theme.primary : (preM.containsMouse ? Theme.surface_variant : Theme.surface)
                                                    border.width: 1; border.color: sel ? Theme.primary : Theme.outline_variant
                                                    Text {
                                                        id: preLbl; anchors.centerIn: parent
                                                        text: preChip.modelData
                                                        color: preChip.sel ? Theme.on_primary : Theme.foreground
                                                        font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: preChip.sel
                                                    }
                                                    MouseArea {
                                                        id: preM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                        onClicked: Theme.setPreset(preChip.modelData)
                                                    }
                                                }
                                            }
                                        }

                                        Divider {}

                                        SettingChoiceRow {
                                            title: "Surface preset strength"
                                            subtitle: "0.0 = wallpaper-derived · 1.0 = pure preset"
                                            currentValue: Number(root.dthemeStrengths.surfaces || 1.0).toFixed(2)
                                            choices: [
                                                { label: "0.0", value: "0.00" },
                                                { label: "0.35", value: "0.35" },
                                                { label: "0.65", value: "0.65" },
                                                { label: "1.0", value: "1.00" }
                                            ]
                                            onPicked: (v) => {
                                                Theme.setStrength("surfaces", v);
                                                const next = Object.assign({}, root.dthemeStrengths); next.surfaces = Number(v); root.dthemeStrengths = next;
                                            }
                                        }
                                        Divider {}
                                        SettingChoiceRow {
                                            title: "Accent preset strength"
                                            subtitle: "Blend accent color between wallpaper and preset"
                                            currentValue: Number(root.dthemeStrengths.accents || 0.0).toFixed(2)
                                            choices: [
                                                { label: "0.0", value: "0.00" },
                                                { label: "0.35", value: "0.35" },
                                                { label: "0.65", value: "0.65" },
                                                { label: "1.0", value: "1.00" }
                                            ]
                                            onPicked: (v) => {
                                                Theme.setStrength("accents", v);
                                                const next = Object.assign({}, root.dthemeStrengths); next.accents = Number(v); root.dthemeStrengths = next;
                                            }
                                        }
                                        Divider {}
                                        SettingChoiceRow {
                                            title: "Global blend strength"
                                            currentValue: Number(root.dthemeStrengths.global || 0.5).toFixed(2)
                                            choices: [
                                                { label: "0.0", value: "0.00" },
                                                { label: "0.50", value: "0.50" },
                                                { label: "0.75", value: "0.75" },
                                                { label: "1.0", value: "1.00" }
                                            ]
                                            onPicked: (v) => {
                                                Theme.setStrength("global", v);
                                                const next = Object.assign({}, root.dthemeStrengths); next.global = Number(v); root.dthemeStrengths = next;
                                            }
                                        }
                                    }

                                    SettingCard {
                                        visible: win.showCard("appearance", "wallpaper background image picture theme awww")
                                        heading: "QUICK WALLPAPER STRIP"
                                        detail: root.wallpapers.length + " recent"

                                        GridLayout {
                                            visible: root.wallpapers.length > 0
                                            Layout.fillWidth: true
                                            columns: 4
                                            columnSpacing: 8
                                            rowSpacing: 8

                                            Repeater {
                                                model: root.wallpapers.slice(0, 8)
                                                delegate: Rectangle {
                                                    id: wpCard
                                                    required property var modelData
                                                    readonly property bool isCur: root.activeWallpaper === modelData.path
                                                    Layout.fillWidth: true
                                                    Layout.preferredHeight: 68
                                                    radius: Config.cornerRadius
                                                    color: Theme.background
                                                    border.width: isCur ? 2 : 1
                                                    border.color: isCur ? Theme.primary : (wpM.containsMouse ? Theme.foreground : Theme.outline_variant)
                                                    clip: true

                                                    Image {
                                                        anchors.fill: parent
                                                        source: (wpCard.modelData.thumb || wpCard.modelData.path) ? ("file://" + (wpCard.modelData.thumb || wpCard.modelData.path)) : ""
                                                        fillMode: Image.PreserveAspectCrop
                                                        asynchronous: true
                                                        sourceSize.width: 220
                                                        sourceSize.height: 124
                                                    }

                                                    Rectangle {
                                                        visible: wpCard.isCur
                                                        anchors.top: parent.top; anchors.right: parent.right; anchors.margins: 4
                                                        width: 16; height: 16; radius: Config.cornerRadius
                                                        color: Theme.primary
                                                        Text { anchors.centerIn: parent; text: "✓"; color: Theme.on_primary; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true }
                                                    }

                                                    MouseArea {
                                                        id: wpM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                        onClicked: {
                                                            root.activeWallpaper = wpCard.modelData.path;
                                                            Theme.applyWallpaper(wpCard.modelData.path);
                                                        }
                                                    }
                                                }
                                            }
                                        }

                                        FooterButton {
                                            glyph: "󰸉"
                                            label: "Open Full Wallpaper Picker…"
                                            onClicked: {
                                                root.closePanel();
                                                Quickshell.execDetached(["quickshell", "ipc", "call", "wallpaper", "open"]);
                                            }
                                        }
                                    }

                                    SettingCard {
                                        visible: win.showCard("appearance", "night light warm kelvin temperature schedule day auto theme")
                                        heading: "NIGHT LIGHT & DAY/NIGHT SCHEDULE"

                                        SettingToggleRow {
                                            title: "Night Light blue-light filter"
                                            subtitle: "Uses hyprsunset or Hyprland GLSL screen shader"
                                            checked: NightLight.enabled
                                            onToggled: NightLight.toggle()
                                        }
                                        Divider {}
                                        SettingChoiceRow {
                                            title: "Color temperature"
                                            currentValue: NightLight.temp
                                            choices: [
                                                { label: "2700K (Warm)",    value: "2700K" },
                                                { label: "3400K (Neutral)", value: "3400K" },
                                                { label: "4200K (Mild)",    value: "4200K" }
                                            ]
                                            onPicked: (v) => NightLight.setTemp(v)
                                        }
                                        Divider {}
                                        SettingToggleRow {
                                            title: "Auto Day / Night theme schedule"
                                            subtitle: "Automatically switch Light/Dark & Night Light by time of day"
                                            checked: Config.autoThemeSchedule
                                            onToggled: HyprSettings.setConfig("autoThemeSchedule", !Config.autoThemeSchedule, "Auto schedule")
                                        }
                                        Divider { visible: Config.autoThemeSchedule }
                                        SettingStepperRow {
                                            visible: Config.autoThemeSchedule
                                            title: "Day theme start hour"
                                            value: Config.dayThemeHour; minVal: 4; maxVal: 12; step: 1; suffix: ":00"
                                            onChanged: (v) => HyprSettings.setConfig("dayThemeHour", v, "Day start hour")
                                        }
                                        Divider { visible: Config.autoThemeSchedule }
                                        SettingStepperRow {
                                            visible: Config.autoThemeSchedule
                                            title: "Night theme start hour"
                                            value: Config.nightThemeHour; minVal: 16; maxVal: 23; step: 1; suffix: ":00"
                                            onChanged: (v) => HyprSettings.setConfig("nightThemeHour", v, "Night start hour")
                                        }
                                    }

                                    // ========================================
                                    // 5. BAR & DESKTOP
                                    // ========================================
                                    SettingCard {
                                        visible: win.showCard("bar", "bar height margin auto hide transparent smart contrast opacity desktop widgets snap")
                                        heading: "TOP BAR GEOMETRY & BEHAVIOUR"

                                        SettingChoiceRow {
                                            title: "Bar height"
                                            currentValue: Config.barHeight
                                            choices: [
                                                { label: "22px", value: 22 },
                                                { label: "26px", value: 26 },
                                                { label: "30px", value: 30 },
                                                { label: "34px", value: 34 }
                                            ]
                                            onPicked: (v) => HyprSettings.setConfig("barHeight", v, "Bar height")
                                        }
                                        Divider {}
                                        SettingChoiceRow {
                                            title: "Bar outer margin"
                                            currentValue: Config.barMargin
                                            choices: [
                                                { label: "0px",  value: 0 },
                                                { label: "4px",  value: 4 },
                                                { label: "8px",  value: 8 },
                                                { label: "11px", value: 11 }
                                            ]
                                            onPicked: (v) => HyprSettings.setConfig("barMargin", v, "Bar margin")
                                        }
                                        Divider {}
                                        SettingToggleRow {
                                            title: "Auto-hide top bar"
                                            subtitle: "Slide away when idle; reveal on top-edge hover"
                                            checked: Config.autoHideBar
                                            onToggled: HyprSettings.setConfig("autoHideBar", !Config.autoHideBar, "Auto-hide bar")
                                        }
                                        Divider {}
                                        SettingToggleRow {
                                            title: "Transparent top bar"
                                            subtitle: "Per-module wallpaper contrast (updates once per wallpaper)"
                                            checked: Config.barTransparent
                                            onToggled: {
                                                const next = !Config.barTransparent;
                                                HyprSettings.setConfig("barTransparent", next, "Transparent bar");
                                                if (next && Config.barOpacity >= 0.7) Config.set("barOpacity", 0.0);
                                                else if (!next && Config.barOpacity < 0.5) Config.set("barOpacity", 1.0);
                                            }
                                        }
                                        Divider {}
                                        SettingToggleRow {
                                            title: "Desktop widgets surface"
                                            subtitle: "Show draggable widgets and pinned folders on desktop"
                                            checked: Config.desktopWidgetsEnabled
                                            onToggled: HyprSettings.setConfig("desktopWidgetsEnabled", !Config.desktopWidgetsEnabled, "Desktop widgets")
                                        }
                                        Divider {}
                                        SettingToggleRow {
                                            title: "Snap desktop widgets to grid & edges"
                                            checked: Config.desktopGridSnap
                                            onToggled: HyprSettings.setConfig("desktopGridSnap", !Config.desktopGridSnap, "Widget snap")
                                        }
                                    }

                                    SettingCard {
                                        visible: win.showCard("bar", "bar modules workspaces media activity clock tray caffeine wifi bluetooth notifications battery")
                                        heading: "BAR MODULES"

                                        GridLayout {
                                            Layout.fillWidth: true
                                            columns: 2
                                            columnSpacing: 20
                                            rowSpacing: 8

                                            Repeater {
                                                model: [
                                                    { label: "Workspaces",       key: "showWorkspaces" },
                                                    { label: "Media (MPRIS)",    key: "showMpris" },
                                                    { label: "Activity Pill",    key: "showActivityPill" },
                                                    { label: "Clock",            key: "showClock" },
                                                    { label: "System Telemetry", key: "showSystemTelemetry" },
                                                    { label: "System Tray",      key: "showTray" },
                                                    { label: "Caffeine",         key: "showCaffeine" },
                                                    { label: "Network",          key: "showNetwork" },
                                                    { label: "Bluetooth",        key: "showBluetooth" },
                                                    { label: "Notifications",    key: "showNotificationsBell" },
                                                    { label: "Battery",          key: "showBattery" }
                                                ]
                                                delegate: RowLayout {
                                                    id: bmRow
                                                    required property var modelData
                                                    Layout.fillWidth: true
                                                    Text {
                                                        Layout.fillWidth: true
                                                        text: bmRow.modelData.label
                                                        color: Theme.foreground
                                                        font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall
                                                    }
                                                    ToggleSwitch {
                                                        checked: !!Config[bmRow.modelData.key]
                                                        onToggled: HyprSettings.setConfig(bmRow.modelData.key, !Config[bmRow.modelData.key], bmRow.modelData.label)
                                                    }
                                                }
                                            }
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
