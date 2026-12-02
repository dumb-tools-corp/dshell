import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "WidgetCatalog.js" as Catalog
import ".."

// OS-style Desktop Folder reference icon:
// - Points to any directory on disk without moving or modifying it
// - Supports custom colors (16 presets + any #RRGGBB hex), custom icons (24 presets + any glyph/emoji), and custom labels
// - Drag anywhere on the desktop to reposition
// - Left-click opens the folder in the native file manager (nautilus / xdg-open)
// - Middle-click (or Customizer Peek button) opens a Quick-Peek popover of recent files
// - Right-click opens an inline customizer popover (label, icon, color, open, hide, remove reference)
Item {
    id: root

    property string folderId: "folder-desktop"
    property string rootPath: Config.homeDir + "/Desktop"
    property string folderLabel: "Desktop"
    property string folderIcon: "󰉋"
    property string folderColorKey: "#4A90E2"
    property bool isFile: false

    property real boundsWidth: parent ? parent.width : 1920
    property real boundsHeight: parent ? parent.height : 1080
    property int edgeMargin: Math.max(8, Theme.popupGapLeft)
    property int topSafeMargin: Config.barHeight + Config.barMargin + Theme.popupGapTop

    property int minWidth: 96
    property int minHeight: 102
    property int maxWidth: 96
    property int maxHeight: 102
    property bool expanded: false
    property bool dragging: false
    property bool resizing: false
    property bool selected: false
    property bool customizerOpen: false
    property bool peekOpen: false
    property bool peekLoading: false
    property var peekEntries: []
    property int peekTotalCount: 0
    property bool adaptiveLightBg: !Theme.isDark
    property bool adaptiveBusyBg: false
    property bool adaptiveSplitBg: false
    property var snapCallback: null

    readonly property bool wantsKeyboardFocus: root.customizerOpen || root.peekOpen

    signal activated()
    signal closeRequested()
    signal removeRequested()
    signal selectionToggled(bool additive)
    signal groupDragStarted()
    signal groupDragMoved(real dx, real dy)
    signal groupDragEnded()
    signal geometryCommitted(real gx, real gy, real gw, real gh, bool gExpanded)
    signal dragEnded()

    width: 96
    height: 102

    // Wallpaper-independent fixed folder color (supports any #RGB / #RRGGBB hex).
    readonly property color accentColor: Catalog.resolveFolderColor(folderColorKey)
    readonly property color glyphOnFolder: (accentColor.r * 0.299 + accentColor.g * 0.587 + accentColor.b * 0.114) > 0.65
        ? "#111318"
        : "#FFFFFF"

    function releaseFocus() {
        root.customizerOpen = false;
        root.peekOpen = false;
    }

    function toggleQuickPeek() {
        if (root.isFile) {
            const p = Config.expandHome(root.rootPath);
            const idx = p.lastIndexOf("/");
            const parentDir = idx > 0 ? p.slice(0, idx) : "/";
            Quickshell.execDetached([
                "sh", "-c",
                "if command -v nautilus >/dev/null 2>&1; then exec nautilus \"$1\"; else exec xdg-open \"$1\"; fi",
                "_", parentDir
            ]);
            return;
        }
        if (root.peekOpen) {
            root.peekOpen = false;
            return;
        }
        root.customizerOpen = false;
        root.peekOpen = true;
        root.refreshQuickPeek();
    }

    function refreshQuickPeek() {
        const p = Config.expandHome(root.rootPath);
        if (!p) return;
        root.peekLoading = true;
        if (peekProc.running) peekProc.running = false;
        peekProc.command = [
            "python3", "-c",
            "import os, sys, json, time\n" +
            "root = sys.argv[1]\n" +
            "if not os.path.isdir(root):\n" +
            "    print(json.dumps({'ok': False, 'total': 0, 'items': []})); sys.exit(0)\n" +
            "def fmt_sz(n):\n" +
            "    for u in ('B','KB','MB','GB','TB'):\n" +
            "        if n < 1024 or u == 'TB': return (f'{n:.0f}{u}' if u=='B' else f'{n:.1f}{u}')\n" +
            "        n /= 1024.0\n" +
            "def fmt_age(mt):\n" +
            "    d = max(0, int(time.time() - mt))\n" +
            "    if d < 60: return 'now'\n" +
            "    if d < 3600: return f'{d//60}m'\n" +
            "    if d < 86400: return f'{d//3600}h'\n" +
            "    if d < 86400*30: return f'{d//86400}d'\n" +
            "    return f'{d//(86400*30)}mo'\n" +
            "rows = []\n" +
            "try:\n" +
            "    with os.scandir(root) as it:\n" +
            "        for e in it:\n" +
            "            if e.name.startswith('.'): continue\n" +
            "            try:\n" +
            "                st = e.stat(follow_symlinks=False)\n" +
            "                is_dir = e.is_dir(follow_symlinks=True)\n" +
            "                rows.append((st.st_mtime, e.name, e.path, is_dir, st.st_size))\n" +
            "            except OSError:\n" +
            "                pass\n" +
            "except OSError:\n" +
            "    pass\n" +
            "total = len(rows)\n" +
            "rows.sort(key=lambda r: r[0], reverse=True)\n" +
            "items = []\n" +
            "for mt, name, path, is_dir, sz in rows[:8]:\n" +
            "    items.append({'name': name, 'path': path, 'isDir': is_dir, 'meta': ('Folder' if is_dir else fmt_sz(sz)) + ' · ' + fmt_age(mt)})\n" +
            "print(json.dumps({'ok': True, 'total': total, 'items': items}))\n",
            p
        ];
        peekProc.running = true;
    }

    function peekGlyph(item) {
        if (!item) return "󰈔";
        if (item.isDir) return "󰉋";
        const name = String(item.name || "").toLowerCase();
        const dot = name.lastIndexOf(".");
        const ext = dot >= 0 ? name.slice(dot + 1) : "";
        if (["png", "jpg", "jpeg", "webp", "gif", "svg", "avif"].indexOf(ext) !== -1) return "󰋩";
        if (["mp4", "mkv", "webm", "mov", "avi"].indexOf(ext) !== -1) return "󰕧";
        if (["mp3", "flac", "wav", "ogg", "m4a"].indexOf(ext) !== -1) return "󰝚";
        if (ext === "pdf") return "󰈦";
        if (["zip", "tar", "gz", "xz", "7z", "rar", "zst"].indexOf(ext) !== -1) return "󰗄";
        if (["py", "js", "ts", "qml", "lua", "rs", "go", "c", "cpp", "h", "sh", "json", "toml", "yaml", "yml", "md"].indexOf(ext) !== -1) return "󰈮";
        return "󰈔";
    }

    function openPeekEntry(item) {
        if (!item || !item.path) return;
        root.peekOpen = false;
        Quickshell.execDetached(["xdg-open", String(item.path)]);
    }

    function copyPeekPath(item) {
        if (!item || !item.path) return;
        Quickshell.execDetached(["wl-copy", String(item.path)]);
        Notify.status("Copied path: " + String(item.name || item.path));
    }

    Process {
        id: peekProc
        stdout: StdioCollector {
            onStreamFinished: {
                root.peekLoading = false;
                try {
                    const res = JSON.parse(text);
                    root.peekTotalCount = Number(res.total) || 0;
                    root.peekEntries = Array.isArray(res.items) ? res.items : [];
                } catch (e) {
                    root.peekTotalCount = 0;
                    root.peekEntries = [];
                }
            }
        }
    }

    function applyHexColor(raw) {
        let s = String(raw || "").trim();
        if (s.length > 0 && s.charAt(0) !== "#") s = "#" + s;
        if (/^#([0-9a-fA-F]{3}|[0-9a-fA-F]{6})$/.test(s)) {
            Config.updateDesktopFolder(root.folderId, { colorKey: s.toUpperCase() });
            return true;
        }
        return false;
    }

    function applyCustomGlyph(raw) {
        const g = String(raw || "").trim();
        if (g.length > 0) {
            Config.updateDesktopFolder(root.folderId, { icon: g });
            return true;
        }
        return false;
    }

    function applyCustomLabel(raw) {
        const lbl = String(raw || "").trim();
        if (lbl.length > 0 && lbl !== root.folderLabel) {
            Config.updateDesktopFolder(root.folderId, { label: lbl });
        }
    }

    function clampPosition(nx, ny, nw, nh) {
        if (!root.boundsWidth || root.boundsWidth < 200 || !root.boundsHeight || root.boundsHeight < 200) {
            return { x: Math.round(Number(nx) || 0), y: Math.round(Number(ny) || 0) };
        }
        const bw = root.boundsWidth;
        const bh = root.boundsHeight;
        const cx = Math.max(root.edgeMargin, Math.min(nx, bw - nw - root.edgeMargin));
        const cy = Math.max(root.topSafeMargin, Math.min(ny, bh - nh - root.edgeMargin));
        return { x: Math.round(cx), y: Math.round(cy) };
    }

    function openInFileManager() {
        const p = Config.expandHome(root.rootPath);
        Quickshell.execDetached([
            "sh", "-c",
            "if [ -d \"$1\" ] && command -v nautilus >/dev/null 2>&1; then exec nautilus \"$1\"; else exec xdg-open \"$1\"; fi",
            "_", p
        ]);
    }

    // Hover / selection highlight tile (transparent background so folder text never gets a backdrop)
    Rectangle {
        id: tileBg
        anchors.fill: parent
        radius: Config.cornerRadius
        color: root.selected ? Theme.alpha(Theme.primary, 0.16) : "transparent"
        border.width: root.selected ? 2 : ((iconHover.hovered || root.dragging || root.customizerOpen || root.peekOpen) ? 1 : 0)
        border.color: root.selected ? Theme.primary : (root.dragging || root.customizerOpen || root.peekOpen ? root.accentColor : Theme.alpha(Theme.outline, 0.75))

        Behavior on border.color { ColorAnimation { duration: 110 } }

        Column {
            anchors.centerIn: parent
            spacing: 5
            width: parent.width - 10

            // OS-style layered folder silhouette (directories) or document page silhouette (files)
            Item {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 60
                height: 50

                // Folder silhouette (when not a file)
                Item {
                    anchors.fill: parent
                    visible: !root.isFile

                    // Back folder tab
                    Rectangle {
                        x: 2
                        y: 2
                        width: 24
                        height: 11
                        radius: Config.cornerRadius
                        color: Qt.darker(root.accentColor, 1.32)
                    }

                    // Back folder plate
                    Rectangle {
                        x: 2
                        y: 8
                        width: 56
                        height: 38
                        radius: Config.cornerRadius
                        color: Qt.darker(root.accentColor, 1.25)
                    }

                    // Subtle inner paper peek line
                    Rectangle {
                        x: 7
                        y: 11
                        width: 46
                        height: 4
                        radius: Config.cornerRadius
                        color: Qt.rgba(root.glyphOnFolder.r, root.glyphOnFolder.g, root.glyphOnFolder.b, 0.45)
                    }

                    // Front folder body
                    Rectangle {
                        x: 2
                        y: 14
                        width: 56
                        height: 34
                        radius: Config.cornerRadius
                        color: root.accentColor
                        border.width: 1
                        border.color: Qt.rgba(root.glyphOnFolder.r, root.glyphOnFolder.g, root.glyphOnFolder.b, 0.22)

                        // Top sheen accent
                        Rectangle {
                            anchors.top: parent.top
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.margins: 1
                            height: 2
                            radius: Config.cornerRadius
                            color: Qt.rgba(root.glyphOnFolder.r, root.glyphOnFolder.g, root.glyphOnFolder.b, 0.25)
                        }

                        // Customizable icon glyph embedded on the folder face
                        Text {
                            anchors.centerIn: parent
                            text: root.folderIcon
                            color: root.glyphOnFolder
                            font.family: Theme.fontFamily
                            font.pixelSize: 20
                        }

                        // Subtle shortcut-link indicator in bottom-right corner (non-destructive reference)
                        Rectangle {
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            anchors.margins: 2
                            width: 12
                            height: 12
                            radius: Config.cornerRadius
                            color: Qt.rgba(0, 0, 0, 0.35)

                            Text {
                                anchors.centerIn: parent
                                text: "↗"
                                color: "#FFFFFF"
                                font.family: Theme.fontFamily
                                font.pixelSize: 8
                                font.bold: true
                            }
                        }
                    }
                }

                // File / document silhouette (when isFile is true)
                Item {
                    anchors.fill: parent
                    visible: root.isFile

                    Rectangle {
                        x: 9
                        y: 2
                        width: 42
                        height: 46
                        radius: Config.cornerRadius
                        color: root.accentColor
                        border.width: 1
                        border.color: Qt.rgba(root.glyphOnFolder.r, root.glyphOnFolder.g, root.glyphOnFolder.b, 0.25)

                        // Folded top-right dog-ear corner accent
                        Rectangle {
                            anchors.top: parent.top
                            anchors.right: parent.right
                            width: 11
                            height: 11
                            radius: Config.cornerRadius
                            color: Qt.darker(root.accentColor, 1.32)
                        }

                        // Top sheen line
                        Rectangle {
                            anchors.top: parent.top
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.margins: 1
                            anchors.rightMargin: 12
                            height: 2
                            radius: Config.cornerRadius
                            color: Qt.rgba(root.glyphOnFolder.r, root.glyphOnFolder.g, root.glyphOnFolder.b, 0.28)
                        }

                        // File glyph
                        Text {
                            anchors.centerIn: parent
                            text: root.folderIcon
                            color: root.glyphOnFolder
                            font.family: Theme.fontFamily
                            font.pixelSize: 21
                        }

                        // Shortcut-link indicator
                        Rectangle {
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            anchors.margins: 2
                            width: 12
                            height: 12
                            radius: Config.cornerRadius
                            color: Qt.rgba(0, 0, 0, 0.35)

                            Text {
                                anchors.centerIn: parent
                                text: "↗"
                                color: "#FFFFFF"
                                font.family: Theme.fontFamily
                                font.pixelSize: 8
                                font.bold: true
                            }
                        }
                    }
                }
            }

            // Adaptive desktop label directly on the wallpaper (contrasts with pixels behind this folder)
            Item {
                anchors.horizontalCenter: parent.horizontalCenter
                width: parent.width
                readonly property bool smartOn: Config.folderSmartContrast
                readonly property bool showScrim: smartOn && root.adaptiveSplitBg
                height: labelText.implicitHeight + (showScrim ? 4 : 0)

                // Subtle scrim pill ONLY when smart contrast is enabled and label straddles a stark dark/light seam
                Rectangle {
                    visible: parent.showScrim
                    anchors.centerIn: parent
                    width: Math.min(parent.width, labelText.implicitWidth + 10)
                    height: parent.height
                    radius: Config.cornerRadius
                    color: Theme.isDark ? Qt.rgba(0.05, 0.05, 0.08, 0.74) : Qt.rgba(0.97, 0.97, 0.99, 0.82)
                    border.width: 1
                    border.color: Theme.isDark ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(0, 0, 0, 0.14)
                    Behavior on color { ColorAnimation { duration: 180 } }
                }

                Text {
                    id: labelText
                    anchors.centerIn: parent
                    width: parent.width - (parent.showScrim ? 8 : 0)
                    text: root.folderLabel
                    elide: Text.ElideRight
                    horizontalAlignment: Text.AlignHCenter
                    readonly property bool useDarkInk: parent.showScrim ? !Theme.isDark : root.adaptiveLightBg
                    color: parent.smartOn ? (useDarkInk ? "#101016" : "#f8f8fc") : Theme.foreground
                    style: Text.Normal
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    font.bold: true
                    Behavior on color { ColorAnimation { duration: 180 } }
                }
            }
        }
    }

    HoverHandler {
        id: iconHover
        cursorShape: root.dragging ? Qt.ClosedHandCursor : Qt.PointingHandCursor
    }

    // Left-click = open in file manager; drag = reposition; middle-click = Quick Peek; right-click = customize
    MouseArea {
        id: folderMouse
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        property real pressX: 0
        property real pressY: 0
        property real startX: 0
        property real startY: 0
        property bool moved: false
        property bool toggledOnly: false

        onPressed: (mouse) => {
            root.activated();
            toggledOnly = false;
            if (mouse.button === Qt.MiddleButton) {
                root.toggleQuickPeek();
                return;
            }
            if (mouse.button === Qt.RightButton) {
                root.peekOpen = false;
                root.customizerOpen = !root.customizerOpen;
                return;
            }
            if ((mouse.modifiers & Qt.ShiftModifier) || (mouse.modifiers & Qt.ControlModifier)) {
                toggledOnly = true;
                root.selectionToggled(true);
                return;
            }
            root.customizerOpen = false;
            root.peekOpen = false;
            const pt = mapToItem(root.parent, mouse.x, mouse.y);
            pressX = pt.x;
            pressY = pt.y;
            startX = root.x;
            startY = root.y;
            moved = false;
            if (root.selected) root.groupDragStarted();
        }

        onPositionChanged: (mouse) => {
            if (toggledOnly || !(mouse.buttons & Qt.LeftButton)) return;
            const pt = mapToItem(root.parent, mouse.x, mouse.y);
            const dx = pt.x - pressX;
            const dy = pt.y - pressY;
            if (!moved && (Math.abs(dx) > 5 || Math.abs(dy) > 5)) {
                moved = true;
                root.dragging = true;
            }
            if (moved) {
                let tx = startX + dx;
                let ty = startY + dy;
                if (!(mouse.modifiers & Qt.AltModifier) && Config.desktopGridSnap && typeof root.snapCallback === "function") {
                    const snapped = root.snapCallback(root, tx, ty, root.width, root.height);
                    if (snapped) {
                        tx = snapped.x;
                        ty = snapped.y;
                    }
                }
                const c = root.clampPosition(tx, ty, root.width, root.height);
                root.x = c.x;
                root.y = c.y;
                if (root.selected) root.groupDragMoved(root.x - startX, root.y - startY);
            }
        }

        onReleased: (mouse) => {
            if (mouse.button !== Qt.LeftButton || toggledOnly) return;
            if (moved) {
                root.dragging = false;
                root.dragEnded();
                if (root.selected) root.groupDragEnded();
                else root.geometryCommitted(root.x, root.y, root.width, root.height, false);
            } else {
                root.openInFileManager();
            }
        }
    }

    // Inline right-click Folder Customizer popover (Label, 24 Icons + Custom Glyph, 16 Colors + Custom Hex)
    Rectangle {
        id: customizer
        visible: root.customizerOpen
        z: 50
        width: 248
        height: popCol.implicitHeight + 20
        x: (root.x + root.width + width + 16 > root.boundsWidth) ? (-width - 8) : (root.width + 8)
        y: Math.max(-root.y + root.topSafeMargin, Math.min(0, root.boundsHeight - root.y - height - 12))
        radius: Theme.popupRadius
        color: Theme.surface
        border.width: Theme.popupBorderWidth
        border.color: Theme.popupBorderColor

        MouseArea { anchors.fill: parent }

        ColumnLayout {
            id: popCol
            anchors.fill: parent
            anchors.margins: 10
            spacing: 8

            // Header with folder path
            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1
                    Text {
                        Layout.fillWidth: true
                        text: root.folderLabel
                        elide: Text.ElideRight
                        color: Theme.foreground
                        font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true
                    }
                    Text {
                        Layout.fillWidth: true
                        text: Config.tildePath(root.rootPath)
                        elide: Text.ElideMiddle
                        color: Theme.outline
                        font.family: Theme.fontFamily; font.pixelSize: 9
                    }
                }
                Rectangle {
                    visible: !root.isFile
                    width: 22; height: 22; radius: Config.cornerRadius
                    color: peekBtnM.containsMouse ? Theme.alpha(root.accentColor, 0.22) : "transparent"
                    border.width: 1
                    border.color: peekBtnM.containsMouse ? root.accentColor : Theme.outline_variant
                    Text {
                        anchors.centerIn: parent
                        text: "󰈈"
                        color: peekBtnM.containsMouse ? root.accentColor : Theme.on_surface_variant
                        font.family: Theme.fontFamily; font.pixelSize: 12
                    }
                    MouseArea {
                        id: peekBtnM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.toggleQuickPeek()
                    }
                }
                Text {
                    text: "󰅖"
                    color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 12
                    MouseArea { anchors.fill: parent; anchors.margins: -4; cursorShape: Qt.PointingHandCursor; onClicked: root.customizerOpen = false }
                }
            }

            // Custom display label input (renames desktop shortcut only, never disk folder)
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 26
                radius: Config.cornerRadius
                color: Theme.background
                border.width: 1
                border.color: labelIn.activeFocus ? Theme.primary : Theme.outline_variant

                TextInput {
                    id: labelIn
                    anchors.fill: parent
                    anchors.leftMargin: 8; anchors.rightMargin: 8
                    verticalAlignment: TextInput.AlignVCenter
                    clip: true
                    selectByMouse: true
                    text: root.folderLabel
                    color: Theme.foreground
                    selectionColor: Theme.primary
                    selectedTextColor: Theme.on_primary
                    font.family: Theme.fontFamily; font.pixelSize: 11
                    onAccepted: root.applyCustomLabel(text)
                    onEditingFinished: root.applyCustomLabel(text)
                    Keys.onEscapePressed: root.customizerOpen = false
                }
            }

            // 6x4 icon selector grid (24 curated icons)
            GridLayout {
                Layout.fillWidth: true
                columns: 6
                columnSpacing: 4
                rowSpacing: 4

                Repeater {
                    model: Catalog.FOLDER_ICONS
                    delegate: Rectangle {
                        required property var modelData
                        readonly property bool sel: root.folderIcon === modelData.glyph
                        Layout.fillWidth: true
                        Layout.preferredHeight: 28
                        radius: Config.cornerRadius
                        color: sel ? Theme.alpha(root.accentColor, 0.25) : Theme.alpha(Theme.surface_variant, 0.7)
                        border.width: 1
                        border.color: sel ? root.accentColor : Theme.outline_variant

                        Text {
                            anchors.centerIn: parent
                            text: parent.modelData.glyph
                            color: parent.sel ? root.accentColor : Theme.foreground
                            font.family: Theme.fontFamily; font.pixelSize: 14
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Config.updateDesktopFolder(root.folderId, { icon: parent.modelData.glyph })
                        }
                    }
                }
            }

            // Custom icon glyph / emoji input
            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 24
                    radius: Config.cornerRadius
                    color: Theme.background
                    border.width: 1
                    border.color: glyphIn.activeFocus ? Theme.primary : Theme.outline_variant

                    TextInput {
                        id: glyphIn
                        anchors.fill: parent
                        anchors.leftMargin: 7; anchors.rightMargin: 7
                        verticalAlignment: TextInput.AlignVCenter
                        clip: true
                        color: Theme.foreground
                        font.family: Theme.fontFamily; font.pixelSize: 10
                        onAccepted: {
                            if (root.applyCustomGlyph(text)) text = "";
                        }
                        Text {
                            visible: !glyphIn.text
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Custom icon / emoji…"
                            color: Theme.outline; font.family: Theme.fontFamily; font.pixelSize: 10
                        }
                    }
                }

                Rectangle {
                    Layout.preferredWidth: 42
                    Layout.preferredHeight: 24
                    radius: Config.cornerRadius
                    color: setGMouse.containsMouse ? Theme.primary : Theme.surface_variant
                    border.width: 1; border.color: Theme.outline_variant
                    Text {
                        anchors.centerIn: parent; text: "Set"
                        color: setGMouse.containsMouse ? Theme.on_primary : Theme.foreground
                        font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true
                    }
                    MouseArea {
                        id: setGMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: { if (root.applyCustomGlyph(glyphIn.text)) glyphIn.text = ""; }
                    }
                }
            }

            // 8x2 Color swatch grid (16 wallpaper-independent colors)
            GridLayout {
                Layout.fillWidth: true
                columns: 8
                columnSpacing: 5
                rowSpacing: 5

                Repeater {
                    model: Catalog.FOLDER_COLORS
                    delegate: Rectangle {
                        required property string modelData
                        readonly property color cVal: Catalog.resolveFolderColor(modelData)
                        readonly property bool sel: Catalog.resolveFolderColor(root.folderColorKey).toLowerCase() === modelData.toLowerCase()
                        Layout.fillWidth: true
                        Layout.preferredHeight: 20
                        radius: Config.cornerRadius
                        color: cVal
                        border.width: sel ? 2 : 1
                        border.color: sel ? Theme.foreground : Theme.outline_variant
                        MouseArea {
                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                const picked = parent.modelData;
                                hexIn.text = picked;
                                Config.updateDesktopFolder(root.folderId, { colorKey: picked });
                            }
                        }
                    }
                }
            }

            // Custom #RRGGBB hex color input with live swatch preview
            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Rectangle {
                    Layout.preferredWidth: 24
                    Layout.preferredHeight: 24
                    radius: Config.cornerRadius
                    color: root.accentColor
                    border.width: 1
                    border.color: Theme.outline_variant
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 24
                    radius: Config.cornerRadius
                    color: Theme.background
                    border.width: 1
                    border.color: hexIn.activeFocus ? Theme.primary : Theme.outline_variant

                    TextInput {
                        id: hexIn
                        anchors.fill: parent
                        anchors.leftMargin: 7; anchors.rightMargin: 7
                        verticalAlignment: TextInput.AlignVCenter
                        clip: true
                        text: root.folderColorKey
                        color: Theme.foreground
                        font.family: Theme.fontFamily; font.pixelSize: 10
                        onAccepted: root.applyHexColor(text)
                        Text {
                            visible: !hexIn.text
                            anchors.verticalCenter: parent.verticalCenter
                            text: "#4A90E2"
                            color: Theme.outline; font.family: Theme.fontFamily; font.pixelSize: 10
                        }
                    }
                }

                Rectangle {
                    Layout.preferredWidth: 42
                    Layout.preferredHeight: 24
                    radius: Config.cornerRadius
                    color: setCMouse.containsMouse ? Theme.primary : Theme.surface_variant
                    border.width: 1; border.color: Theme.outline_variant
                    Text {
                        anchors.centerIn: parent; text: "Apply"
                        color: setCMouse.containsMouse ? Theme.on_primary : Theme.foreground
                        font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true
                    }
                    MouseArea {
                        id: setCMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: root.applyHexColor(hexIn.text)
                    }
                }
            }

            Rectangle { Layout.fillWidth: true; height: 1; color: Theme.outline_variant }

            // Footer actions: Open | Hide | Remove Reference (never deletes disk folder)
            RowLayout {
                Layout.fillWidth: true
                spacing: 5
                Rectangle {
                    Layout.fillWidth: true; Layout.preferredHeight: 24; radius: Config.cornerRadius
                    color: opM.containsMouse ? Theme.alpha(Theme.primary, 0.2) : Theme.surface_variant
                    Text { anchors.centerIn: parent; text: "󰏌 Open"; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10 }
                    MouseArea {
                        id: opM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: { root.customizerOpen = false; root.openInFileManager(); }
                    }
                }
                Rectangle {
                    Layout.fillWidth: true; Layout.preferredHeight: 24; radius: Config.cornerRadius
                    color: hdM.containsMouse ? Theme.surface_variant : "transparent"
                    border.width: 1; border.color: Theme.outline_variant
                    Text { anchors.centerIn: parent; text: "󰈉 Hide"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 10 }
                    MouseArea {
                        id: hdM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: { root.customizerOpen = false; root.closeRequested(); }
                    }
                }
                Rectangle {
                    Layout.fillWidth: true; Layout.preferredHeight: 24; radius: Config.cornerRadius
                    color: rmM.containsMouse ? Theme.alpha(Theme.error, 0.25) : Theme.surface_variant
                    Text { anchors.centerIn: parent; text: "󰆴 Unpin"; color: rmM.containsMouse ? Theme.error : Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10 }
                    MouseArea {
                        id: rmM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: { root.customizerOpen = false; root.removeRequested(); }
                    }
                }
            }
        }
    }

    // Inline Quick-Peek Popover (Middle-click or Customizer Peek button)
    Rectangle {
        id: peekPop
        visible: root.peekOpen
        z: 55
        width: 276
        height: peekCol.implicitHeight + 20
        x: (root.x + root.width + width + 16 > root.boundsWidth) ? (-width - 8) : (root.width + 8)
        y: Math.max(-root.y + root.topSafeMargin, Math.min(0, root.boundsHeight - root.y - height - 12))
        radius: Theme.popupRadius
        color: Theme.surface
        border.width: Theme.popupBorderWidth
        border.color: Theme.popupBorderColor

        MouseArea { anchors.fill: parent }

        ColumnLayout {
            id: peekCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 10
            spacing: 8

            // Header: folder icon + label + item count + close
            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Text {
                    text: root.folderIcon
                    color: root.accentColor
                    font.family: Theme.fontFamily
                    font.pixelSize: 14
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0
                    Text {
                        Layout.fillWidth: true
                        text: root.folderLabel
                        elide: Text.ElideRight
                        color: Theme.foreground
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        font.bold: true
                    }
                    Text {
                        Layout.fillWidth: true
                        text: root.peekLoading ? "Scanning…"
                            : (root.peekTotalCount === 0 ? "Empty folder" : (root.peekTotalCount + " item" + (root.peekTotalCount === 1 ? "" : "s") + " · recent"))
                        color: Theme.outline
                        font.family: Theme.fontFamily
                        font.pixelSize: 9
                    }
                }
                Rectangle {
                    width: 22; height: 22; radius: Config.cornerRadius
                    color: peekRefM.containsMouse ? Theme.surface_variant : "transparent"
                    Text { anchors.centerIn: parent; text: "󰑐"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 12 }
                    MouseArea { id: peekRefM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.refreshQuickPeek() }
                }
                Rectangle {
                    width: 22; height: 22; radius: Config.cornerRadius
                    color: peekCloseM.containsMouse ? Theme.surface_variant : "transparent"
                    Text { anchors.centerIn: parent; text: "󰅖"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 11 }
                    MouseArea { id: peekCloseM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.peekOpen = false }
                }
            }

            Rectangle { Layout.fillWidth: true; height: 1; color: Theme.outline_variant }

            // Empty state
            Text {
                visible: !root.peekLoading && root.peekEntries.length === 0
                Layout.fillWidth: true
                Layout.topMargin: 8
                Layout.bottomMargin: 8
                horizontalAlignment: Text.AlignHCenter
                text: "No visible files in this folder"
                color: Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: 10
            }

            // Recent entries list (up to 8)
            ColumnLayout {
                visible: root.peekEntries.length > 0
                Layout.fillWidth: true
                spacing: 3

                Repeater {
                    model: root.peekEntries
                    delegate: Rectangle {
                        id: pRow
                        required property var modelData
                        Layout.fillWidth: true
                        Layout.preferredHeight: 30
                        radius: Config.cornerRadius
                        color: pRowM.containsMouse ? Theme.alpha(root.accentColor, 0.14) : "transparent"

                        MouseArea {
                            id: pRowM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.openPeekEntry(pRow.modelData)
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 6
                            anchors.rightMargin: 4
                            spacing: 7

                            Text {
                                text: root.peekGlyph(pRow.modelData)
                                color: pRow.modelData.isDir ? root.accentColor : Theme.on_surface_variant
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 0
                                Text {
                                    Layout.fillWidth: true
                                    text: pRow.modelData.name
                                    elide: Text.ElideMiddle
                                    color: Theme.foreground
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 10
                                    font.bold: pRow.modelData.isDir
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: pRow.modelData.meta
                                    elide: Text.ElideRight
                                    color: Theme.outline
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 8
                                }
                            }

                            // 1-click Copy Path button
                            Rectangle {
                                width: 22
                                height: 22
                                radius: Config.cornerRadius
                                color: cpPathM.containsMouse ? Theme.surface_variant : "transparent"
                                Text {
                                    anchors.centerIn: parent
                                    text: "󰆏"
                                    color: cpPathM.containsMouse ? Theme.primary : Theme.outline
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                }
                                MouseArea {
                                    id: cpPathM
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.copyPeekPath(pRow.modelData)
                                }
                            }
                        }
                    }
                }
            }

            Rectangle { Layout.fillWidth: true; height: 1; color: Theme.outline_variant }

            // Footer: Open in Files | Copy Folder Path
            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 24
                    radius: Config.cornerRadius
                    color: peekOpenM.containsMouse ? Theme.alpha(root.accentColor, 0.22) : Theme.surface_variant
                    Text {
                        anchors.centerIn: parent
                        text: "󰏌 Open in Files"
                        color: Theme.foreground
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        font.bold: true
                    }
                    MouseArea {
                        id: peekOpenM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: { root.peekOpen = false; root.openInFileManager(); }
                    }
                }

                Rectangle {
                    Layout.preferredWidth: 74
                    Layout.preferredHeight: 24
                    radius: Config.cornerRadius
                    color: peekCopyM.containsMouse ? Theme.surface_variant : "transparent"
                    border.width: 1
                    border.color: Theme.outline_variant
                    Text {
                        anchors.centerIn: parent
                        text: "󰆏 Path"
                        color: Theme.on_surface_variant
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                    }
                    MouseArea {
                        id: peekCopyM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.copyPeekPath({ path: Config.expandHome(root.rootPath), name: root.folderLabel })
                    }
                }
            }
        }
    }
}
