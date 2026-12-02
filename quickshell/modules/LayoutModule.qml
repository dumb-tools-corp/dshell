import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import ".."

// Standalone Hyprland Layout Mode bar module (toggleable via Config.showLayout).
// Supports all 5 Hyprland layouts: dwindle, master, scrolling, monocle, lua:floating.
// Left-click / scroll = cycle layouts; Right-click = open layout picker popover.
Rectangle {
    id: root

    property var parentBar: null
    property color fgColor: Theme.foreground
    property color mutedColor: Theme.color15
    property color hoverColor: Theme.alpha(Theme.foreground, 0.08)
    property bool useScrim: false
    property color scrimColor: "transparent"
    property color scrimBorder: "transparent"

    readonly property var hyprLayouts: [
        { id: "dwindle",      label: "Dwindle",   glyph: "󰕰", desc: "Binary split tree" },
        { id: "master",       label: "Master",    glyph: "󰕴", desc: "Primary pane + stack" },
        { id: "scrolling",    label: "Scrolling", glyph: "󰌨", desc: "Horizontal columns" },
        { id: "monocle",      label: "Monocle",   glyph: "󰊓", desc: "Full-area single pane" },
        { id: "lua:floating", label: "Floating",  glyph: "󰖲", desc: "Free-floating windows" }
    ]

    function normalizeLayout(layoutId) {
        const clean = String(layoutId || "dwindle").trim().toLowerCase().replace(/[^a-z0-9_:-]/g, "");
        if (clean === "floating" || clean === "lua:floating") return "lua:floating";
        return clean || "dwindle";
    }

    property string currentLayout: normalizeLayout(ShellState.activeLayout || "dwindle")
    property bool menuOpen: false

    onMenuOpenChanged: {
        if (!root.parentBar) return;
        if (menuOpen) {
            if (root.parentBar.activePopup !== "layout") root.parentBar.activePopup = "layout";
        } else {
            if (root.parentBar.activePopup === "layout") root.parentBar.activePopup = "";
        }
    }

    Connections {
        target: root.parentBar
        ignoreUnknownSignals: true
        function onActivePopupChanged() {
            if (root.menuOpen && root.parentBar && root.parentBar.activePopup !== "layout") {
                root.menuOpen = false;
            }
        }
    }

    readonly property var currentLayoutMeta: {
        const k = root.normalizeLayout(root.currentLayout || "dwindle");
        for (let i = 0; i < hyprLayouts.length; i++) {
            if (hyprLayouts[i].id === k) return hyprLayouts[i];
        }
        const labelBase = k.replace(/^lua:/, "");
        return { id: k, label: labelBase.charAt(0).toUpperCase() + labelBase.slice(1), glyph: "󰕰", desc: "Custom layout" };
    }

    readonly property bool isHovered: layHover.hovered && (!parentBar || parentBar.pointerInsideBar)

    visible: Config.showLayout
    width: visible ? (layRow.implicitWidth + 14) : 0
    height: Theme.barHeight
    radius: Theme.moduleRadius
    color: (isHovered || menuOpen) ? root.hoverColor : "transparent"

    function applyLayout(layoutId) {
        const target = root.normalizeLayout(layoutId);
        if (!target) return;
        root.menuOpen = false;
        root.currentLayout = target;
        ShellState.activeLayout = target;
        const lua = "local ws = hl.get_active_workspace(); if ws and ws.addressable_name then if hypr_floating_layout then hypr_floating_layout.set_workspace_layout(ws, '" + target + "') else hl.workspace_rule({ workspace = ws.addressable_name, layout = '" + target + "' }) end end";
        Quickshell.execDetached(["sh", "-c", "hyprctl eval \"$1\" >/dev/null 2>&1 && quickshell ipc call osd layout \"$2\" >/dev/null 2>&1", "_", lua, target]);
    }

    function cycleLayout(step) {
        const list = root.hyprLayouts;
        const cur = root.normalizeLayout(root.currentLayout || "dwindle");
        let idx = 0;
        for (let i = 0; i < list.length; i++) {
            if (list[i].id === cur) { idx = i; break; }
        }
        const nextIdx = (idx + step + list.length) % list.length;
        root.applyLayout(list[nextIdx].id);
    }

    function refreshActiveLayout() {
        if (!activeWsProc.running) activeWsProc.running = true;
    }

    Connections {
        target: ShellState
        function onActiveLayoutChanged() {
            const norm = root.normalizeLayout(ShellState.activeLayout);
            if (norm && norm !== root.currentLayout) {
                root.currentLayout = norm;
            }
        }
    }

    Timer {
        id: refreshDebounce
        interval: 90
        repeat: false
        onTriggered: root.refreshActiveLayout()
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            const name = event ? String(event.name || "") : "";
            if (name === "workspace" || name === "workspacev2" || name === "focusedmon" || name === "configreloaded") {
                refreshDebounce.restart();
            }
        }
    }

    Process {
        id: activeWsProc
        command: ["sh", "-c", "hyprctl activeworkspace -j 2>/dev/null || echo '{}'"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const obj = JSON.parse(text);
                    const rawLay = String(obj.tiledLayout || "").trim().toLowerCase();
                    if (rawLay.length > 0) {
                        const lay = root.normalizeLayout(rawLay);
                        root.currentLayout = lay;
                        if (ShellState.activeLayout !== lay) ShellState.activeLayout = lay;
                    }
                } catch (e) {}
            }
        }
    }

    Component.onCompleted: refreshActiveLayout()

    Rectangle {
        visible: root.useScrim && !root.isHovered && !root.menuOpen
        anchors.centerIn: parent
        width: parent.width - 2
        height: Math.max(18, Theme.barHeight - 4)
        radius: Config.cornerRadius
        color: root.scrimColor
        border.width: 1
        border.color: root.scrimBorder
        Behavior on color { ColorAnimation { duration: 180 } }
    }

    Row {
        id: layRow
        anchors.centerIn: parent
        spacing: 4

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: root.currentLayoutMeta.glyph
            color: root.currentLayout === "dwindle" ? root.mutedColor : Theme.primary
            opacity: root.currentLayout === "dwindle" ? 0.85 : 1.0
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall + 1
            style: Text.Normal
            Behavior on color { ColorAnimation { duration: 180 } }
        }
    }

    HoverHandler {
        id: layHover
        cursorShape: Qt.PointingHandCursor
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: (mouse) => {
            if (mouse.button === Qt.RightButton) {
                root.menuOpen = !root.menuOpen;
            } else {
                if (root.parentBar) root.parentBar.activePopup = "";
                root.cycleLayout(1);
            }
        }
        onWheel: (wheel) => {
            if (wheel.angleDelta.y > 0) root.cycleLayout(-1);
            else if (wheel.angleDelta.y < 0) root.cycleLayout(1);
        }
    }

    // Layout Picker Popover (right-click -> choose any Hyprland layout directly)
    LazyLoader {
        active: root.menuOpen

        PanelWindow {
            id: layoutMenuWin
            screen: root.parentBar ? root.parentBar.screen : null
            anchors { top: true; bottom: true; left: true; right: true }
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-layout-menu"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

            Shortcut {
                sequence: "Escape"
                enabled: root.menuOpen && layoutMenuWin.visible
                onActivated: root.menuOpen = false
            }

            HyprlandFocusGrab {
                windows: root.parentBar ? [layoutMenuWin, root.parentBar] : [layoutMenuWin]
                active: root.menuOpen && layoutMenuWin.visible
                onCleared: root.menuOpen = false
            }

            FocusScope {
                anchors.fill: parent
                focus: true
                Component.onCompleted: Qt.callLater(() => forceActiveFocus())
                Keys.onEscapePressed: root.menuOpen = false

                MouseArea {
                    anchors.fill: parent
                    onClicked: root.menuOpen = false
                }

                Rectangle {
                    id: layoutMenuCard
                    width: 214
                    height: layMenuCol.implicitHeight + 16
                    x: {
                        const p = root.mapToItem(null, 0, 0);
                        const base = root.parentBar ? root.parentBar.margins.left : Theme.barMargin;
                        const maxX = Math.max(Theme.popupGapLeft, layoutMenuWin.width - width - Theme.popupGapRight);
                        return Math.round(Math.max(Theme.popupGapLeft, Math.min(maxX, base + p.x)));
                    }
                    y: {
                        const isBot = Config.barPosition === "bottom";
                        const barH = root.parentBar ? root.parentBar.height : Theme.barHeight;
                        const barM = root.parentBar ? (isBot ? root.parentBar.margins.bottom : root.parentBar.margins.top) : Theme.barMargin;
                        if (isBot) {
                            return Math.max(Theme.popupGapTop, layoutMenuWin.height - barM - barH - Theme.popupGapBottom - height);
                        }
                        return barM + barH + Theme.popupGapTop;
                    }
                    radius: Theme.popupRadius
                    color: Theme.alpha(Theme.surface, 0.97)
                    border.width: Theme.popupBorderWidth
                    border.color: Theme.popupBorderColor

                    MouseArea { anchors.fill: parent }

                    ColumnLayout {
                        id: layMenuCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 8
                        spacing: 3

                        Text {
                            Layout.leftMargin: 6
                            Layout.bottomMargin: 2
                            text: "WORKSPACE LAYOUT"
                            color: Theme.on_surface_variant
                            font.family: Theme.fontFamily
                            font.pixelSize: 9
                            font.bold: true
                            font.letterSpacing: 0.7
                        }

                        Repeater {
                            model: root.hyprLayouts
                            delegate: Rectangle {
                                id: layOpt
                                required property var modelData
                                readonly property bool active: root.currentLayout === modelData.id
                                Layout.fillWidth: true
                                Layout.preferredHeight: 34
                                radius: Config.cornerRadius
                                color: active ? Theme.alpha(Theme.primary, 0.20)
                                              : (layOptM.containsMouse ? Theme.surface_variant : "transparent")
                                border.width: active ? 1 : 0
                                border.color: Theme.alpha(Theme.primary, 0.65)

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 8
                                    anchors.rightMargin: 8
                                    spacing: 8

                                    Text {
                                        text: layOpt.modelData.glyph
                                        color: layOpt.active ? Theme.primary : Theme.on_surface_variant
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 14
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 0
                                        Text {
                                            text: layOpt.modelData.label
                                            color: layOpt.active ? Theme.foreground : Theme.on_surface
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.fontSizeSmall
                                            font.bold: layOpt.active
                                        }
                                        Text {
                                            text: layOpt.modelData.desc
                                            color: Theme.outline
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 9
                                        }
                                    }

                                    Text {
                                        visible: layOpt.active
                                        text: "󰄬"
                                        color: Theme.primary
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 13
                                        font.bold: true
                                    }
                                }

                                MouseArea {
                                    id: layOptM
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.applyLayout(layOpt.modelData.id)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
