import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import ".."

// Minimal Alt+Tab / Super+Tab window switcher driven directly by Hyprland MRU
// window history (focusHistoryID) and reliable hyprctl address focusing.
//
// IPC:
//   qs ipc call switcher toggle | open | close | next | prev
Scope {
    id: root

    property bool open: false
    property bool windowLoaded: false
    property bool cycleMode: false
    property int selectedIndex: 0
    property var windows: []
    property string filterQuery: ""
    property int pendingStep: 0
    property bool pendingOpen: false
    property bool pendingCommit: false

    function monitorNameForId(monId) {
        if (monId === undefined || monId === null) return "";
        const idNum = Number(monId);
        if (Hyprland.monitors && Hyprland.monitors.values) {
            const vals = Hyprland.monitors.values;
            for (let i = 0; i < vals.length; i++) {
                if (vals[i] && Number(vals[i].id) === idNum) return String(vals[i].name || "");
            }
        }
        return idNum >= 0 ? ("M" + idNum) : "";
    }

    readonly property var romanNumerals: ["", "I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X"]

    function romanWs(wsId, wsName) {
        const s = String(wsName || "").trim();
        if (s === "special:minimized") return "MIN";
        const id = Number(wsId) || 0;
        if (id >= 1 && id <= 10) return romanNumerals[id];
        if (s.indexOf("special:") === 0) return "S";
        return s.length > 0 ? s : (id > 0 ? String(id) : "");
    }

    readonly property var filteredWindows: {
        const list = root.windows || [];
        const q = String(root.filterQuery || "").trim().toLowerCase();
        if (q.length === 0) return list;
        const out = [];
        for (let i = 0; i < list.length; i++) {
            const w = list[i];
            if (!w) continue;
            const hay = (
                String(w.title || "") + " " +
                String(w.className || "") + " " +
                String(w.initialClass || "") + " " +
                String(w.wsName || "") + " " +
                root.romanWs(w.wsId, w.wsName)
            ).toLowerCase();
            if (hay.indexOf(q) !== -1) out.push(w);
        }
        return out;
    }

    onFilterQueryChanged: {
        root.selectedIndex = 0;
    }

    // Keep PanelWindow alive briefly after unmounting ScreencopyView thumbnails so Qt's
    // render loop runs a frame with a current OpenGL context and frees WlDmaBufferQSGTexture
    // cleanly (avoids Quickshell 0.3.2 null QOpenGLContext crash under QSG_RENDER_LOOP=basic).
    Timer {
        id: teardownTimer
        interval: 80
        repeat: false
        onTriggered: {
            if (!root.open) root.windowLoaded = false;
        }
    }

    onOpenChanged: {
        if (root.open) {
            teardownTimer.stop();
            root.windowLoaded = true;
        } else {
            root.filterQuery = "";
            if (root.windowLoaded) teardownTimer.restart();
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

    function iconFor(appClass, initialClass) {
        const candidates = [];
        const raw = String(appClass || "").trim();
        const init = String(initialClass || "").trim();
        if (raw.length > 0) {
            candidates.push(raw);
            candidates.push(raw.toLowerCase());
            const parts = raw.split(".");
            if (parts.length > 1) {
                const last = parts[parts.length - 1];
                candidates.push(last);
                candidates.push(last.toLowerCase());
            }
        }
        if (init.length > 0) {
            candidates.push(init);
            candidates.push(init.toLowerCase());
        }
        for (let i = 0; i < candidates.length; i++) {
            const p = Quickshell.iconPath(candidates[i], true);
            if (p && p.length > 0) return p;
        }
        return "";
    }

    function shortAppName(win) {
        if (!win) return "";
        const raw = String(win.className || win.initialClass || "").trim();
        if (!raw) return "Window";
        const parts = raw.split(".");
        const base = parts[parts.length - 1] || raw;
        return base.charAt(0).toUpperCase() + base.slice(1);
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

    function refreshClients() {
        Hyprland.refreshToplevels();
        if (clientsProc.running) return;
        clientsProc.running = true;
    }

    Process {
        id: clientsProc
        command: ["sh", "-c", "hyprctl clients -j 2>/dev/null || echo '[]'"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const arr = JSON.parse(text);
                    const out = [];
                    if (Array.isArray(arr)) {
                        for (let i = 0; i < arr.length; i++) {
                            const c = arr[i];
                            if (!c || !c.mapped) continue;
                            if (!c.address || c.address === "0x0") continue;
                            const wsId = c.workspace ? Number(c.workspace.id) : 0;
                            const wsName = c.workspace ? String(c.workspace.name || c.workspace.id || "") : "";
                            const isMinimized = (wsName === "special:minimized");
                            if (c.hidden && !isMinimized) continue;
                            out.push({
                                address: String(c.address),
                                title: String(c.title || c.initialTitle || c.class || "Window"),
                                className: String(c.class || ""),
                                initialClass: String(c.initialClass || ""),
                                wsId: wsId,
                                wsName: wsName,
                                monitorName: root.monitorNameForId(c.monitor),
                                minimized: isMinimized,
                                focusHistoryID: (c.focusHistoryID !== undefined && c.focusHistoryID !== null) ? Number(c.focusHistoryID) : 999,
                                floating: !!c.floating,
                                icon: root.iconFor(c.class, c.initialClass)
                            });
                        }
                    }
                    // Sort by Hyprland MRU focus history: 0 = currently active, 1 = previous, ...
                    out.sort((a, b) => a.focusHistoryID - b.focusHistoryID);
                    root.windows = out;

                    if (root.pendingOpen) {
                        const step = root.pendingStep;
                        const commitNow = root.pendingCommit;
                        root.pendingOpen = false;
                        root.pendingStep = 0;
                        root.pendingCommit = false;
                        if (out.length === 0) {
                            Notify.status("No open windows");
                            root.open = false;
                            if (root.windowLoaded) teardownTimer.restart();
                        } else {
                            root.selectedIndex = ((step % out.length) + out.length) % out.length;
                            if (commitNow) {
                                root.activateIndex(root.selectedIndex);
                            } else {
                                root.open = true;
                            }
                        }
                    } else if (root.open) {
                        if (out.length === 0) {
                            root.open = false;
                        } else if (root.selectedIndex >= out.length) {
                            root.selectedIndex = out.length - 1;
                        }
                    }
                } catch (e) {
                    root.pendingOpen = false;
                    root.pendingCommit = false;
                }
            }
        }
    }

    Timer {
        id: eventDebounce
        interval: 120
        repeat: false
        onTriggered: root.refreshClients()
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (!root.open) return;
            const name = event ? String(event.name || "") : "";
            if (name === "openwindow" || name === "closewindow" || name === "activewindow"
                    || name === "activewindowv2" || name === "movewindow" || name === "movewindowv2"
                    || name === "windowtitle" || name === "workspace" || name === "activespecial") {
                eventDebounce.restart();
            }
        }
    }

    function openWithStep(step, isCycle) {
        root.cycleMode = !!isCycle;
        if (!root.open) {
            root.filterQuery = "";
            teardownTimer.stop();
            root.windowLoaded = true;
            if (root.pendingOpen) {
                root.pendingStep += step;
            } else {
                root.pendingOpen = true;
                root.pendingCommit = false;
                root.pendingStep = step;
                root.refreshClients();
            }
        } else {
            const n = root.filteredWindows.length;
            if (n > 0) {
                root.selectedIndex = (root.selectedIndex + step + n) % n;
            }
        }
    }

    function activateIndex(idx) {
        const list = root.filteredWindows;
        if (!list || list.length === 0) {
            root.open = false;
            return;
        }
        const safeIdx = Math.max(0, Math.min(list.length - 1, idx));
        const win = list[safeIdx];
        root.open = false;
        root.cycleMode = false;
        if (win && win.address) {
            const addr = String(win.address).replace(/[^0-9a-fxA-FX]/g, "");
            if (win.minimized) {
                Quickshell.execDetached([
                    "hyprctl", "eval",
                    "if hypr_floating_layout and hypr_floating_layout.restore_minimized then hypr_floating_layout.restore_minimized('" + addr + "') end"
                ]);
            } else {
                Hyprland.dispatch("hl.dsp.focus({ window = 'address:" + addr + "' })");
            }
        }
    }

    function activateSelected() {
        activateIndex(root.selectedIndex);
    }

    function closeByAddress(address) {
        if (!address) return;
        const key = root.normAddr(address);
        const addr = String(address).replace(/[^0-9a-fxA-FX]/g, "");
        if (!addr) return;
        Hyprland.dispatch("hl.dsp.window.close({ window = 'address:" + addr + "' })");
        const next = [];
        for (let i = 0; i < root.windows.length; i++) {
            if (root.normAddr(root.windows[i].address) !== key) next.push(root.windows[i]);
        }
        root.windows = next;
        if (next.length === 0) {
            root.open = false;
        } else {
            const rem = root.filteredWindows.length;
            if (rem === 0) {
                root.filterQuery = "";
                root.selectedIndex = Math.min(root.selectedIndex, next.length - 1);
            } else {
                root.selectedIndex = Math.min(root.selectedIndex, rem - 1);
            }
        }
    }

    function closeSelected() {
        const list = root.filteredWindows;
        if (!list || list.length === 0) return;
        const idx = Math.max(0, Math.min(list.length - 1, root.selectedIndex));
        const win = list[idx];
        if (win && win.address) root.closeByAddress(win.address);
    }

    IpcHandler {
        target: "switcher"
        function toggle(): void {
            if (root.open) { root.open = false; root.cycleMode = false; }
            else root.openWithStep(0, false);
        }
        function open(): void { root.openWithStep(0, false); }
        function close(): void { root.open = false; root.cycleMode = false; }
        function next(): void { root.openWithStep(1, true); }
        function prev(): void { root.openWithStep(-1, true); }
    }

    LazyLoader {
        active: root.windowLoaded
        onActiveChanged: if (!active) Qt.callLater(gc)

        PanelWindow {
            id: swWin
            screen: root.targetScreen
            anchors { top: true; bottom: true; left: true; right: true }
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore

            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-switcher"
            WlrLayershell.keyboardFocus: (root.open || root.pendingOpen) ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

            mask: Region {
                item: root.open ? keyArea : null
            }

            FocusScope {
                id: keyArea
                anchors.fill: parent
                focus: root.open || root.pendingOpen
                Component.onCompleted: if (root.open || root.pendingOpen) Qt.callLater(() => forceActiveFocus())

                Connections {
                    target: root
                    function onOpenChanged() {
                        if (root.open) {
                            Qt.callLater(() => keyArea.forceActiveFocus());
                            capsule.entered = true;
                        } else {
                            capsule.entered = false;
                        }
                    }
                }

                Keys.onPressed: (ev) => {
                    const n = root.filteredWindows.length;
                    const hasFilter = root.filterQuery.length > 0;
                    const ctrl = (ev.modifiers & Qt.ControlModifier) !== 0;
                    const altOrMeta = (ev.modifiers & (Qt.AltModifier | Qt.MetaModifier)) !== 0;

                    if (ev.key === Qt.Key_Escape) {
                        if (hasFilter) {
                            root.filterQuery = "";
                        } else {
                            root.open = false;
                            root.cycleMode = false;
                        }
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_Return || ev.key === Qt.Key_Enter) {
                        root.activateSelected();
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_Space && !hasFilter) {
                        root.activateSelected();
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_Tab || ev.key === Qt.Key_Right) {
                        if (n > 0) root.selectedIndex = (root.selectedIndex + 1) % n;
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_Backtab || ev.key === Qt.Key_Left) {
                        if (n > 0) root.selectedIndex = (root.selectedIndex - 1 + n) % n;
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_Delete || (ctrl && ev.key === Qt.Key_W)) {
                        root.closeSelected();
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_Backspace) {
                        if (hasFilter) {
                            root.filterQuery = ctrl ? "" : root.filterQuery.slice(0, -1);
                        }
                        ev.accepted = true;
                    } else if (!hasFilter && !ctrl && !altOrMeta && ev.key >= Qt.Key_1 && ev.key <= Qt.Key_9) {
                        const target = ev.key - Qt.Key_1;
                        if (target < n) root.activateIndex(target);
                        ev.accepted = true;
                    } else if (!ctrl && !altOrMeta && ev.text && ev.text.length === 1 && ev.text.charCodeAt(0) >= 32) {
                        root.cycleMode = false;
                        root.filterQuery = root.filterQuery + ev.text;
                        ev.accepted = true;
                    }
                }

                Keys.onReleased: (ev) => {
                    if (root.cycleMode && (ev.key === Qt.Key_Super_L || ev.key === Qt.Key_Super_R
                            || ev.key === Qt.Key_Meta || ev.key === Qt.Key_Alt || ev.key === Qt.Key_AltGr)) {
                        if (root.pendingOpen) {
                            root.pendingCommit = true;
                        } else if (root.open) {
                            root.activateSelected();
                        }
                        ev.accepted = true;
                    }
                }

                // Transparent click-outside backdrop (minimal — no heavy dim wall)
                MouseArea {
                    anchors.fill: parent
                    onClicked: { root.open = false; root.cycleMode = false; }
                }

                // Live thumbnail floating switcher capsule
                Rectangle {
                    id: capsule
                    visible: root.open
                    anchors.centerIn: parent
                    readonly property int shownCount: root.filteredWindows.length
                    readonly property int maxVisible: Math.max(1, Math.min(Math.max(1, shownCount), 6))
                    readonly property int tileW: 184
                    readonly property int tileH: 124
                    readonly property int tileGap: 10
                    readonly property int stripWidth: maxVisible * tileW + (maxVisible - 1) * tileGap
                    width: Math.min(parent.width - 64, Math.max(280, stripWidth + 28))
                    height: capsuleCol.implicitHeight + 24
                    radius: Config.cornerRadius
                    color: Theme.alpha(Theme.surface, 0.95)
                    border.width: 1
                    border.color: Theme.alpha(Theme.outline_variant, 0.95)

                    property bool entered: false
                    opacity: entered ? 1.0 : 0.0
                    scale: entered ? 1.0 : 0.96
                    Behavior on opacity { NumberAnimation { duration: 145; easing.type: Easing.OutCubic } }
                    Behavior on scale { NumberAnimation { duration: 165; easing.type: Easing.OutCubic } }
                    Component.onCompleted: Qt.callLater(() => capsule.entered = true)

                    MouseArea { anchors.fill: parent }

                    ColumnLayout {
                        id: capsuleCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 12
                        spacing: 10

                        // Type-to-filter header bar (appears automatically as soon as you type)
                        Rectangle {
                            visible: root.filterQuery.length > 0
                            Layout.fillWidth: true
                            Layout.preferredHeight: 30
                            radius: Config.cornerRadius
                            color: Theme.alpha(Theme.surface_variant, 0.78)
                            border.width: 1
                            border.color: Theme.alpha(Theme.primary, 0.55)

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 8
                                spacing: 8

                                Text {
                                    text: "󰍉"
                                    color: Theme.primary
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 13
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: root.filterQuery
                                    elide: Text.ElideLeft
                                    color: Theme.foreground
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeSmall
                                    font.bold: true
                                }
                                Text {
                                    text: root.filteredWindows.length + "/" + root.windows.length
                                    color: Theme.on_surface_variant
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 10
                                }
                                Rectangle {
                                    width: 18; height: 18; radius: Config.cornerRadius
                                    color: clrFilterM.containsMouse ? Theme.surface : "transparent"
                                    Text {
                                        anchors.centerIn: parent
                                        text: "󰅖"
                                        color: Theme.on_surface_variant
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 11
                                    }
                                    MouseArea {
                                        id: clrFilterM
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.filterQuery = ""
                                    }
                                }
                            }
                        }

                        // Empty filter match message
                        Text {
                            visible: root.filteredWindows.length === 0
                            Layout.fillWidth: true
                            Layout.topMargin: 10
                            Layout.bottomMargin: 10
                            horizontalAlignment: Text.AlignHCenter
                            text: "No windows match \"" + root.filterQuery + "\""
                            color: Theme.on_surface_variant
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                        }

                        // Horizontal strip of live ScreencopyView window previews
                        ListView {
                            id: strip
                            visible: root.filteredWindows.length > 0
                            Layout.alignment: Qt.AlignHCenter
                            Layout.preferredWidth: Math.min(capsule.width - 24, Math.max(capsule.tileW, root.filteredWindows.length * (capsule.tileW + capsule.tileGap) - capsule.tileGap))
                            Layout.preferredHeight: capsule.tileH
                            orientation: ListView.Horizontal
                            spacing: capsule.tileGap
                            clip: true
                            model: root.open ? root.filteredWindows : []
                            currentIndex: root.selectedIndex
                            highlightFollowsCurrentItem: true
                            boundsBehavior: Flickable.StopAtBounds

                            onCurrentIndexChanged: {
                                if (currentIndex >= 0 && currentIndex < count) {
                                    positionViewAtIndex(currentIndex, ListView.Contain);
                                }
                            }

                            delegate: Rectangle {
                                id: tile
                                required property var modelData
                                required property int index
                                readonly property bool sel: root.selectedIndex === index
                                readonly property var wlHandle: root.findWaylandToplevel(modelData.address)

                                width: capsule.tileW
                                height: capsule.tileH
                                radius: Config.cornerRadius
                                clip: true
                                color: sel ? Theme.alpha(Theme.primary, 0.16)
                                           : (tileM.containsMouse ? Theme.alpha(Theme.foreground, 0.08) : Theme.alpha(Theme.surface_variant, 0.65))
                                border.width: sel ? 2 : 1
                                border.color: sel ? Theme.primary : Theme.alpha(Theme.outline_variant, 0.55)

                                Behavior on color { ColorAnimation { duration: 100 } }
                                Behavior on border.color { ColorAnimation { duration: 100 } }

                                // Live Wayland window thumbnail
                                ScreencopyView {
                                    id: swThumb
                                    anchors.fill: parent
                                    anchors.margins: 2
                                    anchors.bottomMargin: 24
                                    captureSource: tile.wlHandle
                                    live: root.open && tile.wlHandle !== null
                                    paintCursor: false
                                    constraintSize: Qt.size(capsule.tileW, capsule.tileH - 24)
                                }

                                // Fallback icon while frame loads or when unavailable
                                Item {
                                    visible: !swThumb.hasContent
                                    anchors.fill: parent
                                    anchors.bottomMargin: 24

                                    Image {
                                        id: appIc
                                        visible: status === Image.Ready && tile.modelData.icon.length > 0
                                        anchors.centerIn: parent
                                        width: 34
                                        height: 34
                                        source: tile.modelData.icon
                                        sourceSize: Qt.size(64, 64)
                                        fillMode: Image.PreserveAspectFit
                                        smooth: true
                                        mipmap: true
                                    }

                                    Text {
                                        visible: !appIc.visible
                                        anchors.centerIn: parent
                                        text: root.shortAppName(tile.modelData).charAt(0).toUpperCase()
                                        color: tile.sel ? Theme.primary : Theme.foreground
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 20
                                        font.bold: true
                                    }
                                }

                                // Bottom strip with app icon, short name & workspace pill
                                Rectangle {
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.bottom: parent.bottom
                                    height: 24
                                    color: tile.sel ? Theme.alpha(Theme.primary, 0.24) : Theme.alpha(Theme.surface, 0.92)

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 6
                                        anchors.rightMargin: 5
                                        spacing: 5

                                        Image {
                                            visible: status === Image.Ready && tile.modelData.icon.length > 0
                                            Layout.preferredWidth: 13
                                            Layout.preferredHeight: 13
                                            source: tile.modelData.icon
                                            sourceSize: Qt.size(24, 24)
                                            fillMode: Image.PreserveAspectFit
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            elide: Text.ElideRight
                                            text: root.shortAppName(tile.modelData)
                                            color: tile.sel ? Theme.foreground : Theme.on_surface_variant
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 10
                                            font.bold: tile.sel
                                        }

                                        Rectangle {
                                            readonly property string monBadge: String(tile.modelData.monitorName || "")
                                            visible: Quickshell.screens.length > 1 && monBadge.length > 0
                                            Layout.preferredWidth: Math.max(18, monLbl.implicitWidth + 8)
                                            Layout.preferredHeight: 14
                                            radius: Config.cornerRadius
                                            color: Theme.alpha(Theme.surface_variant, 0.95)
                                            border.width: 1
                                            border.color: Theme.alpha(Theme.outline_variant, 0.7)
                                            Text {
                                                id: monLbl
                                                anchors.centerIn: parent
                                                text: parent.monBadge
                                                color: Theme.on_surface_variant
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 8
                                                font.bold: true
                                            }
                                        }

                                        Rectangle {
                                            readonly property string wsBadge: root.romanWs(tile.modelData.wsId, tile.modelData.wsName)
                                            visible: wsBadge.length > 0
                                            Layout.preferredWidth: Math.max(16, wsLbl.implicitWidth + 8)
                                            Layout.preferredHeight: 14
                                            radius: Config.cornerRadius
                                            color: tile.modelData.minimized
                                                ? Theme.warning
                                                : (tile.sel ? Theme.primary : Theme.alpha(Theme.surface_variant, 0.95))
                                            Text {
                                                id: wsLbl
                                                anchors.centerIn: parent
                                                text: parent.wsBadge
                                                color: (tile.modelData.minimized || tile.sel) ? Theme.on_primary : Theme.on_surface_variant
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 8
                                                font.bold: true
                                            }
                                        }
                                    }
                                }

                                MouseArea {
                                    id: tileM
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                                    cursorShape: Qt.PointingHandCursor
                                    onEntered: root.selectedIndex = tile.index
                                    onClicked: (mouse) => {
                                        if (mouse.button === Qt.MiddleButton) {
                                            root.closeByAddress(tile.modelData.address);
                                        } else {
                                            root.activateIndex(tile.index);
                                        }
                                    }
                                }

                                // Top-right hover close (×) button
                                Rectangle {
                                    visible: tileM.containsMouse || closeTileM.containsMouse || tile.sel
                                    anchors.top: parent.top
                                    anchors.right: parent.right
                                    anchors.topMargin: 5
                                    anchors.rightMargin: 5
                                    width: 20
                                    height: 20
                                    radius: Config.cornerRadius
                                    color: closeTileM.containsMouse ? Theme.error : Theme.alpha(Theme.surface, 0.85)
                                    border.width: 1
                                    border.color: closeTileM.containsMouse ? Theme.error : Theme.alpha(Theme.outline_variant, 0.8)
                                    z: 4

                                    Text {
                                        anchors.centerIn: parent
                                        text: "󰅖"
                                        color: closeTileM.containsMouse ? Theme.on_primary : Theme.foreground
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 10
                                        font.bold: true
                                    }

                                    MouseArea {
                                        id: closeTileM
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.closeByAddress(tile.modelData.address)
                                    }
                                }
                            }
                        }

                        // Minimal single-line selected window label + hint
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6
                            readonly property var curWin: (root.selectedIndex >= 0 && root.selectedIndex < root.filteredWindows.length)
                                ? root.filteredWindows[root.selectedIndex] : null

                            Text {
                                Layout.fillWidth: true
                                horizontalAlignment: Text.AlignHCenter
                                elide: Text.ElideRight
                                text: parent.curWin
                                      ? (parent.curWin.title + "  ·  " + (parent.curWin.minimized ? "Minimized (restore here)" : ("WS " + root.romanWs(parent.curWin.wsId, parent.curWin.wsName))))
                                      : (root.filterQuery.length > 0 ? "Esc to clear filter" : "")
                                color: Theme.foreground
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeSmall
                                font.bold: true
                            }
                        }
                    }
                }
            }
        }
    }
}
