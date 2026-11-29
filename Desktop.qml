import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import "./widgets"
import "widgets/WidgetCatalog.js" as Catalog
import "."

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
    // OnDemand lets interactive widgets (Scratchpad, Tasks, Countdown) accept clicks to type
    // without stealing focus from normal windows.
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    property bool menuOpen: false
    property int topZ: 10

    function bringToFront(item) {
        if (!item) return;
        root.topZ += 1;
        item.z = root.topZ;
    }

    function applyWidgetConfig(item, cfg) {
        if (!item || !cfg || item.dragging || item.resizing) return;
        const clamped = item.clampPosition(cfg.x, cfg.y, cfg.width, cfg.height);
        item.x = clamped.x;
        item.y = clamped.y;
        item.width = Math.max(item.minWidth, Math.min(item.maxWidth, cfg.width));
        item.height = Math.max(item.minHeight, Math.min(item.maxHeight, cfg.height));
        item.expanded = !!cfg.expanded;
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
                    return Config.getWidgetConfig(modelData.id);
                }

                active: Config.desktopWidgetsEnabled && !!cfg.enabled
                asynchronous: false
                source: active ? ("widgets/" + modelData.file) : ""

                function syncItem() {
                    if (!item) return;
                    item.boundsWidth = root.width;
                    item.boundsHeight = root.height;
                    root.applyWidgetConfig(item, cfg);
                }

                onLoaded: {
                    syncItem();
                    item.activated.connect(function () { root.bringToFront(widgetLoader); });
                    item.closeRequested.connect(function () {
                        Config.updateWidget(widgetLoader.modelData.id, { enabled: false });
                    });
                    item.geometryCommitted.connect(function (gx, gy, gw, gh, gExp) {
                        Config.updateWidget(widgetLoader.modelData.id, {
                            x: gx, y: gy, width: gw, height: gh, expanded: gExp
                        });
                    });
                }

                onCfgChanged: syncItem()

                Connections {
                    target: root
                    function onWidthChanged() { widgetLoader.syncItem(); }
                    function onHeightChanged() { widgetLoader.syncItem(); }
                }
            }
        }

        // ---- Pinned Desktop Folder Widgets (with PDF & document previews)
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
                folderColorKey: String(modelData.colorKey || "primary")
                boundsWidth: root.width
                boundsHeight: root.height
                visible: !!modelData.enabled

                Component.onCompleted: {
                    root.applyWidgetConfig(folderCard, modelData);
                }

                onModelDataChanged: {
                    if (modelData) root.applyWidgetConfig(folderCard, modelData);
                }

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
        radius: Theme.popupRadius > 0 ? Theme.popupRadius : 4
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
                radius: 4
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
                        root.menuOpen = false;
                        root.pickerRequested();
                    }
                }
            }

            Rectangle {
                width: parent.width
                height: 36
                radius: 4
                color: widgetsToggle.containsMouse ? Theme.surface_variant : "transparent"
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.leftMargin: 10
                    text: Config.desktopWidgetsEnabled ? "󰈉  Hide desktop widgets" : "󰈈  Show desktop widgets"
                    color: Theme.foreground
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize
                }
                MouseArea {
                    id: widgetsToggle
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: {
                        Config.set("desktopWidgetsEnabled", !Config.desktopWidgetsEnabled);
                        root.menuOpen = false;
                    }
                }
            }

            Rectangle {
                width: parent.width
                height: 36
                radius: 4
                color: widgetsBtnToggle.containsMouse ? Theme.surface_variant : "transparent"
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.leftMargin: 10
                    text: Config.showDesktopWidgetsButton ? "󰕮  Hide 'Widgets' button" : "󰕮  Show 'Widgets' button"
                    color: Theme.foreground
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize
                }
                MouseArea {
                    id: widgetsBtnToggle
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: {
                        Config.set("showDesktopWidgetsButton", !Config.showDesktopWidgetsButton);
                        root.menuOpen = false;
                    }
                }
            }

            Rectangle {
                width: parent.width
                height: 36
                radius: 4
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
                    onClicked: {
                        Config.set("autoHideBar", !Config.autoHideBar);
                        root.menuOpen = false;
                    }
                }
            }

            Rectangle {
                width: parent.width
                height: 36
                radius: 4
                color: resetLayoutAction.containsMouse ? Theme.surface_variant : "transparent"
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.leftMargin: 10
                    text: "󰑐  Reset widget layout"
                    color: Theme.foreground
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize
                }
                MouseArea {
                    id: resetLayoutAction
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: {
                        Config.resetDesktopLayout();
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
                radius: 4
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
                        root.menuOpen = false;
                        root.wallpaperRequested();
                    }
                }
            }

            Rectangle {
                width: parent.width
                height: 36
                radius: 4
                color: themeModeAction.containsMouse ? Theme.surface_variant : "transparent"
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.leftMargin: 10
                    text: Theme.isDark ? "󰖙  Switch to light theme" : "󰖔  Switch to dark theme"
                    color: Theme.foreground
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize
                }
                MouseArea {
                    id: themeModeAction
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        Theme.toggleMode();
                        root.menuOpen = false;
                    }
                }
            }

            Rectangle {
                width: parent.width
                height: 36
                radius: 4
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
                    onClicked: {
                        Quickshell.execDetached([Config.terminalCmd, "-e", "nvim", Config.configDir]);
                        root.menuOpen = false;
                    }
                }
            }

            Rectangle {
                width: parent.width
                height: 36
                radius: 4
                color: themeAction.containsMouse ? Theme.surface_variant : "transparent"
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.leftMargin: 10
                    text: "󰏘  Refresh theme"
                    color: Theme.foreground
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize
                }
                MouseArea {
                    id: themeAction
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: {
                        Theme.reapply();
                        root.menuOpen = false;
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
