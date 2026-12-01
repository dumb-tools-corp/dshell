import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import ".."

Row {
    id: root
    property var parentBar: null
    property color fgColor: Theme.foreground
    property color mutedColor: Theme.color15
    property color hoverColor: Theme.alpha(Theme.foreground, 0.08)
    property bool textHalo: false
    property color haloColor: "transparent"
    property bool useScrim: false
    property color scrimColor: "transparent"
    property color scrimBorder: "transparent"
    spacing: 1

    readonly property var romanNumerals: ["I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X"]
    readonly property var persistentWorkspaces: [1, 2, 3, 4, 5]

    // ---- All built-in Hyprland tiled layouts (dwindle, master, scrolling, monocle) ----
    readonly property var hyprLayouts: [
        { id: "dwindle",   label: "Dwindle",   glyph: "󰕰", desc: "Binary split tree" },
        { id: "master",    label: "Master",    glyph: "󰕴", desc: "Primary pane + stack" },
        { id: "scrolling", label: "Scrolling", glyph: "󰌨", desc: "Horizontal columns" },
        { id: "monocle",   label: "Monocle",   glyph: "󰊓", desc: "Full-area single pane" }
    ]
    property string currentLayout: ShellState.activeLayout || "dwindle"
    property bool layoutMenuOpen: false
    property int specialCount: 0
    property string specialName: ""

    readonly property var currentLayoutMeta: {
        const k = String(root.currentLayout || "dwindle").toLowerCase();
        for (let i = 0; i < hyprLayouts.length; i++) {
            if (hyprLayouts[i].id === k) return hyprLayouts[i];
        }
        return { id: k, label: k.charAt(0).toUpperCase() + k.slice(1), glyph: "󰕰", desc: "Custom layout" };
    }

    function applyWorkspaceLayout(layoutId) {
        const target = String(layoutId || "dwindle").trim().toLowerCase().replace(/[^a-z0-9_-]/g, "");
        if (!target) return;
        root.layoutMenuOpen = false;
        root.currentLayout = target;
        ShellState.activeLayout = target;
        const lua = "local ws = hl.get_active_workspace(); if ws and ws.addressable_name then hl.workspace_rule({ workspace = ws.addressable_name, layout = '" + target + "' }) end";
        Quickshell.execDetached(["sh", "-c", "hyprctl eval \"$1\" >/dev/null 2>&1 && quickshell ipc call osd layout \"$2\" >/dev/null 2>&1", "_", lua, target]);
    }

    function cycleWorkspaceLayout(step) {
        const list = root.hyprLayouts;
        const cur = String(root.currentLayout || "dwindle").toLowerCase();
        let idx = 0;
        for (let i = 0; i < list.length; i++) {
            if (list[i].id === cur) { idx = i; break; }
        }
        const nextIdx = (idx + step + list.length) % list.length;
        root.applyWorkspaceLayout(list[nextIdx].id);
    }

    function refreshWorkspaceMeta() {
        if (!activeWsProc.running) activeWsProc.running = true;
        if (!wsClientsProc.running) wsClientsProc.running = true;
    }

    Connections {
        target: ShellState
        function onActiveLayoutChanged() {
            if (ShellState.activeLayout && ShellState.activeLayout !== root.currentLayout) {
                root.currentLayout = ShellState.activeLayout;
            }
        }
    }

    Timer {
        id: metaRefreshDebounce
        interval: 90
        repeat: false
        onTriggered: root.refreshWorkspaceMeta()
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            const name = event ? String(event.name || "") : "";
            if (name === "workspace" || name === "workspacev2" || name === "focusedmon"
                    || name === "configreloaded" || name === "activespecial"
                    || name === "openwindow" || name === "closewindow" || name === "movewindow") {
                metaRefreshDebounce.restart();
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
                    const lay = String(obj.tiledLayout || "").trim().toLowerCase();
                    if (lay.length > 0) {
                        root.currentLayout = lay;
                        if (ShellState.activeLayout !== lay) ShellState.activeLayout = lay;
                    }
                } catch (e) {}
            }
        }
    }

    Component.onCompleted: refreshWorkspaceMeta()

    // ---- Live workspace hover preview state ----
    property int previewWsId: -1
    property var previewAnchor: null
    property bool previewPopupHovered: false
    property var previewClients: []
    property var allClients: []
    readonly property bool previewOpen: root.previewWsId > 0 && root.previewClients.length > 0 && root.parentBar !== null && root.parentBar.activePopup === ""
    property bool previewWindowLoaded: false

    // Keep PanelWindow alive briefly after unmounting ScreencopyView thumbnails so Qt's
    // render loop frees WlDmaBufferQSGTexture with a current OpenGL context.
    Timer {
        id: previewTeardownTimer
        interval: 80
        repeat: false
        onTriggered: {
            if (!root.previewOpen) root.previewWindowLoaded = false;
        }
    }

    onPreviewOpenChanged: {
        if (root.previewOpen) {
            previewTeardownTimer.stop();
            root.previewWindowLoaded = true;
        } else if (root.previewWindowLoaded) {
            previewTeardownTimer.restart();
        }
    }

    function normAddr(a) {
        return String(a || "").trim().replace(/^0x/i, "").toLowerCase();
    }

    function findWaylandToplevel(addr) {
        const key = normAddr(addr);
        if (!key || !Hyprland.toplevels || !Hyprland.toplevels.values) return null;
        const vals = Hyprland.toplevels.values;
        for (let i = 0; i < vals.length; i++) {
            const tl = vals[i];
            if (tl && normAddr(tl.address) === key) return tl.wayland;
        }
        return null;
    }

    function filterPreviewClients(wsId) {
        if (wsId <= 0) return [];
        const out = [];
        for (let i = 0; i < root.allClients.length; i++) {
            if (root.allClients[i].wsId === wsId) out.push(root.allClients[i]);
        }
        return out;
    }

    function requestPreview(wsId, anchor) {
        if (root.parentBar && root.parentBar.activePopup !== "") return;
        hideDelay.stop();
        previewPendingWs = wsId;
        previewPendingAnchor = anchor;
        if (root.previewWsId > 0) {
            // Already open: switch immediately
            showPreviewNow(wsId, anchor);
        } else {
            showDelay.restart();
        }
    }

    function showPreviewNow(wsId, anchor) {
        Hyprland.refreshToplevels();
        root.previewAnchor = anchor;
        root.previewWsId = wsId;
        root.previewClients = filterPreviewClients(wsId);
        if (!wsClientsProc.running) wsClientsProc.running = true;
    }

    function scheduleHidePreview() {
        showDelay.stop();
        hideDelay.restart();
    }

    property int previewPendingWs: -1
    property var previewPendingAnchor: null

    Timer {
        id: showDelay
        interval: 230
        repeat: false
        onTriggered: {
            if (root.previewPendingWs > 0 && root.previewPendingAnchor) {
                root.showPreviewNow(root.previewPendingWs, root.previewPendingAnchor);
            }
        }
    }

    Timer {
        id: hideDelay
        interval: 160
        repeat: false
        onTriggered: {
            if (!root.previewPopupHovered) {
                root.previewWsId = -1;
                root.previewClients = [];
            }
        }
    }

    Process {
        id: wsClientsProc
        command: ["sh", "-c", "hyprctl clients -j 2>/dev/null || echo '[]'"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const arr = JSON.parse(text);
                    const out = [];
                    let spCount = 0;
                    let spName = "";
                    if (Array.isArray(arr)) {
                        for (let i = 0; i < arr.length; i++) {
                            const c = arr[i];
                            if (!c || !c.mapped || c.hidden || !c.address || c.address === "0x0") continue;
                            const wid = c.workspace ? Number(c.workspace.id) : 0;
                            const wname = c.workspace ? String(c.workspace.name || "") : "";
                            if (wid < 0 || wname.indexOf("special:") === 0) {
                                spCount++;
                                if (!spName && wname.indexOf("special:") === 0) {
                                    spName = wname.slice("special:".length);
                                }
                                continue;
                            }
                            if (wid <= 0) continue;
                            out.push({
                                address: String(c.address),
                                title: String(c.title || c.initialTitle || c.class || "Window"),
                                className: String(c.class || ""),
                                wsId: wid,
                                focusHistoryID: (c.focusHistoryID !== undefined) ? Number(c.focusHistoryID) : 999
                            });
                        }
                    }
                    out.sort((a, b) => a.focusHistoryID - b.focusHistoryID);
                    root.allClients = out;
                    root.specialCount = spCount;
                    root.specialName = spName;
                    if (root.previewWsId > 0) {
                        root.previewClients = root.filterPreviewClients(root.previewWsId);
                    }
                } catch (e) {}
            }
        }
    }

    Repeater {
        model: 10

        delegate: Rectangle {
            id: wsBtn
            required property int index
            readonly property int wsId: index + 1
            readonly property string roman: root.romanNumerals[index]

            readonly property var wsObj: {
                if (!Hyprland.workspaces || !Hyprland.workspaces.values) return null;
                for (let i = 0; i < Hyprland.workspaces.values.length; i++) {
                    let w = Hyprland.workspaces.values[i];
                    if (w && w.id === wsId) return w;
                }
                return null;
            }

            readonly property bool isFocused: Hyprland.focusedWorkspace ? (Hyprland.focusedWorkspace.id === wsId) : false
            readonly property bool isOccupied: wsObj !== null
            readonly property bool isPersistent: root.persistentWorkspaces.indexOf(wsId) !== -1

            readonly property bool isHovered: hoverHandler.hovered && (!root.parentBar || root.parentBar.pointerInsideBar)

            visible: isPersistent || isOccupied || isFocused
            width: wsText.implicitWidth + 21
            height: Theme.barHeight
            color: isHovered ? root.hoverColor : "transparent"
            radius: Theme.moduleRadius

            Rectangle {
                visible: root.useScrim && !wsBtn.isHovered
                anchors.centerIn: parent
                width: parent.width - 2
                height: Math.max(18, Theme.barHeight - 4)
                radius: Config.cornerRadius
                color: root.scrimColor
                border.width: 1
                border.color: root.scrimBorder
            }

            Text {
                id: wsText
                anchors.centerIn: parent
                text: wsBtn.roman
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSize
                font.bold: true
                color: wsBtn.isFocused ? root.fgColor : root.mutedColor
                opacity: wsBtn.isFocused ? 1.0 : (wsBtn.isOccupied ? 0.85 : 0.42)
                style: Text.Normal

                Behavior on opacity { NumberAnimation { duration: 150 } }
                Behavior on color { ColorAnimation { duration: 200 } }
            }

            HoverHandler {
                id: hoverHandler
                cursorShape: Qt.PointingHandCursor
                onHoveredChanged: {
                    if (hovered && wsBtn.isOccupied) {
                        root.requestPreview(wsBtn.wsId, wsBtn);
                    } else if (!hovered) {
                        root.scheduleHidePreview();
                    }
                }
            }

            MouseArea {
                id: mouseArea
                anchors.fill: parent
                hoverEnabled: false
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onClicked: (mouse) => {
                    root.previewWsId = -1;
                    root.layoutMenuOpen = false;
                    if (mouse.button === Qt.RightButton) {
                        if (root.parentBar) root.parentBar.activePopup = "";
                        if (!wsBtn.isFocused) {
                            Hyprland.dispatch("hl.dsp.window.move({ workspace = " + wsBtn.wsId + " })");
                        }
                        return;
                    }
                    if (root.parentBar) root.parentBar.activePopup = "";
                    Hyprland.dispatch("hl.dsp.focus({ workspace = " + wsBtn.wsId + " })");
                }
            }
        }
    }

    // Special / Scratchpad Workspace Badge (shown only when windows exist in a special:* workspace)
    Rectangle {
        id: specialPill
        visible: root.specialCount > 0
        readonly property bool isHovered: spHover.hovered && (!root.parentBar || root.parentBar.pointerInsideBar)
        width: visible ? (spRow.implicitWidth + 14) : 0
        height: Theme.barHeight
        radius: Theme.moduleRadius
        color: isHovered ? root.hoverColor : "transparent"

        Rectangle {
            visible: root.useScrim && !specialPill.isHovered
            anchors.centerIn: parent
            width: parent.width - 2
            height: Math.max(18, Theme.barHeight - 4)
            radius: Config.cornerRadius
            color: root.scrimColor
            border.width: 1
            border.color: root.scrimBorder
        }

        Row {
            id: spRow
            anchors.centerIn: parent
            spacing: 4
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "󰖲"
                color: Theme.primary
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall + 1
                style: Text.Normal
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: String(root.specialCount)
                color: root.fgColor
                font.family: Theme.fontFamily
                font.pixelSize: Math.max(9, Theme.fontSizeSmall - 1)
                font.bold: true
                style: Text.Normal
            }
        }

        HoverHandler {
            id: spHover
            cursorShape: Qt.PointingHandCursor
        }

        MouseArea {
            anchors.fill: parent
            onClicked: {
                root.layoutMenuOpen = false;
                if (root.parentBar) root.parentBar.activePopup = "";
                const nm = String(root.specialName || "").replace(/[^a-zA-Z0-9_-]/g, "");
                if (nm.length > 0) {
                    Quickshell.execDetached(["hyprctl", "dispatch", "togglespecialworkspace", nm]);
                } else {
                    Quickshell.execDetached(["hyprctl", "dispatch", "togglespecialworkspace"]);
                }
            }
        }
    }

    // Clickable Hyprland Layout Mode Pill (Left-click / Scroll = cycle all 4, Right-click = picker menu)
    Rectangle {
        id: layoutPill
        readonly property bool isHovered: layHover.hovered && (!root.parentBar || root.parentBar.pointerInsideBar)
        width: layRow.implicitWidth + 12
        height: Theme.barHeight
        radius: Theme.moduleRadius
        color: (isHovered || root.layoutMenuOpen) ? root.hoverColor : "transparent"

        Rectangle {
            visible: root.useScrim && !layoutPill.isHovered && !root.layoutMenuOpen
            anchors.centerIn: parent
            width: parent.width - 2
            height: Math.max(18, Theme.barHeight - 4)
            radius: Config.cornerRadius
            color: root.scrimColor
            border.width: 1
            border.color: root.scrimBorder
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
                root.previewWsId = -1;
                if (root.parentBar) root.parentBar.activePopup = "";
                if (mouse.button === Qt.RightButton) {
                    root.layoutMenuOpen = !root.layoutMenuOpen;
                } else {
                    root.cycleWorkspaceLayout(1);
                }
            }
            onWheel: (wheel) => {
                if (wheel.angleDelta.y > 0) root.cycleWorkspaceLayout(-1);
                else if (wheel.angleDelta.y < 0) root.cycleWorkspaceLayout(1);
            }
        }
    }

    // Layout Picker Popover (right-click on layout badge -> choose any Hyprland layout directly)
    LazyLoader {
        active: root.layoutMenuOpen

        PanelWindow {
            id: layoutMenuWin
            screen: root.parentBar ? root.parentBar.screen : null
            anchors { top: true; bottom: true; left: true; right: true }
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-layout-menu"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

            FocusScope {
                anchors.fill: parent
                focus: true
                Component.onCompleted: Qt.callLater(() => forceActiveFocus())
                Keys.onEscapePressed: root.layoutMenuOpen = false

                MouseArea {
                    anchors.fill: parent
                    onClicked: root.layoutMenuOpen = false
                }

                Rectangle {
                    id: layoutMenuCard
                    width: 214
                    height: layMenuCol.implicitHeight + 16
                    x: {
                        const p = layoutPill.mapToItem(null, 0, 0);
                        const base = root.parentBar ? root.parentBar.margins.left : Theme.barMargin;
                        const maxX = Math.max(Theme.popupGapLeft, layoutMenuWin.width - width - Theme.popupGapRight);
                        return Math.round(Math.max(Theme.popupGapLeft, Math.min(maxX, base + p.x)));
                    }
                    y: (root.parentBar ? (root.parentBar.margins.top + root.parentBar.height) : (Theme.barMargin + Theme.barHeight)) + Theme.popupGapTop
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
                                    onClicked: root.applyWorkspaceLayout(layOpt.modelData.id)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // Live Workspace Hover Preview Popup (only materialized when hovering an occupied workspace)
    LazyLoader {
        active: root.previewWindowLoaded

        PanelWindow {
            id: previewWin
            screen: root.parentBar ? root.parentBar.screen : null
            anchors { top: true; left: true }
            margins.top: (root.parentBar ? (root.parentBar.margins.top + root.parentBar.height) : (Theme.barMargin + Theme.barHeight)) + Theme.popupGapTop
            margins.left: {
                if (!root.previewAnchor || !root.parentBar) return Theme.popupGapLeft;
                const p = root.previewAnchor.mapToItem(null, 0, 0);
                const screenW = root.parentBar.width + root.parentBar.margins.left + root.parentBar.margins.right;
                const desired = p.x + root.parentBar.margins.left + root.previewAnchor.width / 2 - implicitWidth / 2;
                return Math.round(Math.max(Theme.popupGapLeft, Math.min(screenW - implicitWidth - Theme.popupGapRight, desired)));
            }
            readonly property int cardW: 176
            readonly property int cardH: 112
            readonly property int countShown: Math.min(4, root.previewClients.length)
            implicitWidth: Math.max(196, countShown * cardW + (countShown - 1) * 8 + 20)
            implicitHeight: cardH + 44
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-ws-preview"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            mask: Region {
                item: root.previewOpen ? previewSurface : null
            }

            Rectangle {
                id: previewSurface
                visible: root.previewOpen
                anchors.fill: parent
                radius: Config.cornerRadius
                color: Theme.alpha(Theme.surface, 0.96)
                border.width: Theme.popupBorderWidth
                border.color: Theme.popupBorderColor

                HoverHandler {
                    onHoveredChanged: {
                        root.previewPopupHovered = hovered;
                        if (hovered) hideDelay.stop();
                        else root.scheduleHidePreview();
                    }
                }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 6

                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            text: "WORKSPACE " + (root.romanNumerals[root.previewWsId - 1] || root.previewWsId)
                            color: Theme.primary
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.bold: true
                            font.letterSpacing: 0.7
                        }
                        Item { Layout.fillWidth: true }
                        Text {
                            text: root.previewClients.length + " window" + (root.previewClients.length === 1 ? "" : "s") + " · Right-click to move window"
                            color: Theme.on_surface_variant
                            font.family: Theme.fontFamily
                            font.pixelSize: 9
                        }
                    }

                    Row {
                        spacing: 8
                        Repeater {
                            model: root.previewOpen ? root.previewClients.slice(0, 4) : []
                            delegate: Rectangle {
                                id: pvCard
                                required property var modelData
                                readonly property var wlHandle: root.findWaylandToplevel(modelData.address)
                                width: previewWin.cardW
                                height: previewWin.cardH
                                radius: Config.cornerRadius
                                clip: true
                                color: Theme.surface_variant
                                border.width: pvMouse.containsMouse ? 1.5 : 1
                                border.color: pvMouse.containsMouse ? Theme.primary : Theme.outline_variant

                                ScreencopyView {
                                    id: pvThumb
                                    anchors.fill: parent
                                    anchors.bottomMargin: 20
                                    captureSource: pvCard.wlHandle
                                    live: true
                                    paintCursor: false
                                    constraintSize: Qt.size(previewWin.cardW, previewWin.cardH - 20)
                                }

                                Text {
                                    visible: !pvThumb.hasContent
                                    anchors.centerIn: parent
                                    anchors.verticalCenterOffset: -10
                                    text: (pvCard.modelData.className || "W").charAt(0).toUpperCase()
                                    color: Theme.primary
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 18
                                    font.bold: true
                                }

                                Rectangle {
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.bottom: parent.bottom
                                    height: 20
                                    color: Theme.alpha(Theme.surface, 0.94)
                                    Text {
                                        anchors.fill: parent
                                        anchors.leftMargin: 6
                                        anchors.rightMargin: 6
                                        verticalAlignment: Text.AlignVCenter
                                        elide: Text.ElideRight
                                        text: pvCard.modelData.title
                                        color: Theme.foreground
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 9
                                    }
                                }

                                MouseArea {
                                    id: pvMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: (mouse) => {
                                        if (mouse.button === Qt.MiddleButton) {
                                            Quickshell.execDetached(["hyprctl", "dispatch", "closewindow", "address:" + pvCard.modelData.address]);
                                            root.previewClients = root.previewClients.filter(c => c.address !== pvCard.modelData.address);
                                        } else {
                                            root.previewWsId = -1;
                                            Quickshell.execDetached(["hyprctl", "dispatch", "focuswindow", "address:" + pvCard.modelData.address]);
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
