import QtQuick
import QtQuick.Layouts
import Quickshell
import "WidgetCatalog.js" as Catalog
import ".."

// OS-style Desktop Folder icon:
// - Clean folder icon + label floating directly on the desktop
// - Drag anywhere on the desktop to reposition
// - Left-click opens the folder in the native file manager (nautilus / xdg-open)
// - Right-click opens an inline icon & color customizer popover
Item {
    id: root

    property string folderId: "folder-desktop"
    property string rootPath: Config.homeDir + "/Desktop"
    property string folderLabel: "Desktop"
    property string folderIcon: "󰉋"
    property string folderColorKey: "primary"

    property real boundsWidth: parent ? parent.width : 1920
    property real boundsHeight: parent ? parent.height : 1080
    property int edgeMargin: 12
    property int topSafeMargin: Config.barHeight + Config.barMargin + 10

    property int minWidth: 96
    property int minHeight: 102
    property int maxWidth: 96
    property int maxHeight: 102
    property bool expanded: false
    property bool dragging: false
    property bool resizing: false
    property bool customizerOpen: false

    signal activated()
    signal closeRequested()
    signal geometryCommitted(real gx, real gy, real gw, real gh, bool gExpanded)

    width: 96
    height: 102

    readonly property color accentColor: {
        if (folderColorKey === "secondary") return Theme.secondary;
        if (folderColorKey === "warning") return Theme.warning;
        if (folderColorKey === "success") return Theme.success;
        if (folderColorKey === "color6") return Theme.color6;
        if (folderColorKey === "error") return Theme.error;
        if (folderColorKey === "foreground") return Theme.foreground;
        return Theme.primary;
    }

    function clampPosition(nx, ny, nw, nh) {
        const bw = Math.max(400, root.boundsWidth || 1920);
        const bh = Math.max(300, root.boundsHeight || 1080);
        const cx = Math.max(root.edgeMargin, Math.min(nx, bw - nw - root.edgeMargin));
        const cy = Math.max(root.topSafeMargin, Math.min(ny, bh - nh - root.edgeMargin));
        return { x: Math.round(cx), y: Math.round(cy) };
    }

    function openInFileManager() {
        const p = Config.expandHome(root.rootPath);
        Quickshell.execDetached([
            "sh", "-c",
            "if command -v nautilus >/dev/null 2>&1; then exec nautilus \"$1\"; else exec xdg-open \"$1\"; fi",
            "_", p
        ]);
    }

    // Hover / selection highlight tile
    Rectangle {
        id: tileBg
        anchors.fill: parent
        radius: Math.max(6, Theme.popupRadius)
        color: (iconHover.hovered || root.dragging || root.customizerOpen)
            ? Theme.alpha(Theme.surface, 0.72)
            : "transparent"
        border.width: (iconHover.hovered || root.dragging || root.customizerOpen) ? 1 : 0
        border.color: root.dragging || root.customizerOpen ? root.accentColor : Theme.alpha(Theme.outline, 0.75)

        Behavior on color { ColorAnimation { duration: 110 } }

        Column {
            anchors.centerIn: parent
            spacing: 5
            width: parent.width - 10

            // OS-style layered folder silhouette with customizable emblem glyph
            Item {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 60
                height: 50

                // Back folder tab
                Rectangle {
                    x: 2
                    y: 2
                    width: 24
                    height: 11
                    radius: 3
                    color: Qt.darker(root.accentColor, 1.32)
                }

                // Back folder plate
                Rectangle {
                    x: 2
                    y: 8
                    width: 56
                    height: 38
                    radius: 5
                    color: Qt.darker(root.accentColor, 1.25)
                }

                // Subtle inner paper peek line
                Rectangle {
                    x: 7
                    y: 11
                    width: 46
                    height: 4
                    radius: 1
                    color: Theme.alpha(Theme.on_primary, 0.45)
                }

                // Front folder body
                Rectangle {
                    x: 2
                    y: 14
                    width: 56
                    height: 34
                    radius: 5
                    color: root.accentColor
                    border.width: 1
                    border.color: Theme.alpha(Theme.on_primary, 0.22)

                    // Top sheen accent
                    Rectangle {
                        anchors.top: parent.top
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.margins: 1
                        height: 2
                        radius: 1
                        color: Theme.alpha(Theme.on_primary, 0.25)
                    }

                    // Customizable icon glyph embedded on the folder face
                    Text {
                        anchors.centerIn: parent
                        text: root.folderIcon
                        color: Theme.on_primary
                        font.family: Theme.fontFamily
                        font.pixelSize: 20
                    }
                }
            }

            // Readable label pill over any wallpaper
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(parent.width, labelText.implicitWidth + 10)
                height: labelText.implicitHeight + 4
                radius: 3
                color: Theme.alpha(Theme.background, iconHover.hovered ? 0.55 : 0.42)

                Text {
                    id: labelText
                    anchors.centerIn: parent
                    width: Math.min(parent.width - 6, implicitWidth)
                    text: root.folderLabel
                    elide: Text.ElideRight
                    horizontalAlignment: Text.AlignHCenter
                    color: Theme.foreground
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    font.bold: true
                }
            }
        }
    }

    HoverHandler {
        id: iconHover
        cursorShape: root.dragging ? Qt.ClosedHandCursor : Qt.PointingHandCursor
    }

    // Left-click = open in file manager; drag = reposition; right-click = customize icon & color
    MouseArea {
        id: folderMouse
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        property real pressX: 0
        property real pressY: 0
        property real startX: 0
        property real startY: 0
        property bool moved: false

        onPressed: (mouse) => {
            root.activated();
            if (mouse.button === Qt.RightButton) {
                root.customizerOpen = !root.customizerOpen;
                return;
            }
            root.customizerOpen = false;
            const pt = mapToItem(root.parent, mouse.x, mouse.y);
            pressX = pt.x;
            pressY = pt.y;
            startX = root.x;
            startY = root.y;
            moved = false;
        }

        onPositionChanged: (mouse) => {
            if (!(mouse.buttons & Qt.LeftButton)) return;
            const pt = mapToItem(root.parent, mouse.x, mouse.y);
            const dx = pt.x - pressX;
            const dy = pt.y - pressY;
            if (!moved && (Math.abs(dx) > 5 || Math.abs(dy) > 5)) {
                moved = true;
                root.dragging = true;
            }
            if (moved) {
                const c = root.clampPosition(startX + dx, startY + dy, root.width, root.height);
                root.x = c.x;
                root.y = c.y;
            }
        }

        onReleased: (mouse) => {
            if (mouse.button !== Qt.LeftButton) return;
            if (moved) {
                root.dragging = false;
                root.geometryCommitted(root.x, root.y, root.width, root.height, false);
            } else {
                root.openInFileManager();
            }
        }
    }

    // Inline right-click Icon & Color customizer popover
    Rectangle {
        id: customizer
        visible: root.customizerOpen
        z: 50
        width: 212
        height: popCol.implicitHeight + 16
        x: (root.x + root.width + width + 16 > root.boundsWidth) ? (-width - 8) : (root.width + 8)
        y: Math.max(-root.y + root.topSafeMargin, Math.min(0, root.boundsHeight - root.y - height - 12))
        radius: Math.max(4, Theme.popupRadius)
        color: Theme.surface
        border.width: 1
        border.color: Theme.outline_variant

        MouseArea { anchors.fill: parent }

        ColumnLayout {
            id: popCol
            anchors.fill: parent
            anchors.margins: 8
            spacing: 8

            RowLayout {
                Layout.fillWidth: true
                Text {
                    Layout.fillWidth: true
                    text: root.folderLabel.toUpperCase()
                    elide: Text.ElideRight
                    color: Theme.on_surface_variant
                    font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true
                }
                Text {
                    text: "󰅖"
                    color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 11
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.customizerOpen = false }
                }
            }

            // 4x4 icon selector grid
            GridLayout {
                Layout.fillWidth: true
                columns: 4
                columnSpacing: 4
                rowSpacing: 4

                Repeater {
                    model: Catalog.FOLDER_ICONS
                    delegate: Rectangle {
                        required property var modelData
                        readonly property bool sel: root.folderIcon === modelData.glyph
                        Layout.fillWidth: true
                        height: 30
                        radius: 3
                        color: sel ? Theme.alpha(root.accentColor, 0.25) : Theme.alpha(Theme.surface_variant, 0.7)
                        border.width: 1
                        border.color: sel ? root.accentColor : Theme.outline_variant

                        Text {
                            anchors.centerIn: parent
                            text: parent.modelData.glyph
                            color: parent.sel ? root.accentColor : Theme.foreground
                            font.family: Theme.fontFamily; font.pixelSize: 15
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                Config.updateDesktopFolder(root.folderId, { icon: parent.modelData.glyph });
                            }
                        }
                    }
                }
            }

            // Color accent row
            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                Repeater {
                    model: Catalog.FOLDER_COLORS
                    delegate: Rectangle {
                        required property string modelData
                        readonly property color cVal: {
                            if (modelData === "secondary") return Theme.secondary;
                            if (modelData === "warning") return Theme.warning;
                            if (modelData === "success") return Theme.success;
                            if (modelData === "color6") return Theme.color6;
                            if (modelData === "error") return Theme.error;
                            if (modelData === "foreground") return Theme.foreground;
                            return Theme.primary;
                        }
                        readonly property bool sel: root.folderColorKey === modelData
                        width: 20; height: 20; radius: 10
                        color: cVal
                        border.width: sel ? 2 : 1
                        border.color: sel ? Theme.foreground : Theme.outline_variant
                        MouseArea {
                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onClicked: Config.updateDesktopFolder(root.folderId, { colorKey: parent.modelData })
                        }
                    }
                }
            }

            Rectangle { Layout.fillWidth: true; height: 1; color: Theme.outline_variant }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                Rectangle {
                    Layout.fillWidth: true; height: 24; radius: 3
                    color: opM.containsMouse ? Theme.alpha(Theme.primary, 0.2) : Theme.surface_variant
                    Text { anchors.centerIn: parent; text: "󰏌 Open"; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10 }
                    MouseArea {
                        id: opM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: { root.customizerOpen = false; root.openInFileManager(); }
                    }
                }
                Rectangle {
                    Layout.fillWidth: true; height: 24; radius: 3
                    color: rmM.containsMouse ? Theme.alpha(Theme.error, 0.25) : Theme.surface_variant
                    Text { anchors.centerIn: parent; text: "󰆴 Hide"; color: rmM.containsMouse ? Theme.error : Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10 }
                    MouseArea {
                        id: rmM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: { root.customizerOpen = false; root.closeRequested(); }
                    }
                }
            }
        }
    }
}
