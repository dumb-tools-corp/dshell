import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Io
import "WidgetCatalog.js" as Catalog
import ".."

PanelWindow {
    id: root

    required property var modelData
    signal pickerRequested()
    signal wallpaperRequested()

    screen: modelData
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Bottom
    WlrLayershell.namespace: "quickshell-desktop"
    // Keep keyboardFocus None by default so clicking/dragging widgets never steals
    // Hyprland keyboard focus from newly launched apps. Switch to OnDemand only while
    // the context menu is open or a text-input widget (Scratchpad, Tasks, Countdown)
    // is actively being hovered/edited.
    WlrLayershell.keyboardFocus: (!root.suppressKeyboardFocus && (root.menuOpen || root.anyWidgetWantsKeyboard))
                                 ? WlrKeyboardFocus.OnDemand
                                 : WlrKeyboardFocus.None

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    property bool menuOpen: false
    property real lastContextX: 200
    property real lastContextY: 160
    property bool anyWidgetWantsKeyboard: false
    property bool suppressKeyboardFocus: false
    property int topZ: 10
    readonly property string screenName: root.screen ? String(root.screen.name || "") : ""

    // Pending folder placement coordinates (used by portal picker, drag-and-drop & clipboard paste)
    property real pendingDropX: 200
    property real pendingDropY: 160

    function pinFoldersAt(paths, baseX, baseY) {
        if (!Array.isArray(paths) || paths.length === 0) return;
        if (!Config.desktopWidgetsEnabled) Config.set("desktopWidgetsEnabled", true);
        let added = 0;
        for (let i = 0; i < paths.length; i++) {
            const p = String(paths[i] || "").trim();
            if (!p) continue;
            const tx = Math.max(Theme.popupGapLeft, Math.min(root.width - 108, baseX + i * 108));
            const ty = Math.max(Config.barHeight + Config.barMargin + Theme.popupGapTop, Math.min(root.height - 114, baseY));
            Config.addDesktopFolder(p, "", "", "", tx, ty);
            added++;
        }
        if (added === 1) {
            const parts = String(paths[0]).split("/").filter(s => s.length > 0);
            Notify.status("Pinned folder: " + (parts.length > 0 ? parts[parts.length - 1] : paths[0]));
        } else if (added > 1) {
            Notify.status("Pinned " + added + " folders to desktop");
        }
    }

    function openFolderPortal(xPos, yPos) {
        if (folderPortalProc.running) return;
        root.pendingDropX = xPos;
        root.pendingDropY = yPos;
        folderPortalProc.command = ["python3", Quickshell.shellPath("scripts/pick_folder.py")];
        folderPortalProc.running = true;
    }

    function pasteFolderFromClipboard(xPos, yPos) {
        if (clipFolderProc.running) return;
        root.pendingDropX = xPos;
        root.pendingDropY = yPos;
        clipFolderProc.command = ["python3", Quickshell.shellPath("scripts/clipboard_folders.py")];
        clipFolderProc.running = true;
    }

    function parseDroppedFolders(urls, rawText, xPos, yPos) {
        const args = ["python3", Quickshell.shellPath("scripts/clipboard_folders.py"), "--parse"];
        if (urls && urls.length > 0) {
            for (let i = 0; i < urls.length; i++) args.push(String(urls[i]));
        }
        if (rawText && String(rawText).trim().length > 0) {
            args.push(String(rawText));
        }
        if (args.length <= 3) return;
        root.pendingDropX = xPos;
        root.pendingDropY = yPos;
        dropParseProc.command = args;
        dropParseProc.running = true;
    }

    Process {
        id: folderPortalProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const obj = JSON.parse(String(text || "{}"));
                    if (Array.isArray(obj.paths) && obj.paths.length > 0) {
                        root.pinFoldersAt(obj.paths, root.pendingDropX, root.pendingDropY);
                    }
                } catch (e) {}
            }
        }
    }

    Process {
        id: clipFolderProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const obj = JSON.parse(String(text || "{}"));
                    if (Array.isArray(obj.paths) && obj.paths.length > 0) {
                        root.pinFoldersAt(obj.paths, root.pendingDropX, root.pendingDropY);
                    } else {
                        Notify.status("No folder in clipboard to paste");
                    }
                } catch (e) {
                    Notify.status("No folder in clipboard to paste");
                }
            }
        }
    }

    Process {
        id: dropParseProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const obj = JSON.parse(String(text || "{}"));
                    if (Array.isArray(obj.paths) && obj.paths.length > 0) {
                        root.pinFoldersAt(obj.paths, root.pendingDropX, root.pendingDropY);
                    } else {
                        Notify.status("Drop a folder to pin it as a desktop reference");
                    }
                } catch (e) {}
            }
        }
    }

    // Magnetic snap guide overlay state (visible only while actively dragging a widget or folder)
    property real snapGuideX: -1
    property real snapGuideY: -1
    property string snapBadgeText: ""
    property real snapBadgeX: 0
    property real snapBadgeY: 0

    function clearSnapGuides() {
        root.snapGuideX = -1;
        root.snapGuideY = -1;
        root.snapBadgeText = "";
    }

    function collectSiblingRects(excludeItem) {
        const rects = [];
        for (let i = 0; i < widgetRepeater.count; i++) {
            const ldr = widgetRepeater.itemAt(i);
            if (ldr && ldr.item && ldr.item !== excludeItem && ldr.active && ldr.item.visible) {
                rects.push({ x: ldr.item.x, y: ldr.item.y, w: ldr.item.width, h: ldr.item.height });
            }
        }
        for (let j = 0; j < folderRepeater.count; j++) {
            const fc = folderRepeater.itemAt(j);
            if (fc && fc !== excludeItem && fc.visible) {
                rects.push({ x: fc.x, y: fc.y, w: fc.width, h: fc.height });
            }
        }
        return rects;
    }

    function computeSnap(activeItem, rx, ry, w, h) {
        const snapDist = 9;
        const gap = Math.max(8, Theme.popupGapLeft);
        const margin = Math.max(8, Theme.popupGapLeft);
        const topSafe = Config.barHeight + Config.barMargin + Theme.popupGapTop;
        const siblings = collectSiblingRects(activeItem);

        let bestX = rx;
        let bestDx = snapDist + 1;
        let guideX = -1;

        let bestY = ry;
        let bestDy = snapDist + 1;
        let guideY = -1;

        function tryX(candidateX, lineX) {
            const d = Math.abs(rx - candidateX);
            if (d < bestDx) { bestDx = d; bestX = candidateX; guideX = lineX; }
        }
        function tryY(candidateY, lineY) {
            const d = Math.abs(ry - candidateY);
            if (d < bestDy) { bestDy = d; bestY = candidateY; guideY = lineY; }
        }

        // Screen edges & center
        tryX(margin, margin);
        tryX(root.width - margin - w, root.width - margin);
        tryX((root.width - w) / 2, root.width / 2);

        tryY(topSafe, topSafe);
        tryY(root.height - margin - h, root.height - margin);
        tryY((root.height - h) / 2, root.height / 2);

        // Sibling edges, centers & 12px tidy gap
        for (let i = 0; i < siblings.length; i++) {
            const s = siblings[i];
            tryX(s.x, s.x);
            tryX(s.x + s.w - w, s.x + s.w);
            tryX(s.x + s.w + gap, s.x + s.w + gap);
            tryX(s.x - gap - w, s.x - gap);
            tryX(s.x + s.w / 2 - w / 2, s.x + s.w / 2);

            tryY(s.y, s.y);
            tryY(s.y + s.h - h, s.y + s.h);
            tryY(s.y + s.h + gap, s.y + s.h + gap);
            tryY(s.y - gap - h, s.y - gap);
            tryY(s.y + s.h / 2 - h / 2, s.y + s.h / 2);
        }

        // Soft 16px grid fallback when not snapped to a sibling or edge
        if (guideX < 0) bestX = Math.round(rx / 16) * 16;
        if (guideY < 0) bestY = Math.round(ry / 16) * 16;

        root.snapGuideX = guideX;
        root.snapGuideY = guideY;
        root.snapBadgeX = Math.max(12, Math.min(root.width - 120, bestX));
        root.snapBadgeY = Math.max(topSafe, bestY - 26);
        root.snapBadgeText = Math.round(bestX) + ", " + Math.round(bestY);

        return { x: Math.round(bestX), y: Math.round(bestY) };
    }

    function refreshWidgetKeyboardFocus() {
        let wants = false;
        for (let i = 0; i < widgetRepeater.count; i++) {
            const loader = widgetRepeater.itemAt(i);
            if (loader && loader.item && loader.item.wantsKeyboardFocus) {
                wants = true;
                break;
            }
        }
        if (!wants) {
            for (let j = 0; j < folderRepeater.count; j++) {
                const fc = folderRepeater.itemAt(j);
                if (fc && fc.wantsKeyboardFocus) {
                    wants = true;
                    break;
                }
            }
        }
        root.anyWidgetWantsKeyboard = wants;
    }

    function releaseDesktopFocus() {
        root.menuOpen = false;
        for (let i = 0; i < widgetRepeater.count; i++) {
            const loader = widgetRepeater.itemAt(i);
            if (loader && loader.item && loader.item.releaseFocus) {
                loader.item.releaseFocus();
            }
        }
        for (let j = 0; j < folderRepeater.count; j++) {
            const fc = folderRepeater.itemAt(j);
            if (fc && fc.releaseFocus) fc.releaseFocus();
        }
        root.anyWidgetWantsKeyboard = false;
        root.suppressKeyboardFocus = true;
        focusReleaseCooldown.restart();
    }

    Timer {
        id: focusReleaseCooldown
        interval: 300
        repeat: false
        onTriggered: {
            root.suppressKeyboardFocus = false;
            root.refreshWidgetKeyboardFocus();
        }
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            const name = event ? String(event.name || "") : "";
            if (name === "openwindow" || name === "activewindow" || name === "activewindowv2" || name === "workspace") {
                if (root.menuOpen || root.anyWidgetWantsKeyboard) {
                    root.releaseDesktopFocus();
                }
            }
        }
    }

    function bringToFront(item) {
        if (!item) return;
        root.topZ += 1;
        item.z = root.topZ;
    }

    function applyWidgetConfig(item, cfg) {
        if (!item || !cfg || item.dragging || item.resizing) return;
        const rawX = Math.round(Number(cfg.x) || 0);
        const rawY = Math.round(Number(cfg.y) || 0);
        const effMaxW = item.generalExpandedWidth ? Math.max(item.maxWidth, item.generalExpandedWidth) : item.maxWidth;
        const effMaxH = item.generalExpandedHeight ? Math.max(item.maxHeight, item.generalExpandedHeight) : item.maxHeight;
        const targetW = Math.max(item.minWidth, Math.min(effMaxW, Number(cfg.width) || item.width));
        const targetH = Math.max(item.minHeight, Math.min(effMaxH, Number(cfg.height) || item.height));
        item.width = targetW;
        item.height = targetH;
        item.expanded = !!cfg.expanded;
        if (root.width >= 200 && root.height >= 200) {
            item.boundsWidth = root.width;
            item.boundsHeight = root.height;
            const clamped = item.clampPosition(rawX, rawY, targetW, targetH);
            item.x = clamped.x;
            item.y = clamped.y;
        } else {
            item.x = rawX;
            item.y = rawY;
        }
    }

    // Drag-and-drop folders from Nautilus / file managers onto the desktop as references (never moves files).
    DropArea {
        id: desktopDropArea
        anchors.fill: parent
        z: 9980
        property bool activeDrag: false
        property real dragX: 0
        property real dragY: 0

        onEntered: (drag) => {
            if (drag.hasUrls || drag.hasText) {
                drag.accepted = true;
                drag.action = Qt.CopyAction;
                activeDrag = true;
                dragX = drag.x;
                dragY = drag.y;
            } else {
                drag.accepted = false;
            }
        }

        onPositionChanged: (drag) => {
            dragX = drag.x;
            dragY = drag.y;
        }

        onExited: activeDrag = false

        onDropped: (drop) => {
            activeDrag = false;
            drop.action = Qt.CopyAction;
            drop.accepted = true;
            root.parseDroppedFolders(drop.urls, drop.text, Math.round(drop.x - 48), Math.round(drop.y - 51));
        }
    }

    // Subtle visual drop indicator while dragging a folder over the desktop
    Rectangle {
        visible: desktopDropArea.activeDrag
        z: 9985
        x: Math.max(16, Math.min(root.width - width - 16, desktopDropArea.dragX - width / 2))
        y: Math.max(Config.barHeight + Config.barMargin + 16, Math.min(root.height - height - 16, desktopDropArea.dragY - 46))
        width: dropHintRow.implicitWidth + 24
        height: 34
        radius: Theme.popupRadius
        color: Theme.alpha(Theme.surface, 0.94)
        border.width: 1
        border.color: Theme.primary

        Row {
            id: dropHintRow
            anchors.centerIn: parent
            spacing: 8
            Text { text: "󰉋"; color: Theme.primary; font.family: Theme.fontFamily; font.pixelSize: 14 }
            Text { text: "Drop to pin folder reference"; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true }
        }
    }

    // Right-click on the desktop opens the context menu.
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.RightButton
        z: 0
        onClicked: (mouse) => {
            root.lastContextX = mouse.x;
            root.lastContextY = mouse.y;
            const menu = contextMenu;
            menu.x = Math.max(12, Math.min(mouse.x, root.width - menu.width - 12));
            menu.y = Math.max(12, Math.min(mouse.y, root.height - menu.height - 12));
            root.menuOpen = true;
        }
    }

    // Left-click outside dismisses context menu.
    MouseArea {
        anchors.fill: parent
        visible: root.menuOpen
        acceptedButtons: Qt.LeftButton
        z: 9998
        onClicked: root.menuOpen = false
    }

    Item {
        id: widgetsLayer
        anchors.fill: parent
        visible: Config.desktopWidgetsEnabled
        z: 1

        // Dynamically lazy-load ONLY enabled widgets from the 34-widget catalog (zero RAM when disabled)
        Repeater {
            id: widgetRepeater
            model: Catalog.WIDGETS

            delegate: Loader {
                id: widgetLoader
                required property var modelData
                readonly property var cfg: {
                    const _rev = Config.desktopLayoutRevision;
                    return Config.getWidgetConfigForScreen(root.screenName, modelData.id);
                }

                active: Config.desktopWidgetsEnabled && !!cfg.enabled
                asynchronous: false
                source: active ? Qt.resolvedUrl(modelData.file) : ""

                function syncItem() {
                    if (!item) return;
                    item.boundsWidth = root.width;
                    item.boundsHeight = root.height;
                    root.applyWidgetConfig(item, cfg);
                }

                onLoaded: {
                    syncItem();
                    item.snapCallback = function (it, rx, ry, w, h) {
                        return root.computeSnap(it, rx, ry, w, h);
                    };
                    item.dragEnded.connect(root.clearSnapGuides);
                    item.activated.connect(function () { root.bringToFront(widgetLoader); });
                    item.wantsKeyboardFocusChanged.connect(root.refreshWidgetKeyboardFocus);
                    item.closeRequested.connect(function () {
                        Config.updateWidgetForScreen(root.screenName, widgetLoader.modelData.id, { enabled: false });
                    });
                    item.geometryCommitted.connect(function (gx, gy, gw, gh, gExp) {
                        Config.updateWidgetForScreen(root.screenName, widgetLoader.modelData.id, {
                            x: gx, y: gy, width: gw, height: gh, expanded: gExp
                        });
                    });
                    root.refreshWidgetKeyboardFocus();
                }

                onActiveChanged: {
                    if (!active) root.refreshWidgetKeyboardFocus();
                }

                onCfgChanged: syncItem()

                Connections {
                    target: root
                    function onWidthChanged() { widgetLoader.syncItem(); }
                    function onHeightChanged() { widgetLoader.syncItem(); }
                }
            }
        }

        // ---- Pinned Desktop Folder Widgets
        Repeater {
            id: folderRepeater
            model: {
                const _rev = Config.desktopLayoutRevision;
                return Array.isArray(Config.desktopFolders) ? Config.desktopFolders : [];
            }

            delegate: FolderWidget {
                id: folderCard
                required property var modelData

                folderId: String(modelData.id || "folder")
                folderLabel: String(modelData.label || "Folder")
                rootPath: String(modelData.path || (Config.homeDir + "/Desktop"))
                folderIcon: String(modelData.icon || "󰉋")
                folderColorKey: String(modelData.colorKey || "#4A90E2")
                boundsWidth: root.width
                boundsHeight: root.height
                visible: !!modelData.enabled

                function syncFolder() {
                    if (!modelData) return;
                    boundsWidth = root.width;
                    boundsHeight = root.height;
                    root.applyWidgetConfig(folderCard, modelData);
                }

                Component.onCompleted: {
                    syncFolder();
                    Qt.callLater(syncFolder);
                }

                onModelDataChanged: syncFolder()

                Connections {
                    target: root
                    function onWidthChanged() { folderCard.syncFolder(); }
                    function onHeightChanged() { folderCard.syncFolder(); }
                }

                Connections {
                    target: Config
                    function onIsLoadedChanged() { folderCard.syncFolder(); }
                }

                snapCallback: function (it, rx, ry, w, h) {
                    return root.computeSnap(it, rx, ry, w, h);
                }
                onDragEnded: root.clearSnapGuides()
                onActivated: root.bringToFront(folderCard)
                onWantsKeyboardFocusChanged: root.refreshWidgetKeyboardFocus()
                onCloseRequested: Config.updateDesktopFolder(folderCard.folderId, { enabled: false })
                onRemoveRequested: Config.removeDesktopFolder(folderCard.folderId)
                onGeometryCommitted: (gx, gy, gw, gh, gExp) => {
                    Config.updateDesktopFolder(folderCard.folderId, {
                        x: gx, y: gy, width: gw, height: gh, expanded: gExp
                    });
                }
            }
        }
    }

    // Live magnetic snap guide lines + coordinate badge (zero cost when idle)
    Item {
        anchors.fill: parent
        z: 9990
        visible: root.snapGuideX >= 0 || root.snapGuideY >= 0 || root.snapBadgeText.length > 0

        Rectangle {
            visible: root.snapGuideX >= 0
            x: Math.round(root.snapGuideX)
            y: 0
            width: 1
            height: parent.height
            color: Theme.alpha(Theme.primary, 0.78)
        }
        Rectangle {
            visible: root.snapGuideY >= 0
            x: 0
            y: Math.round(root.snapGuideY)
            width: parent.width
            height: 1
            color: Theme.alpha(Theme.primary, 0.78)
        }
        Rectangle {
            visible: root.snapBadgeText.length > 0
            x: root.snapBadgeX
            y: root.snapBadgeY
            width: snapLbl.implicitWidth + 14
            height: 20
            radius: Config.cornerRadius
            color: Theme.alpha(Theme.surface, 0.94)
            border.width: 1
            border.color: Theme.primary
            Text {
                id: snapLbl
                anchors.centerIn: parent
                text: root.snapBadgeText
                color: Theme.foreground
                font.family: Theme.fontFamily
                font.pixelSize: 10
                font.bold: true
            }
        }
    }

    // Subtle floating "Widgets" customize pill in bottom-right corner of desktop (hideable in Config)
    Rectangle {
        id: customizePill
        visible: Config.showDesktopWidgetsButton
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: 16
        z: 20
        width: pillRow.implicitWidth + 18
        height: 28
        radius: Config.cornerRadius
        color: Theme.alpha(Theme.surface, pillMouse.containsMouse ? 0.94 : 0.62)
        border.width: 1
        border.color: pillMouse.containsMouse ? Theme.primary : Theme.alpha(Theme.outline_variant, 0.7)

        Behavior on color { ColorAnimation { duration: 120 } }
        Behavior on border.color { ColorAnimation { duration: 120 } }

        Row {
            id: pillRow
            anchors.centerIn: parent
            spacing: 6
            Text {
                text: "󰕮"
                color: Theme.primary
                font.family: Theme.fontFamily
                font.pixelSize: 13
            }
            Text {
                text: "Widgets"
                color: Theme.foreground
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
            }
        }

        MouseArea {
            id: pillMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.pickerRequested()
        }
    }

    // Right-click desktop context menu
    Rectangle {
        id: contextMenu
        visible: root.menuOpen
        z: 9999
        width: 256
        height: menuColumn.implicitHeight + 18
        radius: Theme.popupRadius
        color: Theme.surface
        border.width: Theme.popupBorderWidth
        border.color: Theme.popupBorderColor

        Column {
            id: menuColumn
            anchors.fill: parent
            anchors.margins: 8
            spacing: 3

            Text {
                text: "DESKTOP"
                leftPadding: 10
                topPadding: 7
                bottomPadding: 7
                color: Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.bold: true
            }

            Rectangle {
                width: parent.width
                height: 36
                radius: Config.cornerRadius
                color: addFolderAction.containsMouse ? Theme.alpha(Theme.primary, 0.18) : "transparent"
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.leftMargin: 10
                    text: "󰉋  Add folder to Desktop…"
                    color: Theme.primary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize
                    font.bold: true
                }
                MouseArea {
                    id: addFolderAction
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        const px = Math.round(root.lastContextX - 48);
                        const py = Math.round(root.lastContextY - 51);
                        root.releaseDesktopFocus();
                        root.openFolderPortal(px, py);
                    }
                }
            }

            Rectangle {
                width: parent.width
                height: 36
                radius: Config.cornerRadius
                color: pasteFolderAction.containsMouse ? Theme.surface_variant : "transparent"
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.leftMargin: 10
                    text: "󰅌  Paste folder to Desktop"
                    color: Theme.foreground
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize
                }
                MouseArea {
                    id: pasteFolderAction
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        const px = Math.round(root.lastContextX - 48);
                        const py = Math.round(root.lastContextY - 51);
                        root.releaseDesktopFocus();
                        root.pasteFolderFromClipboard(px, py);
                    }
                }
            }

            Rectangle {
                width: parent.width
                height: 1
                color: Theme.outline_variant
            }

            Rectangle {
                width: parent.width
                height: 36
                radius: Config.cornerRadius
                color: pickerAction.containsMouse ? Theme.surface_variant : "transparent"
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.leftMargin: 10
                    text: "󰕮  Customize widgets…"
                    color: Theme.foreground
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize
                }
                MouseArea {
                    id: pickerAction
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.releaseDesktopFocus();
                        root.pickerRequested();
                    }
                }
            }

            Rectangle {
                width: parent.width
                height: 36
                radius: Config.cornerRadius
                color: autoHideAction.containsMouse ? Theme.surface_variant : "transparent"
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.leftMargin: 10
                    text: Config.autoHideBar ? "󰘕  Pin top bar" : "󰘔  Auto-hide top bar"
                    color: Theme.foreground
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize
                }
                MouseArea {
                    id: autoHideAction
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        Config.set("autoHideBar", !Config.autoHideBar);
                        root.menuOpen = false;
                    }
                }
            }

            Rectangle {
                width: parent.width
                height: 1
                color: Theme.outline_variant
            }

            Rectangle {
                width: parent.width
                height: 36
                radius: Config.cornerRadius
                color: wallpaperAction.containsMouse ? Theme.surface_variant : "transparent"
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.leftMargin: 10
                    text: "󰸉  Change wallpaper…"
                    color: Theme.foreground
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize
                }
                MouseArea {
                    id: wallpaperAction
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.releaseDesktopFocus();
                        root.wallpaperRequested();
                    }
                }
            }

            Rectangle {
                width: parent.width
                height: 36
                radius: Config.cornerRadius
                color: configAction.containsMouse ? Theme.surface_variant : "transparent"
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.leftMargin: 10
                    text: "󰒓  Open Quickshell config"
                    color: Theme.foreground
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize
                }
                MouseArea {
                    id: configAction
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.releaseDesktopFocus();
                        Quickshell.execDetached([Config.terminalCmd, "-e", "nvim", Config.configDir]);
                    }
                }
            }
        }
    }

    Shortcut {
        sequence: "Escape"
        enabled: root.menuOpen
        onActivated: root.menuOpen = false
    }

    Shortcut {
        sequence: "Ctrl+V"
        enabled: root.menuOpen
        onActivated: {
            const px = Math.round(root.lastContextX - 48);
            const py = Math.round(root.lastContextY - 51);
            root.releaseDesktopFocus();
            root.pasteFolderFromClipboard(px, py);
        }
    }
}
