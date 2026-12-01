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
    property bool anyWidgetWantsKeyboard: false
    property bool suppressKeyboardFocus: false
    property int topZ: 10
    readonly property string screenName: root.screen ? String(root.screen.name || "") : ""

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

    // Right-click on the desktop opens the context menu.
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.RightButton
        z: 0
        onClicked: (mouse) => {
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
                onCloseRequested: Config.updateDesktopFolder(folderCard.folderId, { enabled: false })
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
        width: 248
        height: menuColumn.implicitHeight + 18
        radius: Theme.popupRadius
        color: Theme.surface
        border.width: 1
        border.color: Theme.outline_variant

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
                color: pickerAction.containsMouse ? Theme.alpha(Theme.primary, 0.18) : "transparent"
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.leftMargin: 10
                    text: "󰕮  Customize widgets…"
                    color: Theme.primary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize
                    font.bold: true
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
}
