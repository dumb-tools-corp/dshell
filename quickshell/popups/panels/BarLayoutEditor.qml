import QtQuick
import QtQuick.Layouts
import Quickshell
import "../.."
import ".."

// Structured single-region drag-and-drop BAR ELEMENTS editor:
//   1. BAR ELEMENTS header + Reset button
//   2. Separate full-width segmented region switcher (Left | Center | Right)
//   3. Auto-expanding active region dropzone with M3 expressive closable chips (×)
//      and live vertical insertion cursor for intra-zone drag-to-reorder
//   4. ELEMENTS pool with unused modules + repeatable `+ Separator |` chip
Item {
    id: root

    property bool showHeader: true
    property string activeZone: "right" // "left" | "center" | "right"

    implicitWidth: mainCol.implicitWidth
    implicitHeight: mainCol.implicitHeight
    Layout.fillWidth: true
    Layout.preferredHeight: mainCol.implicitHeight

    readonly property var leftIds: (Config.bar && Array.isArray(Config.bar.left)) ? Config.bar.left : []
    readonly property var centerIds: (Config.bar && Array.isArray(Config.bar.center)) ? Config.bar.center : []
    readonly property var rightIds: (Config.bar && Array.isArray(Config.bar.right)) ? Config.bar.right : []

    readonly property var activeItems: activeZone === "left"
        ? leftIds
        : (activeZone === "center" ? centerIds : rightIds)

    readonly property var availableModules: {
        const _b = Config.bar;
        return Config.barAvailableModules();
    }

    // ---- Drag-and-Drop State ----
    property bool dragging: false
    property string dragSource: ""     // "active" | "pool"
    property string dragId: ""
    property int dragFromIdx: -1
    property real ghostX: 0
    property real ghostY: 0
    property real grabOffX: 0
    property real grabOffY: 0
    property bool overDropzone: false
    property int insertIndex: -1
    property real cursorX: 0
    property real cursorY: 0
    property real cursorH: 26
    property string hoverTabZone: ""

    function zoneCount(z) {
        if (z === "left") return leftIds.length;
        if (z === "center") return centerIds.length;
        return rightIds.length;
    }

    function zoneName(z) {
        if (z === "left") return "Left";
        if (z === "center") return "Center";
        return "Right";
    }

    function chipDisplayText(id) {
        if (id === "sep") return "|";
        return Config.barMeta(id).shortLabel;
    }

    function startDrag(source, id, fromIdx, rx, ry, offX, offY) {
        root.dragSource = source;
        root.dragId = id;
        root.dragFromIdx = fromIdx;
        root.grabOffX = offX;
        root.grabOffY = offY;
        root.dragging = true;
        updateDragAt(rx, ry);
    }

    function updateDragAt(rx, ry) {
        if (!root.dragging) return;
        root.ghostX = rx - root.grabOffX;
        root.ghostY = ry - root.grabOffY;

        // 1. Check hover over the segmented region tabs (allows dropping directly into another region)
        const tp = root.mapToItem(tabBar, rx, ry);
        if (tp.x >= 0 && tp.x <= tabBar.width && tp.y >= -4 && tp.y <= tabBar.height + 4) {
            const zones = ["left", "center", "right"];
            const idx = Math.max(0, Math.min(2, Math.floor((tp.x / Math.max(1, tabBar.width)) * 3)));
            root.hoverTabZone = zones[idx];
            root.overDropzone = false;
            root.insertIndex = -1;
            return;
        }
        root.hoverTabZone = "";

        // 2. Check hover inside the active region dropzone
        const dp = root.mapToItem(dropzoneCard, rx, ry);
        if (dp.x >= -10 && dp.x <= dropzoneCard.width + 10 && dp.y >= -10 && dp.y <= dropzoneCard.height + 10) {
            root.overDropzone = true;
            const fp = root.mapToItem(activeFlow, rx, ry);
            const n = activeRepeater.count;
            if (n === 0) {
                root.insertIndex = 0;
                root.cursorX = 0;
                root.cursorY = 0;
                root.cursorH = 26;
                return;
            }

            // Collect valid flow chip items and group into visual rows
            const rows = [];
            for (let i = 0; i < n; i++) {
                const it = activeRepeater.itemAt(i);
                if (!it || it.width <= 0) continue;
                let placed = false;
                for (let r = 0; r < rows.length; r++) {
                    if (Math.abs(it.y - rows[r].y) <= 10) {
                        rows[r].items.push({ idx: i, x: it.x, y: it.y, w: it.width, h: it.height });
                        placed = true;
                        break;
                    }
                }
                if (!placed) {
                    rows.push({
                        y: it.y,
                        cy: it.y + it.height / 2,
                        items: [{ idx: i, x: it.x, y: it.y, w: it.width, h: it.height }]
                    });
                }
            }
            if (rows.length === 0) {
                root.insertIndex = 0;
                root.cursorX = 0;
                root.cursorY = 0;
                root.cursorH = 26;
                return;
            }

            // Pick visually closest row to pointer Y
            let bestRow = rows[0];
            let bestDy = Math.abs(fp.y - bestRow.cy);
            for (let r = 1; r < rows.length; r++) {
                const dy = Math.abs(fp.y - rows[r].cy);
                if (dy < bestDy) {
                    bestDy = dy;
                    bestRow = rows[r];
                }
            }

            // Find horizontal insertion slot inside bestRow
            for (let j = 0; j < bestRow.items.length; j++) {
                const c = bestRow.items[j];
                if (fp.x < c.x + c.w / 2) {
                    root.insertIndex = c.idx;
                    root.cursorX = Math.max(0, c.x - 4);
                    root.cursorY = c.y;
                    root.cursorH = c.h;
                    return;
                }
            }
            const last = bestRow.items[bestRow.items.length - 1];
            root.insertIndex = last.idx + 1;
            root.cursorX = last.x + last.w + 2;
            root.cursorY = last.y;
            root.cursorH = last.h;
            return;
        }

        root.overDropzone = false;
        root.insertIndex = -1;
    }

    function finishDrag() {
        if (!root.dragging) return;
        const src = root.dragSource;
        const id = root.dragId;
        const fromIdx = root.dragFromIdx;
        const over = root.overDropzone;
        const insIdx = root.insertIndex;
        const tabZ = root.hoverTabZone;

        root.dragging = false;
        root.dragSource = "";
        root.dragId = "";
        root.dragFromIdx = -1;
        root.overDropzone = false;
        root.insertIndex = -1;
        root.hoverTabZone = "";

        if (tabZ.length > 0) {
            if (src === "active") {
                if (tabZ !== root.activeZone) {
                    Config.barRemoveAt(root.activeZone, fromIdx);
                    Config.barInsertAt(tabZ, id, -1);
                }
            } else {
                Config.barInsertAt(tabZ, id, -1);
                root.activeZone = tabZ;
            }
            return;
        }

        if (over && insIdx >= 0) {
            if (src === "active") {
                Config.barReorderInZone(root.activeZone, fromIdx, insIdx);
            } else {
                Config.barInsertAt(root.activeZone, id, insIdx);
            }
        }
    }

    ColumnLayout {
        id: mainCol
        anchors.left: parent.left
        anchors.right: parent.right
        spacing: 8

        // 1. Header row (BAR ELEMENTS + Reset)
        RowLayout {
            visible: root.showHeader
            Layout.fillWidth: true
            spacing: 6

            SectionLabel {
                Layout.fillWidth: true
                title: "BAR ELEMENTS"
            }

            Rectangle {
                implicitWidth: rstLbl.implicitWidth + 14
                implicitHeight: 22
                Layout.preferredWidth: implicitWidth
                Layout.preferredHeight: 22
                radius: Config.cornerRadius
                color: rstM.containsMouse ? Theme.surface_variant : "transparent"
                border.width: 1
                border.color: Theme.outline_variant

                Text {
                    id: rstLbl
                    anchors.centerIn: parent
                    text: "Reset"
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    color: Theme.on_surface_variant
                }
                MouseArea {
                    id: rstM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Config.resetBarLayout()
                }
            }
        }

        // 2. Full-Width Segmented Region Switcher (completely separate above dropzone)
        Rectangle {
            id: tabBar
            Layout.fillWidth: true
            Layout.preferredHeight: 30
            radius: Config.cornerRadius
            color: Theme.alpha(Theme.surface_variant, 0.45)
            border.width: 1
            border.color: Theme.outline_variant

            RowLayout {
                anchors.fill: parent
                anchors.margins: 3
                spacing: 3

                Repeater {
                    model: [
                        { key: "left",   label: "Left" },
                        { key: "center", label: "Center" },
                        { key: "right",  label: "Right" }
                    ]

                    delegate: Rectangle {
                        id: segTab
                        required property var modelData
                        readonly property string zKey: modelData.key
                        readonly property bool sel: root.activeZone === zKey
                        readonly property bool dragHover: root.dragging && root.hoverTabZone === zKey
                        readonly property int cnt: root.zoneCount(zKey)

                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: Config.cornerRadius
                        color: dragHover
                            ? Theme.alpha(Theme.primary, 0.30)
                            : (sel ? Theme.primary : (segM.containsMouse ? Theme.surface_variant : "transparent"))
                        border.width: (dragHover || sel) ? 1 : 0
                        border.color: Theme.primary

                        Behavior on color { ColorAnimation { duration: 110; easing.type: Easing.OutCubic } }

                        Row {
                            anchors.centerIn: parent
                            spacing: 5

                            Text {
                                text: segTab.modelData.label
                                font.family: Theme.fontFamily
                                font.pixelSize: 10
                                font.bold: segTab.sel || segTab.dragHover
                                color: segTab.sel ? Theme.on_primary : Theme.foreground
                                anchors.verticalCenter: parent.verticalCenter
                            }
                            Text {
                                text: String(segTab.cnt)
                                font.family: Theme.fontFamily
                                font.pixelSize: 9
                                font.bold: true
                                color: segTab.sel ? Theme.alpha(Theme.on_primary, 0.85) : Theme.outline
                                anchors.verticalCenter: parent.verticalCenter
                            }
                        }

                        MouseArea {
                            id: segM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.activeZone = segTab.zKey
                        }
                    }
                }
            }
        }

        // 3. Auto-Expanding Active Region Dropzone
        Rectangle {
            id: dropzoneCard
            Layout.fillWidth: true
            implicitHeight: Math.max(54, (root.activeItems.length > 0 ? activeFlow.implicitHeight : emptyHint.implicitHeight) + 20)
            Layout.preferredHeight: implicitHeight
            radius: Config.cornerRadius
            color: (root.dragging && root.overDropzone)
                ? Theme.alpha(Theme.primary, 0.08)
                : Theme.alpha(Theme.background, 0.55)
            border.width: 1
            border.color: (root.dragging && root.overDropzone) ? Theme.primary : Theme.outline_variant

            Behavior on color { ColorAnimation { duration: 110; easing.type: Easing.OutCubic } }
            Behavior on border.color { ColorAnimation { duration: 110; easing.type: Easing.OutCubic } }

            // Empty dropzone hint
            Text {
                id: emptyHint
                visible: root.activeItems.length === 0
                anchors.centerIn: parent
                width: parent.width - 20
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                text: (root.dragging && root.overDropzone)
                    ? ("Drop to place in " + root.zoneName(root.activeZone))
                    : ("No elements in " + root.zoneName(root.activeZone) + " — drag or click from ELEMENTS below")
                font.family: Theme.fontFamily
                font.pixelSize: 10
                color: (root.dragging && root.overDropzone) ? Theme.primary : Theme.outline
            }

            // Flow container for active region chips
            Flow {
                id: activeFlow
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 10
                spacing: 6

                Repeater {
                    id: activeRepeater
                    model: root.activeItems

                    delegate: Rectangle {
                        id: activeChip
                        required property string modelData
                        required property int index
                        readonly property bool isSep: modelData === "sep"
                        readonly property bool beingDragged: root.dragging && root.dragSource === "active" && root.dragFromIdx === index

                        width: chipRow.implicitWidth + 14
                        height: 26
                        radius: Math.max(Config.cornerRadius, 3)
                        opacity: beingDragged ? 0.32 : 1.0
                        color: isSep
                            ? (chipDragM.containsMouse ? Theme.alpha(Theme.secondary, 0.24) : Theme.alpha(Theme.secondary, 0.14))
                            : (chipDragM.containsMouse ? Theme.surface_variant : Theme.alpha(Theme.surface, 0.92))
                        border.width: 1
                        border.color: isSep
                            ? Theme.alpha(Theme.secondary, 0.65)
                            : (chipDragM.containsMouse ? Theme.primary : Theme.outline_variant)

                        Behavior on opacity { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }
                        Behavior on border.color { ColorAnimation { duration: 100; easing.type: Easing.OutCubic } }

                        Row {
                            id: chipRow
                            anchors.centerIn: parent
                            spacing: 6

                            Text {
                                text: root.chipDisplayText(activeChip.modelData)
                                font.family: Theme.fontFamily
                                font.pixelSize: 10
                                font.bold: true
                                color: activeChip.isSep ? Theme.secondary : Theme.foreground
                                anchors.verticalCenter: parent.verticalCenter
                            }

                            // Trailing × dismiss button
                            Rectangle {
                                id: closeBtn
                                width: 15
                                height: 15
                                radius: Math.max(Config.cornerRadius, 2)
                                anchors.verticalCenter: parent.verticalCenter
                                color: closeChipM.containsMouse ? Theme.error : Theme.alpha(Theme.foreground, 0.08)

                                Text {
                                    anchors.centerIn: parent
                                    text: "×"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                    font.bold: true
                                    color: closeChipM.containsMouse ? Theme.on_error : Theme.on_surface_variant
                                }

                                MouseArea {
                                    id: closeChipM
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    preventStealing: true
                                    cursorShape: Qt.PointingHandCursor
                                    z: 4
                                    onClicked: Config.barRemoveAt(root.activeZone, activeChip.index)
                                }
                            }
                        }

                        MouseArea {
                            id: chipDragM
                            anchors.left: parent.left
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            anchors.right: parent.right
                            anchors.rightMargin: 22
                            hoverEnabled: true
                            preventStealing: true
                            cursorShape: root.dragging ? Qt.ClosedHandCursor : Qt.OpenHandCursor

                            property real pressX: 0
                            property real pressY: 0
                            property bool started: false

                            onPressed: (mouse) => {
                                pressX = mouse.x;
                                pressY = mouse.y;
                                started = false;
                            }
                            onPositionChanged: (mouse) => {
                                if (!(mouse.buttons & Qt.LeftButton)) return;
                                const p = activeChip.mapToItem(root, mouse.x, mouse.y);
                                if (!started) {
                                    if (Math.abs(mouse.x - pressX) + Math.abs(mouse.y - pressY) >= 5) {
                                        started = true;
                                        root.startDrag("active", activeChip.modelData, activeChip.index, p.x, p.y, pressX, pressY);
                                    }
                                } else {
                                    root.updateDragAt(p.x, p.y);
                                }
                            }
                            onReleased: {
                                if (started) {
                                    started = false;
                                    root.finishDrag();
                                }
                            }
                            onCanceled: {
                                if (started) {
                                    started = false;
                                    root.finishDrag();
                                }
                            }
                        }
                    }
                }
            }

            // Crisp vertical insertion cursor inside dropzone during drag
            Rectangle {
                id: insertionCursor
                visible: root.dragging && root.overDropzone && root.insertIndex >= 0
                x: activeFlow.x + root.cursorX
                y: activeFlow.y + root.cursorY - 2
                width: 2
                height: root.cursorH + 4
                radius: 1
                color: Theme.primary
                z: 10

                Behavior on x { NumberAnimation { duration: 75; easing.type: Easing.OutCubic } }
                Behavior on y { NumberAnimation { duration: 75; easing.type: Easing.OutCubic } }
            }
        }

        // 4. ELEMENTS Pool (Repeatable `+ Separator |` + Unused Modules)
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 5

            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                Text {
                    text: "ELEMENTS"
                    font.family: Theme.fontFamily
                    font.pixelSize: 9
                    font.bold: true
                    font.letterSpacing: 0.7
                    color: Theme.outline
                }
                Text {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignRight
                    text: "Drag to " + root.zoneName(root.activeZone) + " or click"
                    font.family: Theme.fontFamily
                    font.pixelSize: 9
                    color: Theme.outline
                }
            }

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: poolFlow.implicitHeight + 16
                Layout.preferredHeight: implicitHeight
                radius: Config.cornerRadius
                color: Theme.alpha(Theme.surface_variant, 0.28)
                border.width: 1
                border.color: Theme.outline_variant

                Flow {
                    id: poolFlow
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 8
                    spacing: 6

                    // Repeatable `+ Separator |` chip (always available, can be added multiple times)
                    Rectangle {
                        id: sepPoolChip
                        width: sepRow.implicitWidth + 16
                        height: 26
                        radius: Math.max(Config.cornerRadius, 3)
                        color: sepPoolM.containsMouse ? Theme.alpha(Theme.secondary, 0.24) : Theme.alpha(Theme.secondary, 0.12)
                        border.width: 1
                        border.color: sepPoolM.containsMouse ? Theme.secondary : Theme.alpha(Theme.secondary, 0.55)

                        Behavior on color { ColorAnimation { duration: 100; easing.type: Easing.OutCubic } }

                        Row {
                            id: sepRow
                            anchors.centerIn: parent
                            spacing: 5
                            Text {
                                text: "+"
                                font.family: Theme.fontFamily
                                font.pixelSize: 10
                                font.bold: true
                                color: Theme.secondary
                            }
                            Text {
                                text: "Separator"
                                font.family: Theme.fontFamily
                                font.pixelSize: 10
                                font.bold: true
                                color: Theme.foreground
                            }
                            Text {
                                text: "|"
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                font.bold: true
                                color: Theme.secondary
                            }
                        }

                        MouseArea {
                            id: sepPoolM
                            anchors.fill: parent
                            hoverEnabled: true
                            preventStealing: true
                            cursorShape: root.dragging ? Qt.ClosedHandCursor : Qt.PointingHandCursor

                            property real pressX: 0
                            property real pressY: 0
                            property bool started: false

                            onPressed: (mouse) => {
                                pressX = mouse.x;
                                pressY = mouse.y;
                                started = false;
                            }
                            onPositionChanged: (mouse) => {
                                if (!(mouse.buttons & Qt.LeftButton)) return;
                                const p = sepPoolChip.mapToItem(root, mouse.x, mouse.y);
                                if (!started) {
                                    if (Math.abs(mouse.x - pressX) + Math.abs(mouse.y - pressY) >= 5) {
                                        started = true;
                                        root.startDrag("pool", "sep", -1, p.x, p.y, pressX, pressY);
                                    }
                                } else {
                                    root.updateDragAt(p.x, p.y);
                                }
                            }
                            onReleased: {
                                if (started) {
                                    started = false;
                                    root.finishDrag();
                                } else {
                                    Config.barInsertAt(root.activeZone, "sep", -1);
                                }
                            }
                            onCanceled: {
                                if (started) {
                                    started = false;
                                    root.finishDrag();
                                }
                            }
                        }
                    }

                    // Unused modules in the pool
                    Repeater {
                        model: root.availableModules
                        delegate: Rectangle {
                            id: poolChip
                            required property var modelData
                            width: poolRow.implicitWidth + 16
                            height: 26
                            radius: Math.max(Config.cornerRadius, 3)
                            color: poolM.containsMouse ? Theme.alpha(Theme.primary, 0.18) : Theme.alpha(Theme.surface, 0.85)
                            border.width: 1
                            border.color: poolM.containsMouse ? Theme.primary : Theme.outline_variant

                            Behavior on color { ColorAnimation { duration: 100; easing.type: Easing.OutCubic } }

                            Row {
                                id: poolRow
                                anchors.centerIn: parent
                                spacing: 5
                                Text {
                                    text: "+"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 10
                                    font.bold: true
                                    color: poolM.containsMouse ? Theme.primary : Theme.outline
                                }
                                Text {
                                    text: poolChip.modelData.label
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 10
                                    color: Theme.foreground
                                }
                            }

                            MouseArea {
                                id: poolM
                                anchors.fill: parent
                                hoverEnabled: true
                                preventStealing: true
                                cursorShape: root.dragging ? Qt.ClosedHandCursor : Qt.PointingHandCursor

                                property real pressX: 0
                                property real pressY: 0
                                property bool started: false

                                onPressed: (mouse) => {
                                    pressX = mouse.x;
                                    pressY = mouse.y;
                                    started = false;
                                }
                                onPositionChanged: (mouse) => {
                                    if (!(mouse.buttons & Qt.LeftButton)) return;
                                    const p = poolChip.mapToItem(root, mouse.x, mouse.y);
                                    if (!started) {
                                        if (Math.abs(mouse.x - pressX) + Math.abs(mouse.y - pressY) >= 5) {
                                            started = true;
                                            root.startDrag("pool", poolChip.modelData.id, -1, p.x, p.y, pressX, pressY);
                                        }
                                    } else {
                                        root.updateDragAt(p.x, p.y);
                                    }
                                }
                                onReleased: {
                                    if (started) {
                                        started = false;
                                        root.finishDrag();
                                    } else {
                                        Config.barInsertAt(root.activeZone, poolChip.modelData.id, -1);
                                    }
                                }
                                onCanceled: {
                                    if (started) {
                                        started = false;
                                        root.finishDrag();
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // Floating drag ghost following pointer cleanly above all regions
    Rectangle {
        id: dragGhost
        visible: root.dragging && root.dragId.length > 0
        x: root.ghostX
        y: root.ghostY
        width: ghostTxt.implicitWidth + 20
        height: 26
        radius: Math.max(Config.cornerRadius, 3)
        color: Theme.primary
        border.width: 1
        border.color: Theme.on_primary
        opacity: 0.94
        z: 100

        Text {
            id: ghostTxt
            anchors.centerIn: parent
            text: root.dragId === "sep" ? "Separator |" : Config.barMeta(root.dragId).shortLabel
            font.family: Theme.fontFamily
            font.pixelSize: 10
            font.bold: true
            color: Theme.on_primary
        }
    }
}
