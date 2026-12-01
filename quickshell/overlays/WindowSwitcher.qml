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
    property int pendingStep: 0
    property bool pendingOpen: false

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
        } else if (root.windowLoaded) {
            teardownTimer.restart();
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
                            if (!c || !c.mapped || c.hidden) continue;
                            if (!c.address || c.address === "0x0") continue;
                            const wsId = c.workspace ? Number(c.workspace.id) : 0;
                            const wsName = c.workspace ? String(c.workspace.name || c.workspace.id || "") : "";
                            out.push({
                                address: String(c.address),
                                title: String(c.title || c.initialTitle || c.class || "Window"),
                                className: String(c.class || ""),
                                initialClass: String(c.initialClass || ""),
                                wsId: wsId,
                                wsName: wsName,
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
                        root.pendingOpen = false;
                        root.pendingStep = 0;
                        if (out.length === 0) {
                            Notify.status("No open windows");
                            root.open = false;
                        } else {
                            root.selectedIndex = ((step % out.length) + out.length) % out.length;
                            root.open = true;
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
            const name = event ? String(event.name || "") : "";
            if (name === "openwindow" || name === "closewindow" || name === "activewindow"
                    || name === "activewindowv2" || name === "movewindow"
                    || name === "windowtitle" || name === "workspace") {
                if (!root.open) eventDebounce.restart();
            }
        }
    }

    Component.onCompleted: refreshClients()

    function openWithStep(step, isCycle) {
        root.cycleMode = !!isCycle;
        if (!root.open) {
            if (root.windows.length > 0) {
                const n = root.windows.length;
                root.selectedIndex = ((step % n) + n) % n;
                root.open = true;
                // Also sync fresh list in background (if still same windows, keeps selection)
                root.pendingOpen = false;
                root.refreshClients();
            } else {
                root.pendingOpen = true;
                root.pendingStep = step;
                root.refreshClients();
            }
        } else {
            const n = root.windows.length;
            if (n > 0) {
                root.selectedIndex = (root.selectedIndex + step + n) % n;
            }
        }
    }

    function activateIndex(idx) {
        const list = root.windows;
        if (!list || list.length === 0) {
            root.open = false;
            return;
        }
        const safeIdx = Math.max(0, Math.min(list.length - 1, idx));
        const win = list[safeIdx];
        root.open = false;
        root.cycleMode = false;
        if (win && win.address) {
            const addr = String(win.address).replace(/'/g, "");
            Hyprland.dispatch("hl.dsp.focus({ window = 'address:" + addr + "' })");
        }
    }

    function activateSelected() {
        activateIndex(root.selectedIndex);
    }

    function closeSelected() {
        const list = root.windows;
        if (!list || list.length === 0) return;
        const idx = Math.max(0, Math.min(list.length - 1, root.selectedIndex));
        const win = list[idx];
        if (win && win.address) {
            const addr = String(win.address).replace(/'/g, "");
            Hyprland.dispatch("hl.dsp.window.close({ window = 'address:" + addr + "' })");
        }
        const next = list.slice();
        next.splice(idx, 1);
        root.windows = next;
        if (next.length === 0) {
            root.open = false;
        } else {
            root.selectedIndex = Math.min(idx, next.length - 1);
        }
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

        PanelWindow {
            id: swWin
            screen: root.targetScreen
            anchors { top: true; bottom: true; left: true; right: true }
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore

            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-switcher"
            WlrLayershell.keyboardFocus: root.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

            mask: Region {
                item: root.open ? keyArea : null
            }

            FocusScope {
                id: keyArea
                anchors.fill: parent
                focus: root.open
                Component.onCompleted: if (root.open) Qt.callLater(() => forceActiveFocus())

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
                    const n = root.windows.length;
                    if (ev.key === Qt.Key_Escape) {
                        root.open = false;
                        root.cycleMode = false;
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_Return || ev.key === Qt.Key_Enter || ev.key === Qt.Key_Space) {
                        root.activateSelected();
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_Tab || ev.key === Qt.Key_Right || ev.key === Qt.Key_L) {
                        if (n > 0) root.selectedIndex = (root.selectedIndex + 1) % n;
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_Backtab || ev.key === Qt.Key_Left || ev.key === Qt.Key_H) {
                        if (n > 0) root.selectedIndex = (root.selectedIndex - 1 + n) % n;
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_Delete || ev.key === Qt.Key_X) {
                        root.closeSelected();
                        ev.accepted = true;
                    } else if (ev.key >= Qt.Key_1 && ev.key <= Qt.Key_9) {
                        const target = ev.key - Qt.Key_1;
                        if (target < n) root.activateIndex(target);
                        ev.accepted = true;
                    }
                }

                Keys.onReleased: (ev) => {
                    if (root.cycleMode && (ev.key === Qt.Key_Super_L || ev.key === Qt.Key_Super_R
                            || ev.key === Qt.Key_Meta || ev.key === Qt.Key_Alt)) {
                        root.activateSelected();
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
                    readonly property int maxVisible: Math.max(1, Math.min(root.windows.length, 6))
                    readonly property int tileW: 184
                    readonly property int tileH: 124
                    readonly property int tileGap: 10
                    readonly property int stripWidth: maxVisible * tileW + (maxVisible - 1) * tileGap
                    width: Math.min(parent.width - 64, Math.max(260, stripWidth + 28))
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

                        // Horizontal strip of live ScreencopyView window previews
                        ListView {
                            id: strip
                            Layout.alignment: Qt.AlignHCenter
                            Layout.preferredWidth: Math.min(capsule.width - 24, root.windows.length * (capsule.tileW + capsule.tileGap) - capsule.tileGap)
                            Layout.preferredHeight: capsule.tileH
                            orientation: ListView.Horizontal
                            spacing: capsule.tileGap
                            clip: true
                            model: root.open ? root.windows : []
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
                                            visible: tile.modelData.wsName.length > 0
                                            Layout.preferredWidth: Math.max(15, wsLbl.implicitWidth + 6)
                                            Layout.preferredHeight: 14
                                            radius: Config.cornerRadius
                                            color: tile.sel ? Theme.primary : Theme.alpha(Theme.surface_variant, 0.95)
                                            Text {
                                                id: wsLbl
                                                anchors.centerIn: parent
                                                text: tile.modelData.wsName
                                                color: tile.sel ? Theme.on_primary : Theme.on_surface_variant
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
                                    cursorShape: Qt.PointingHandCursor
                                    onEntered: root.selectedIndex = tile.index
                                    onClicked: root.activateIndex(tile.index)
                                }
                            }
                        }

                        // Minimal single-line selected window label
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6
                            readonly property var curWin: (root.selectedIndex >= 0 && root.selectedIndex < root.windows.length)
                                ? root.windows[root.selectedIndex] : null

                            Text {
                                Layout.fillWidth: true
                                horizontalAlignment: Text.AlignHCenter
                                elide: Text.ElideRight
                                text: parent.curWin
                                      ? (parent.curWin.title + "  ·  WS " + parent.curWin.wsName)
                                      : ""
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
