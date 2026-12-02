import QtQuick
import QtQuick.Layouts
import ".."

// Reusable size-aware, draggable, expandable, and resizable desktop widget frame.
Rectangle {
    id: frame

    property string widgetId: ""
    property string title: "WIDGET"
    property string icon: "󰕮"
    property bool expanded: false

    property int minWidth: 215
    property int minHeight: 112
    property int maxWidth: 820
    property int maxHeight: 720
    property int compactWidth: 215
    property int compactHeight: 112
    property int expandedWidth: 380
    property int expandedHeight: 280
    // Universal minimal & expanded dimensions shared by all widgets for a consistent grid & stacking
    // (minimal matches Time & Schedule / ClockWidget: 215x112)
    readonly property int generalMinWidth: 215
    readonly property int generalMinHeight: 112
    readonly property int generalExpandedWidth: 380
    readonly property int generalExpandedHeight: 280

    property real boundsWidth: parent ? parent.width : 1920
    property real boundsHeight: parent ? parent.height : 1080
    property int edgeMargin: 12
    property int topSafeMargin: Config.barHeight + Config.barMargin + Theme.popupGapTop

    property bool dragging: false
    property bool resizing: false
    property bool selected: false
    property bool hovered: hoverTracker.hovered
    property bool wantsKeyboardFocus: false
    property var snapCallback: null

    // Hydration state for smart stack auto-ordering
    property bool isAsyncWidget: false
    property bool hasData: true

    // Stack state (managed by Desktop.qml)
    property string stackId: ""
    property int stackCount: 0
    property int stackIndex: 0
    property var stackMemberNames: []
    property bool isStackTop: true
    property bool stackPeeking: false
    property bool stackDropTarget: false

    function releaseFocus() {}

    // Size-awareness properties exposed to child widgets
    readonly property int contentWidth: bodyContainer.width
    readonly property int contentHeight: bodyContainer.height
    readonly property bool isCompact: width < 268 || height < 152
    readonly property bool isWide: width >= 330
    readonly property bool isTall: height >= 225
    readonly property string sizeClass: (width >= 380 && height >= 260) ? "large" : ((width >= 310 || height >= 210) ? "medium" : "compact")

    default property alias content: bodyContainer.data
    property alias headerActions: extraHeaderSlot.data

    signal geometryCommitted(real gx, real gy, real gw, real gh, bool gExpanded)
    signal closeRequested()
    signal activated()
    signal selectionToggled(bool additive)
    signal groupDragStarted()
    signal groupDragMoved(real dx, real dy)
    signal groupDragEnded()
    signal singleDragMoved(real gx, real gy, real gw, real gh)
    signal stackShuffleRequested(int delta)
    signal stackSelectRequested(int index)
    signal stackUnstackRequested()
    signal dragEnded()

    visible: frame.isStackTop || frame.stackPeeking
    enabled: frame.isStackTop
    opacity: frame.isStackTop ? 1.0 : 0.0
    radius: Theme.popupRadius
    color: Theme.alpha(Theme.surface, hovered || dragging || resizing || selected || stackDropTarget ? 0.93 : 0.86)
    border.width: (selected || stackDropTarget) ? 2 : 1
    border.color: (dragging || resizing || selected || stackDropTarget)
        ? Theme.primary
        : (hovered ? Theme.alpha(Theme.outline, 0.9) : Theme.outline_variant)
    clip: true

    Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
    Behavior on border.color { ColorAnimation { duration: 120 } }
    Behavior on color { ColorAnimation { duration: 120 } }
    Behavior on width {
        enabled: !frame.resizing
        NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
    }
    Behavior on height {
        enabled: !frame.resizing
        NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
    }

    function clampPosition(nx, ny, nw, nh) {
        const bw = Math.max(400, frame.boundsWidth || 1920);
        const bh = Math.max(300, frame.boundsHeight || 1080);
        const cx = Math.max(frame.edgeMargin, Math.min(nx, bw - nw - frame.edgeMargin));
        const cy = Math.max(frame.topSafeMargin, Math.min(ny, bh - nh - frame.edgeMargin));
        return { x: Math.round(cx), y: Math.round(cy) };
    }

    function toggleExpanded() {
        frame.activated();
        const nextExpanded = !frame.expanded;
        const targetW = nextExpanded ? Math.max(frame.expandedWidth, frame.minWidth) : Math.max(frame.compactWidth, frame.minWidth);
        const targetH = nextExpanded ? Math.max(frame.expandedHeight, frame.minHeight) : Math.max(frame.compactHeight, frame.minHeight);
        const clamped = clampPosition(frame.x, frame.y, targetW, targetH);
        frame.expanded = nextExpanded;
        frame.x = clamped.x;
        frame.y = clamped.y;
        frame.width = targetW;
        frame.height = targetH;
        frame.geometryCommitted(clamped.x, clamped.y, targetW, targetH, nextExpanded);
    }

    HoverHandler {
        id: hoverTracker
    }

    function applyDraggedPosition(nx, ny, disableSnap) {
        let tx = nx;
        let ty = ny;
        if (!disableSnap && Config.desktopGridSnap && typeof frame.snapCallback === "function") {
            const snapped = frame.snapCallback(frame, tx, ty, frame.width, frame.height);
            if (snapped) {
                tx = snapped.x;
                ty = snapped.y;
            }
        }
        const c = frame.clampPosition(tx, ty, frame.width, frame.height);
        frame.x = c.x;
        frame.y = c.y;
    }

    // Background drag handler (low z so interactive children receive clicks normally)
    MouseArea {
        id: bgDragArea
        anchors.fill: parent
        z: 0
        acceptedButtons: Qt.LeftButton
        cursorShape: frame.dragging ? Qt.ClosedHandCursor : Qt.ArrowCursor
        property real pressX: 0
        property real pressY: 0
        property real startX: 0
        property real startY: 0
        property bool moved: false
        onPressed: (mouse) => {
            frame.activated();
            if ((mouse.modifiers & Qt.ShiftModifier) || (mouse.modifiers & Qt.ControlModifier)) {
                frame.selectionToggled(true);
                return;
            }
            frame.dragging = true;
            moved = false;
            const pt = mapToItem(frame.parent, mouse.x, mouse.y);
            pressX = pt.x;
            pressY = pt.y;
            startX = frame.x;
            startY = frame.y;
            if (frame.selected) frame.groupDragStarted();
        }
        onPositionChanged: (mouse) => {
            if (!frame.dragging || !(mouse.buttons & Qt.LeftButton)) return;
            const pt = mapToItem(frame.parent, mouse.x, mouse.y);
            const dx = pt.x - pressX;
            const dy = pt.y - pressY;
            if (Math.abs(dx) > 2 || Math.abs(dy) > 2) moved = true;
            const prevX = frame.x;
            const prevY = frame.y;
            frame.applyDraggedPosition(startX + dx, startY + dy, (mouse.modifiers & Qt.AltModifier));
            if (frame.selected) frame.groupDragMoved(frame.x - startX, frame.y - startY);
            else if (moved) frame.singleDragMoved(frame.x, frame.y, frame.width, frame.height);
        }
        onReleased: {
            if (!frame.dragging) return;
            frame.dragging = false;
            frame.dragEnded();
            if (frame.selected && moved) {
                frame.groupDragEnded();
            } else {
                const c = frame.clampPosition(frame.x, frame.y, frame.width, frame.height);
                frame.x = c.x;
                frame.y = c.y;
                frame.geometryCommitted(c.x, c.y, frame.width, frame.height, frame.expanded);
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0
        z: 1

        // Compact draggable header bar
        Rectangle {
            id: headerBar
            Layout.fillWidth: true
            Layout.preferredHeight: 28
            color: frame.hovered || frame.dragging ? Theme.alpha(Theme.surface_variant, 0.72) : "transparent"

            Behavior on color { ColorAnimation { duration: 120 } }

            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton
                cursorShape: frame.dragging ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                property real pressX: 0
                property real pressY: 0
                property real startX: 0
                property real startY: 0
                property bool moved: false
                onPressed: (mouse) => {
                    frame.activated();
                    if ((mouse.modifiers & Qt.ShiftModifier) || (mouse.modifiers & Qt.ControlModifier)) {
                        frame.selectionToggled(true);
                        return;
                    }
                    frame.dragging = true;
                    moved = false;
                    const pt = mapToItem(frame.parent, mouse.x, mouse.y);
                    pressX = pt.x;
                    pressY = pt.y;
                    startX = frame.x;
                    startY = frame.y;
                    if (frame.selected) frame.groupDragStarted();
                }
                onPositionChanged: (mouse) => {
                    if (!frame.dragging || !(mouse.buttons & Qt.LeftButton)) return;
                    const pt = mapToItem(frame.parent, mouse.x, mouse.y);
                    const dx = pt.x - pressX;
                    const dy = pt.y - pressY;
                    if (Math.abs(dx) > 2 || Math.abs(dy) > 2) moved = true;
                    frame.applyDraggedPosition(startX + dx, startY + dy, (mouse.modifiers & Qt.AltModifier));
                    if (frame.selected) frame.groupDragMoved(frame.x - startX, frame.y - startY);
                    else if (moved) frame.singleDragMoved(frame.x, frame.y, frame.width, frame.height);
                }
                onDoubleClicked: frame.toggleExpanded()
                onReleased: {
                    if (!frame.dragging) return;
                    frame.dragging = false;
                    frame.dragEnded();
                    if (frame.selected && moved) {
                        frame.groupDragEnded();
                    } else {
                        const c = frame.clampPosition(frame.x, frame.y, frame.width, frame.height);
                        frame.x = c.x;
                        frame.y = c.y;
                        frame.geometryCommitted(c.x, c.y, frame.width, frame.height, frame.expanded);
                    }
                }
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 6
                spacing: 6

                Text {
                    text: frame.icon
                    color: Theme.primary
                    font.family: Theme.fontFamily
                    font.pixelSize: 13
                }

                Text {
                    Layout.fillWidth: true
                    text: frame.title
                    elide: Text.ElideRight
                    color: Theme.on_surface_variant
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    font.bold: true
                    font.letterSpacing: 0.7
                }

                Row {
                    id: extraHeaderSlot
                    spacing: 2
                    visible: children.length > 0
                }

                // Stack indicator dot pill (click dot to jump, click pill / scroll to shuffle, right-click to unstack)
                Rectangle {
                    id: stackPill
                    visible: frame.stackCount > 1
                    Layout.preferredWidth: stackDotsRow.implicitWidth + 10
                    Layout.preferredHeight: 18
                    radius: 9
                    color: stackPillHover.hovered ? Theme.alpha(Theme.primary, 0.22) : Theme.alpha(Theme.surface_variant, 0.72)
                    border.width: 1
                    border.color: stackPillHover.hovered ? Theme.primary : Theme.alpha(Theme.outline, 0.45)

                    HoverHandler {
                        id: stackPillHover
                        cursorShape: Qt.PointingHandCursor
                    }

                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        onClicked: (mouse) => {
                            if (mouse.button === Qt.RightButton) frame.stackUnstackRequested();
                            else frame.stackShuffleRequested(1);
                        }
                        onWheel: (wheel) => {
                            frame.stackShuffleRequested(wheel.angleDelta.y < 0 ? 1 : -1);
                        }
                    }

                    Row {
                        id: stackDotsRow
                        anchors.centerIn: parent
                        spacing: 3
                        z: 2

                        Repeater {
                            model: Math.min(8, Math.max(0, frame.stackCount))
                            delegate: Item {
                                id: dotSlot
                                required property int index
                                readonly property bool isCur: index === frame.stackIndex
                                width: isCur ? 11 : 7
                                height: 14
                                anchors.verticalCenter: parent.verticalCenter

                                Rectangle {
                                    anchors.centerIn: parent
                                    width: dotSlot.isCur ? 9 : 5
                                    height: 5
                                    radius: 2.5
                                    color: dotSlot.isCur ? Theme.primary : Theme.alpha(Theme.on_surface_variant, 0.55)
                                    Behavior on width { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                                    Behavior on color { ColorAnimation { duration: 140 } }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: (mouse) => {
                                        if (mouse.button === Qt.RightButton) frame.stackUnstackRequested();
                                        else if (dotSlot.isCur) frame.stackShuffleRequested(1);
                                        else frame.stackSelectRequested(dotSlot.index);
                                    }
                                    onWheel: (wheel) => {
                                        frame.stackShuffleRequested(wheel.angleDelta.y < 0 ? 1 : -1);
                                    }
                                }
                            }
                        }
                    }
                }

                // Expand / collapse toggle
                Rectangle {
                    width: 20
                    height: 20
                    radius: Config.cornerRadius
                    opacity: frame.hovered || frame.expanded ? 1.0 : 0.45
                    color: expandMouse.containsMouse ? Theme.alpha(Theme.primary, 0.22) : "transparent"

                    Behavior on opacity { NumberAnimation { duration: 120 } }

                    Text {
                        anchors.centerIn: parent
                        text: frame.expanded ? "󰊔" : "󰊓"
                        color: expandMouse.containsMouse ? Theme.primary : Theme.on_surface_variant
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                    }

                    MouseArea {
                        id: expandMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: frame.toggleExpanded()
                    }
                }

                // Hide widget button
                Rectangle {
                    width: 20
                    height: 20
                    radius: Config.cornerRadius
                    opacity: frame.hovered ? 0.95 : 0.0
                    visible: opacity > 0.02
                    color: closeMouse.containsMouse ? Theme.alpha(Theme.error, 0.22) : "transparent"

                    Behavior on opacity { NumberAnimation { duration: 120 } }

                    Text {
                        anchors.centerIn: parent
                        text: "󰅖"
                        color: closeMouse.containsMouse ? Theme.error : Theme.on_surface_variant
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                    }

                    MouseArea {
                        id: closeMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: frame.closeRequested()
                    }
                }
            }
        }

        // Subtle separator line
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: Theme.alpha(Theme.outline_variant, 0.7)
        }

        // Child widget content host
        Item {
            id: bodyContainer
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
        }
    }

    // Bottom-right interactive resize handle
    Item {
        id: resizeHandle
        width: 18
        height: 18
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        z: 5

        Canvas {
            id: gripCanvas
            anchors.fill: parent
            opacity: (frame.hovered || frame.resizing) ? 0.9 : 0.25
            Behavior on opacity { NumberAnimation { duration: 120 } }
            onPaint: {
                const ctx = getContext("2d");
                ctx.reset();
                ctx.strokeStyle = frame.resizing ? String(Theme.primary) : String(Theme.outline);
                ctx.lineWidth = 1.4;
                ctx.beginPath();
                ctx.moveTo(width - 4, height - 10);
                ctx.lineTo(width - 10, height - 4);
                ctx.moveTo(width - 4, height - 6);
                ctx.lineTo(width - 6, height - 4);
                ctx.stroke();
            }
            Connections {
                target: frame
                function onResizingChanged() { gripCanvas.requestPaint(); }
            }
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.SizeFDiagCursor
            property real startGlobalX: 0
            property real startGlobalY: 0
            property real startW: 0
            property real startH: 0

            onPressed: (mouse) => {
                frame.activated();
                frame.resizing = true;
                const pt = mapToItem(frame.parent, mouse.x, mouse.y);
                startGlobalX = pt.x;
                startGlobalY = pt.y;
                startW = frame.width;
                startH = frame.height;
            }
            onPositionChanged: (mouse) => {
                if (!frame.resizing) return;
                const pt = mapToItem(frame.parent, mouse.x, mouse.y);
                const dx = pt.x - startGlobalX;
                const dy = pt.y - startGlobalY;
                const effMinW = Math.max(180, frame.minWidth);
                const effMinH = Math.max(104, frame.minHeight);
                const effMaxW = Math.max(frame.maxWidth, frame.expandedWidth);
                const effMaxH = Math.max(frame.maxHeight, frame.expandedHeight);
                const maxAllowedW = Math.min(effMaxW, Math.max(effMinW, frame.boundsWidth - frame.x - frame.edgeMargin));
                const maxAllowedH = Math.min(effMaxH, Math.max(effMinH, frame.boundsHeight - frame.y - frame.edgeMargin));
                frame.width = Math.round(Math.max(effMinW, Math.min(maxAllowedW, startW + dx)));
                frame.height = Math.round(Math.max(effMinH, Math.min(maxAllowedH, startH + dy)));
            }
            onReleased: {
                frame.resizing = false;
                const isNowExpanded = (frame.width >= frame.expandedWidth - 28 || frame.height >= frame.expandedHeight - 36);
                frame.expanded = isNowExpanded;
                frame.geometryCommitted(frame.x, frame.y, frame.width, frame.height, frame.expanded);
            }
        }
    }

    // Hover tooltip banner showing stacked member names when hovering the stack dot pill
    Rectangle {
        visible: frame.stackCount > 1 && stackPillHover.hovered && frame.stackMemberNames.length > 0
        z: 25
        anchors.top: parent.top
        anchors.topMargin: 30
        anchors.right: parent.right
        anchors.rightMargin: 8
        width: Math.min(parent.width - 16, stackTipLbl.implicitWidth + 14)
        height: stackTipLbl.implicitHeight + 8
        radius: Config.cornerRadius
        color: Theme.alpha(Theme.surface, 0.97)
        border.width: 1
        border.color: Theme.alpha(Theme.primary, 0.55)

        Text {
            id: stackTipLbl
            anchors.centerIn: parent
            width: Math.min(frame.width - 30, implicitWidth)
            elide: Text.ElideRight
            text: {
                const parts = [];
                for (let i = 0; i < frame.stackMemberNames.length; i++) {
                    parts.push((i === frame.stackIndex ? "● " : "") + frame.stackMemberNames[i]);
                }
                return parts.join(" · ") + "  (R-click unstack)";
            }
            color: Theme.foreground
            font.family: Theme.fontFamily
            font.pixelSize: 9
        }
    }

    // Visual overlay shown while another widget is dragged over this one to stack
    Rectangle {
        visible: frame.stackDropTarget
        anchors.fill: parent
        z: 30
        radius: frame.radius
        color: Theme.alpha(Theme.primary, 0.18)

        Rectangle {
            anchors.centerIn: parent
            width: dropStackRow.implicitWidth + 18
            height: 28
            radius: Config.cornerRadius
            color: Theme.alpha(Theme.surface, 0.96)
            border.width: 1
            border.color: Theme.primary

            Row {
                id: dropStackRow
                anchors.centerIn: parent
                spacing: 6
                Text { text: "󰓩"; color: Theme.primary; font.family: Theme.fontFamily; font.pixelSize: 13 }
                Text { text: "Drop to stack"; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true }
            }
        }
    }
}
