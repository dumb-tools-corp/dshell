import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import ".."

// Windows 11-style Snap Layouts, Directional Split Preview, and Snap Assist overlay
// for Hyprland's `lua:floating` workspace mode.
//
// IPC:
//   quickshell ipc call snap update <json>
//   quickshell ipc call snap assist <json>
//   quickshell ipc call snap hide
Scope {
    id: root

    // "hidden" | "preview" | "assist"
    property string mode: "hidden"
    property string monitorName: ""

    // Preview state (coordinates are monitor-local logical pixels)
    property bool hasPreview: false
    property real px: 0
    property real py: 0
    property real pw: 0
    property real ph: 0
    property string zoneLabel: ""
    property string zoneSublabel: ""
    property string zoneIcon: "󰯌"
    property int autoCommitMs: 0
    property int zoneRevision: 0
    property string _lastZoneSig: ""

    // Complementary split outline (shows the other half of a 2-way split visually)
    property bool hasComp: false
    property real cx: 0
    property real cy: 0
    property real cw: 0
    property real ch: 0

    // Top Snap Layouts Bar state
    property bool showTopBar: false
    property real topBarX: 0
    property real topBarY: 8
    property int hoverLayout: -1
    property int hoverSlot: -1

    // Snap Assist companion window picker state
    property real ax: 0
    property real ay: 0
    property real aw: 0
    property real ah: 0
    // Global screen coords passed back to Hyprland when snapping a chosen window
    property real assistGlobalX: 0
    property real assistGlobalY: 0
    property real assistGlobalW: 0
    property real assistGlobalH: 0
    property var assistWindows: []
    property int assistIndex: 0

    // Exact 6 Windows 11-style layout templates (must stay in sync with floating_layout.lua)
    readonly property var snapLayouts: [
        {
            name: "50 / 50",
            slots: [
                { rx: 0.0,   ry: 0.0, rw: 0.5,   rh: 1.0 },
                { rx: 0.5,   ry: 0.0, rw: 0.5,   rh: 1.0 }
            ]
        },
        {
            name: "67 / 33",
            slots: [
                { rx: 0.0,   ry: 0.0, rw: 0.667, rh: 1.0 },
                { rx: 0.667, ry: 0.0, rw: 0.333, rh: 1.0 }
            ]
        },
        {
            name: "50 / 25+25",
            slots: [
                { rx: 0.0,   ry: 0.0, rw: 0.5,   rh: 1.0 },
                { rx: 0.5,   ry: 0.0, rw: 0.5,   rh: 0.5 },
                { rx: 0.5,   ry: 0.5, rw: 0.5,   rh: 0.5 }
            ]
        },
        {
            name: "3 Cols",
            slots: [
                { rx: 0.0,   ry: 0.0, rw: 0.333, rh: 1.0 },
                { rx: 0.333, ry: 0.0, rw: 0.334, rh: 1.0 },
                { rx: 0.667, ry: 0.0, rw: 0.333, rh: 1.0 }
            ]
        },
        {
            name: "2×2 Grid",
            slots: [
                { rx: 0.0,   ry: 0.0, rw: 0.5,   rh: 0.5 },
                { rx: 0.5,   ry: 0.0, rw: 0.5,   rh: 0.5 },
                { rx: 0.0,   ry: 0.5, rw: 0.5,   rh: 0.5 },
                { rx: 0.5,   ry: 0.5, rw: 0.5,   rh: 0.5 }
            ]
        },
        {
            name: "Top / Bot",
            slots: [
                { rx: 0.0,   ry: 0.0, rw: 1.0,   rh: 0.5 },
                { rx: 0.0,   ry: 0.5, rw: 1.0,   rh: 0.5 }
            ]
        }
    ]

    Timer {
        id: assistTimeout
        interval: 9000
        repeat: false
        onTriggered: {
            if (root.mode === "assist") root.hideAll();
        }
    }

    function hideAll() {
        assistTimeout.stop();
        root.mode = "hidden";
        root.hasPreview = false;
        root.hasComp = false;
        root.showTopBar = false;
        root.hoverLayout = -1;
        root.hoverSlot = -1;
        root.assistWindows = [];
    }

    function applyPreviewPayload(rawJson) {
        try {
            const d = JSON.parse(String(rawJson || "{}"));
            if (!d || d.active === false) {
                hideAll();
                return;
            }
            assistTimeout.stop();
            root.monitorName = String(d.mon || "");
            root.showTopBar = !!d.topBar;
            root.topBarX = Number(d.tbx) || 0;
            root.topBarY = Number(d.tby) || 8;
            root.hoverLayout = (d.hl !== undefined && d.hl !== null) ? Math.round(Number(d.hl)) : -1;
            root.hoverSlot = (d.hs !== undefined && d.hs !== null) ? Math.round(Number(d.hs)) : -1;

            if (d.box && Number(d.box.w) > 0 && Number(d.box.h) > 0) {
                root.px = Number(d.box.x) || 0;
                root.py = Number(d.box.y) || 0;
                root.pw = Number(d.box.w) || 0;
                root.ph = Number(d.box.h) || 0;
                root.hasPreview = true;
            } else {
                root.hasPreview = false;
            }

            if (d.comp && Number(d.comp.w) > 0 && Number(d.comp.h) > 0) {
                root.cx = Number(d.comp.x) || 0;
                root.cy = Number(d.comp.y) || 0;
                root.cw = Number(d.comp.w) || 0;
                root.ch = Number(d.comp.h) || 0;
                root.hasComp = true;
            } else {
                root.hasComp = false;
            }

            root.zoneLabel = String(d.label || "");
            root.zoneSublabel = String(d.sublabel || "");
            root.zoneIcon = String(d.icon || "󰯌");
            root.autoCommitMs = Math.max(0, Math.round(Number(d.autoCommitMs) || 0));
            const nextSig = root.hasPreview
                ? (root.monitorName + "|" + Math.round(root.px) + "," + Math.round(root.py) + "," + Math.round(root.pw) + "," + Math.round(root.ph))
                : "";
            if (nextSig !== root._lastZoneSig) {
                root._lastZoneSig = nextSig;
                root.zoneRevision++;
            }
            root.mode = (root.hasPreview || root.showTopBar) ? "preview" : "hidden";
        } catch (e) {
            hideAll();
        }
    }

    function applyAssistPayload(rawJson) {
        try {
            const d = JSON.parse(String(rawJson || "{}"));
            if (!d || !d.box || !Array.isArray(d.windows) || d.windows.length === 0) {
                hideAll();
                return;
            }
            root.monitorName = String(d.mon || "");
            root.hasPreview = false;
            root.hasComp = false;
            root.showTopBar = false;
            root.ax = Number(d.box.x) || 0;
            root.ay = Number(d.box.y) || 0;
            root.aw = Number(d.box.w) || 0;
            root.ah = Number(d.box.h) || 0;
            root.assistGlobalX = Number(d.gbox ? d.gbox.x : d.box.x) || 0;
            root.assistGlobalY = Number(d.gbox ? d.gbox.y : d.box.y) || 0;
            root.assistGlobalW = Number(d.gbox ? d.gbox.w : d.box.w) || 0;
            root.assistGlobalH = Number(d.gbox ? d.gbox.h : d.box.h) || 0;
            root.assistWindows = d.windows;
            root.assistIndex = 0;
            root.mode = "assist";
            assistTimeout.restart();
        } catch (e) {
            hideAll();
        }
    }

    function snapAssistPick(addr) {
        const cleanAddr = String(addr || "").replace(/[^0-9a-fxA-FX]/g, "");
        if (!cleanAddr) {
            hideAll();
            return;
        }
        const gx = Math.round(root.assistGlobalX);
        const gy = Math.round(root.assistGlobalY);
        const gw = Math.round(root.assistGlobalW);
        const gh = Math.round(root.assistGlobalH);
        const lua = "if hypr_floating_layout and hypr_floating_layout.snap_window_box then "
            + "hypr_floating_layout.snap_window_box('" + cleanAddr + "'," + gx + "," + gy + "," + gw + "," + gh + ",true) end";
        hideAll();
        Quickshell.execDetached(["hyprctl", "eval", lua]);
    }

    IpcHandler {
        target: "snap"
        function update(payload: string): void { root.applyPreviewPayload(payload); }
        function assist(payload: string): void { root.applyAssistPayload(payload); }
        function hide(): void { root.hideAll(); }
    }

    LazyLoader {
        active: root.mode !== "hidden"

        Variants {
            model: Quickshell.screens

            PanelWindow {
                id: win
                required property var modelData
                screen: modelData

                readonly property bool onThisMonitor: root.mode !== "hidden"
                    && (root.monitorName === "" || (win.modelData && win.modelData.name === root.monitorName))

                visible: onThisMonitor
                color: "transparent"
                exclusionMode: ExclusionMode.Ignore
                WlrLayershell.layer: WlrLayer.Overlay
                WlrLayershell.namespace: "quickshell-snap"
                WlrLayershell.keyboardFocus: (root.mode === "assist" && onThisMonitor) ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

                anchors {
                    top: true
                    bottom: true
                    left: true
                    right: true
                }

                // Completely click-through while previewing drag zones; interactive only during Snap Assist.
                mask: Region {
                    item: root.mode === "assist" ? assistFullBackdrop : emptyMask
                }

                Item { id: emptyMask; width: 0; height: 0 }

                // Backdrop for Snap Assist (click outside card, Esc to dismiss, Up/Down/Enter to pick)
                FocusScope {
                    id: assistFullBackdrop
                    anchors.fill: parent
                    visible: root.mode === "assist" && win.onThisMonitor
                    focus: visible
                    Component.onCompleted: if (visible) Qt.callLater(() => forceActiveFocus())
                    onVisibleChanged: if (visible) Qt.callLater(() => forceActiveFocus())

                    Keys.onPressed: (ev) => {
                        const n = root.assistWindows ? root.assistWindows.length : 0;
                        if (ev.key === Qt.Key_Escape) {
                            root.hideAll();
                            ev.accepted = true;
                        } else if (ev.key === Qt.Key_Up) {
                            if (n > 0) root.assistIndex = (root.assistIndex - 1 + n) % n;
                            ev.accepted = true;
                        } else if (ev.key === Qt.Key_Down) {
                            if (n > 0) root.assistIndex = (root.assistIndex + 1) % n;
                            ev.accepted = true;
                        } else if (ev.key === Qt.Key_Return || ev.key === Qt.Key_Enter) {
                            if (n > 0) {
                                const idx = Math.max(0, Math.min(n - 1, root.assistIndex));
                                const w = root.assistWindows[idx];
                                if (w && w.addr) root.snapAssistPick(w.addr);
                            }
                            ev.accepted = true;
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        onClicked: root.hideAll()
                    }
                }

            // 1. Complementary split outline (subtle visual guide showing the 2nd pane of a split)
            Rectangle {
                id: compGhost
                visible: root.mode === "preview" && root.hasComp
                x: root.cx
                y: root.cy
                width: root.cw
                height: root.ch
                radius: Config.cornerRadius
                color: Theme.alpha(Theme.surface, 0.22)
                border.width: 1
                border.color: Theme.alpha(Theme.outline, 0.55)

                Behavior on x { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                Behavior on y { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                Behavior on width { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                Behavior on height { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

                Text {
                    anchors.centerIn: parent
                    text: "Open Split Pane"
                    color: Theme.alpha(Theme.foreground, 0.55)
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    font.bold: true
                }
            }

            // 2. Primary target snap ghost preview
            Rectangle {
                id: previewGhost
                visible: root.mode === "preview" && root.hasPreview
                x: root.px
                y: root.py
                width: root.pw
                height: root.ph
                radius: Config.cornerRadius
                color: Theme.alpha(Theme.primary, 0.17)
                border.width: 2
                border.color: Theme.primary

                Behavior on x { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                Behavior on y { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                Behavior on width { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                Behavior on height { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

                // Center zone label badge
                Rectangle {
                    anchors.centerIn: parent
                    visible: root.zoneLabel.length > 0
                    width: Math.min(parent.width - 24, badgeCol.implicitWidth + 28)
                    height: badgeCol.implicitHeight + 16
                    radius: Config.cornerRadius
                    color: Theme.alpha(Theme.surface, 0.92)
                    border.width: 1
                    border.color: Theme.primary

                    Column {
                        id: badgeCol
                        anchors.centerIn: parent
                        spacing: 2

                        Row {
                            anchors.horizontalCenter: parent.horizontalCenter
                            spacing: 6
                            Text {
                                text: root.zoneIcon
                                color: Theme.primary
                                font.family: Theme.fontFamily
                                font.pixelSize: 14
                                anchors.verticalCenter: parent.verticalCenter
                            }
                            Text {
                                text: root.zoneLabel
                                color: Theme.foreground
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                font.bold: true
                                anchors.verticalCenter: parent.verticalCenter
                            }
                        }

                        Text {
                            visible: root.zoneSublabel.length > 0
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: root.zoneSublabel
                            color: Theme.on_surface_variant
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                        }

                        // Auto-commit dwell progress bar (fills smoothly over autoCommitMs)
                        Rectangle {
                            id: dwellTrack
                            visible: root.autoCommitMs > 0
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: Math.max(110, badgeCol.implicitWidth)
                            height: 3
                            radius: Config.cornerRadius
                            color: Theme.alpha(Theme.outline_variant, 0.45)

                            Rectangle {
                                id: dwellFill
                                anchors.left: parent.left
                                anchors.top: parent.top
                                anchors.bottom: parent.bottom
                                width: 0
                                radius: Config.cornerRadius
                                color: Theme.primary

                                NumberAnimation {
                                    id: dwellAnim
                                    target: dwellFill
                                    property: "width"
                                    from: 0
                                    to: dwellTrack.width
                                    duration: Math.max(200, root.autoCommitMs)
                                    easing.type: Easing.Linear
                                }

                                Connections {
                                    target: root
                                    function onZoneRevisionChanged() {
                                        dwellAnim.stop();
                                        dwellFill.width = 0;
                                        if (root.mode === "preview" && root.hasPreview && root.autoCommitMs > 0) {
                                            dwellAnim.restart();
                                        }
                                    }
                                    function onModeChanged() {
                                        if (root.mode !== "preview") {
                                            dwellAnim.stop();
                                            dwellFill.width = 0;
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // 3. Windows 11-style Top Snap Layouts Bar
            // Geometry contract: width=520, height=68, padding=(12,10), 6 cards of 76x48 with 8px gap.
            Rectangle {
                id: topSnapBar
                visible: root.mode === "preview" && root.showTopBar
                x: root.topBarX
                y: root.topBarY
                width: 520
                height: 68
                radius: Config.cornerRadius
                color: Theme.alpha(Theme.surface, 0.95)
                border.width: 1
                border.color: Theme.outline_variant
                z: 5

                Row {
                    x: 12
                    y: 10
                    spacing: 8

                    Repeater {
                        model: root.snapLayouts
                        delegate: Rectangle {
                            id: layoutCard
                            required property var modelData
                            required property int index
                            readonly property bool cardHovered: root.hoverLayout === index
                            width: 76
                            height: 48
                            radius: Config.cornerRadius
                            color: cardHovered ? Theme.alpha(Theme.primary, 0.10) : Theme.alpha(Theme.surface_variant, 0.55)
                            border.width: 1
                            border.color: cardHovered ? Theme.primary : Theme.outline_variant

                            Repeater {
                                model: layoutCard.modelData.slots
                                delegate: Rectangle {
                                    required property var modelData
                                    required property int index
                                    readonly property bool slotActive: root.hoverLayout === layoutCard.index && root.hoverSlot === index
                                    readonly property real pad: 3
                                    readonly property real innerW: layoutCard.width - pad * 2
                                    readonly property real innerH: layoutCard.height - pad * 2
                                    x: pad + Math.round(modelData.rx * innerW) + 1
                                    y: pad + Math.round(modelData.ry * innerH) + 1
                                    width: Math.max(6, Math.round(modelData.rw * innerW) - 2)
                                    height: Math.max(6, Math.round(modelData.rh * innerH) - 2)
                                    radius: Config.cornerRadius
                                    color: slotActive
                                        ? Theme.primary
                                        : (layoutCard.cardHovered ? Theme.alpha(Theme.foreground, 0.22) : Theme.alpha(Theme.foreground, 0.14))
                                    border.width: 1
                                    border.color: slotActive ? Theme.primary : Theme.alpha(Theme.outline, 0.55)
                                }
                            }
                        }
                    }
                }
            }

            // 4. Windows 11-style Snap Assist Companion Picker (fills complementary split pane)
            Rectangle {
                id: assistCard
                visible: root.mode === "assist" && root.aw > 120 && root.ah > 120
                x: root.ax
                y: root.ay
                width: root.aw
                height: root.ah
                radius: Config.cornerRadius
                color: Theme.alpha(Theme.surface, 0.94)
                border.width: 2
                border.color: Theme.primary
                z: 10
                clip: true

                MouseArea {
                    // Absorb clicks inside the assist card so backdrop doesn't dismiss prematurely
                    anchors.fill: parent
                    onClicked: {}
                }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 14
                    spacing: 10

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Text {
                            text: "󰯌"
                            color: Theme.primary
                            font.family: Theme.fontFamily
                            font.pixelSize: 15
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1
                            Text {
                                text: "Snap Assist"
                                color: Theme.foreground
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                                font.bold: true
                            }
                            Text {
                                text: "Pick a window to tile into this split · Esc to cancel"
                                color: Theme.on_surface_variant
                                font.family: Theme.fontFamily
                                font.pixelSize: 10
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }
                        }
                        Rectangle {
                            implicitWidth: 24; implicitHeight: 24
                            Layout.preferredWidth: 24; Layout.preferredHeight: 24
                            radius: Config.cornerRadius
                            color: closeAssistM.containsMouse ? Theme.error : Theme.surface_variant
                            border.width: 1; border.color: Theme.outline_variant
                            Text {
                                anchors.centerIn: parent
                                text: "✕"
                                color: closeAssistM.containsMouse ? Theme.on_error : Theme.foreground
                                font.family: Theme.fontFamily; font.pixelSize: 11; font.bold: true
                            }
                            MouseArea {
                                id: closeAssistM
                                anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: root.hideAll()
                            }
                        }
                    }

                    Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: Theme.outline_variant }

                    ListView {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        spacing: 6
                        model: root.assistWindows
                        currentIndex: root.assistIndex
                        onCurrentIndexChanged: {
                            if (currentIndex >= 0 && currentIndex < count)
                                positionViewAtIndex(currentIndex, ListView.Contain);
                        }

                        delegate: Rectangle {
                            id: winRow
                            required property var modelData
                            required property int index
                            readonly property bool isSel: winRowM.containsMouse || root.assistIndex === index
                            width: ListView.view ? ListView.view.width : 200
                            height: 46
                            radius: Config.cornerRadius
                            color: isSel ? Theme.alpha(Theme.primary, 0.20) : Theme.alpha(Theme.surface_variant, 0.65)
                            border.width: 1
                            border.color: isSel ? Theme.primary : Theme.outline_variant

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 12
                                anchors.rightMargin: 12
                                spacing: 10

                                Rectangle {
                                    implicitWidth: 26; implicitHeight: 26
                                    Layout.preferredWidth: 26; Layout.preferredHeight: 26
                                    radius: Config.cornerRadius
                                    color: Theme.alpha(Theme.primary, 0.16)
                                    border.width: 1; border.color: Theme.alpha(Theme.primary, 0.4)
                                    Text {
                                        anchors.centerIn: parent
                                        text: String(winRow.modelData.cls || "?").slice(0, 2).toUpperCase()
                                        color: Theme.primary
                                        font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 1
                                    Text {
                                        Layout.fillWidth: true
                                        text: String(winRow.modelData.title || winRow.modelData.cls || "Window")
                                        color: Theme.foreground
                                        font.family: Theme.fontFamily; font.pixelSize: 12; font.bold: true
                                        elide: Text.ElideRight
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        text: String(winRow.modelData.cls || "")
                                        color: Theme.on_surface_variant
                                        font.family: Theme.fontFamily; font.pixelSize: 10
                                        elide: Text.ElideRight
                                    }
                                }

                                Text {
                                    text: "Snap →"
                                    color: winRow.isSel ? Theme.primary : Theme.on_surface_variant
                                    font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true
                                }
                            }

                            MouseArea {
                                id: winRowM
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onEntered: root.assistIndex = winRow.index
                                onClicked: root.snapAssistPick(winRow.modelData.addr)
                            }
                        }
                    }
                }
            }
        }
        }
    }
}
