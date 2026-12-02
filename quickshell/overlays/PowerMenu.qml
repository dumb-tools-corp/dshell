import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import ".."

// Interactive Session & Power Menu overlay (lazy-loaded).
// IPC: `quickshell ipc call powermenu toggle|open|close`
// Keys: L Lock · S Sleep · E Log Out · R Restart · P Power Off · Enter Confirm · Esc Cancel
Scope {
    id: root

    property bool open: false
    property bool _closing: false
    property string uptimeText: ""
    property string pendingActionId: ""
    property int countdownSecs: 0

    readonly property var actions: [
        { id: "lock",     key: "L", glyph: "󰌾", label: "Lock",      desc: "Lock session immediately",     confirm: false, danger: false },
        { id: "sleep",    key: "S", glyph: "󰒲", label: "Sleep",     desc: "Suspend system to RAM",        confirm: false, danger: false },
        { id: "logout",   key: "E", glyph: "󰍃", label: "Log Out",   desc: "End Hyprland session",         confirm: true,  danger: false },
        { id: "reboot",   key: "R", glyph: "󰜉", label: "Restart",   desc: "Reboot the computer",          confirm: true,  danger: true  },
        { id: "poweroff", key: "P", glyph: "󰐥", label: "Power Off", desc: "Shut down completely",         confirm: true,  danger: true  }
    ]

    readonly property var targetScreen: {
        const fm = Hyprland.focusedMonitor;
        if (fm) {
            for (let i = 0; i < Quickshell.screens.length; i++)
                if (Quickshell.screens[i].name === fm.name) return Quickshell.screens[i];
        }
        return Quickshell.screens.length > 0 ? Quickshell.screens[0] : null;
    }

    function actionById(aid) {
        for (let i = 0; i < actions.length; i++) {
            if (actions[i].id === aid) return actions[i];
        }
        return null;
    }

    function openMenu() {
        closeTimer.stop();
        countdownTimer.stop();
        root._closing = false;
        root.pendingActionId = "";
        root.countdownSecs = 0;
        if (!uptimeProc.running) uptimeProc.running = true;
        root.open = true;
    }

    function closeMenu() {
        countdownTimer.stop();
        root.pendingActionId = "";
        root.countdownSecs = 0;
        if (!root.open) return;
        root.open = false;
        root._closing = true;
        closeTimer.restart();
    }

    function toggleMenu() {
        if (root.open) closeMenu();
        else openMenu();
    }

    function executeAction(aid) {
        countdownTimer.stop();
        root.pendingActionId = "";
        root.countdownSecs = 0;
        root.closeMenu();
        if (aid === "lock") {
            Quickshell.execDetached(["quickshell", "ipc", "call", "lockscreen", "lock"]);
        } else if (aid === "sleep") {
            Quickshell.execDetached([
                "sh", "-c",
                "quickshell ipc call lockscreen lock >/dev/null 2>&1; sleep 0.2; exec \"$1\" --force",
                "_", Quickshell.shellPath("scripts/graceful_sleep.sh")
            ]);
        } else if (aid === "logout") {
            Quickshell.execDetached([
                "sh", "-c",
                "if [ -n \"$XDG_SESSION_ID\" ]; then loginctl terminate-session \"$XDG_SESSION_ID\"; else hyprctl dispatch exit; fi"
            ]);
        } else if (aid === "reboot") {
            Quickshell.execDetached(["systemctl", "reboot"]);
        } else if (aid === "poweroff") {
            Quickshell.execDetached(["systemctl", "poweroff"]);
        }
    }

    function triggerAction(aid) {
        const act = actionById(aid);
        if (!act) return;
        if (!act.confirm) {
            executeAction(aid);
            return;
        }
        if (root.pendingActionId === aid) {
            executeAction(aid);
            return;
        }
        root.pendingActionId = aid;
        root.countdownSecs = 5;
        countdownTimer.restart();
    }

    function cancelPending() {
        countdownTimer.stop();
        root.pendingActionId = "";
        root.countdownSecs = 0;
    }

    Timer {
        id: countdownTimer
        interval: 1000
        repeat: true
        onTriggered: {
            if (root.countdownSecs > 1) {
                root.countdownSecs -= 1;
            } else {
                const aid = root.pendingActionId;
                countdownTimer.stop();
                if (aid) root.executeAction(aid);
            }
        }
    }

    Timer {
        id: closeTimer
        interval: 160
        repeat: false
        onTriggered: root._closing = false
    }

    Process {
        id: uptimeProc
        command: ["sh", "-c", "uptime -p 2>/dev/null | sed 's/^up //' || echo ''"]
        stdout: StdioCollector {
            onStreamFinished: root.uptimeText = String(text || "").trim()
        }
    }

    IpcHandler {
        target: "powermenu"
        function toggle(): void { root.toggleMenu(); }
        function open(): void { root.openMenu(); }
        function close(): void { root.closeMenu(); }
    }

    LazyLoader {
        active: root.open || root._closing

        Variants {
            model: Quickshell.screens

            PanelWindow {
                id: win
                required property var modelData
                screen: modelData
                readonly property bool isPrimaryTarget: root.targetScreen
                    ? (modelData && modelData.name === root.targetScreen.name)
                    : (Quickshell.screens.length > 0 && modelData === Quickshell.screens[0])
                anchors { top: true; bottom: true; left: true; right: true }
                color: "transparent"
                exclusionMode: ExclusionMode.Ignore
                WlrLayershell.layer: WlrLayer.Overlay
                WlrLayershell.namespace: "quickshell-powermenu"
                WlrLayershell.keyboardFocus: (root.open && win.isPrimaryTarget) ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

                property bool _shown: false
                property int focusedIdx: 0

                Component.onCompleted: {
                    if (root.open) Qt.callLater(() => { if (root.open) win._shown = true; });
                }
                Connections {
                    target: root
                    function onOpenChanged() {
                        if (root.open) {
                            win.focusedIdx = 0;
                            Qt.callLater(() => { if (root.open) win._shown = true; });
                        } else {
                            win._shown = false;
                        }
                    }
                }

                Shortcut {
                    sequence: "Escape"
                    enabled: root.open && win.isPrimaryTarget
                    onActivated: {
                        if (root.pendingActionId.length > 0) root.cancelPending();
                        else root.closeMenu();
                    }
                }
                Shortcut { sequence: "L"; enabled: root.open && win.isPrimaryTarget && root.pendingActionId === ""; onActivated: root.triggerAction("lock") }
                Shortcut { sequence: "S"; enabled: root.open && win.isPrimaryTarget && root.pendingActionId === ""; onActivated: root.triggerAction("sleep") }
                Shortcut { sequence: "E"; enabled: root.open && win.isPrimaryTarget && root.pendingActionId === ""; onActivated: root.triggerAction("logout") }
                Shortcut { sequence: "R"; enabled: root.open && win.isPrimaryTarget && root.pendingActionId === ""; onActivated: root.triggerAction("reboot") }
                Shortcut { sequence: "P"; enabled: root.open && win.isPrimaryTarget && root.pendingActionId === ""; onActivated: root.triggerAction("poweroff") }
                Shortcut {
                    sequence: "Left"
                    enabled: root.open && win.isPrimaryTarget && root.pendingActionId === ""
                    onActivated: win.focusedIdx = (win.focusedIdx - 1 + root.actions.length) % root.actions.length
                }
                Shortcut {
                    sequence: "Right"
                    enabled: root.open && win.isPrimaryTarget && root.pendingActionId === ""
                    onActivated: win.focusedIdx = (win.focusedIdx + 1) % root.actions.length
                }
                Shortcut {
                    sequences: ["Return", "Enter"]
                    enabled: root.open && win.isPrimaryTarget
                    onActivated: {
                        if (root.pendingActionId.length > 0) root.executeAction(root.pendingActionId);
                        else root.triggerAction(root.actions[win.focusedIdx].id);
                    }
                }

                // Scrim backdrop (all monitors)
                Rectangle {
                    anchors.fill: parent
                    color: Qt.rgba(0, 0, 0, 0.54)
                    opacity: win._shown ? 1.0 : 0.0
                    Behavior on opacity { NumberAnimation { duration: 150 } }
                    MouseArea { anchors.fill: parent; onClicked: root.closeMenu() }
                }

                // Centered Power Card (focused monitor only)
                Rectangle {
                    id: card
                    visible: win.isPrimaryTarget
                width: Math.min(640, parent.width - 48)
                height: cardCol.implicitHeight + 32
                anchors.centerIn: parent
                radius: Theme.popupRadius
                color: Theme.alpha(Theme.surface, 0.97)
                border.width: Theme.popupBorderWidth
                border.color: Theme.popupBorderColor

                opacity: win._shown ? 1.0 : 0.0
                scale: win._shown ? 1.0 : 0.96
                Behavior on opacity { NumberAnimation { duration: 155; easing.type: Easing.OutCubic } }
                Behavior on scale { NumberAnimation { duration: 175; easing.type: Easing.OutQuint } }

                MouseArea { anchors.fill: parent }

                ColumnLayout {
                    id: cardCol
                    anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                    anchors.margins: 16
                    spacing: 14

                    // Header: session title + live uptime & battery
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        Text {
                            text: "󰐥"
                            color: Theme.primary
                            font.family: Theme.fontFamily; font.pixelSize: 16
                        }
                        Text {
                            text: "Session & Power"
                            color: Theme.foreground
                            font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeLarge; font.bold: true
                        }
                        Item { Layout.fillWidth: true }
                        Text {
                            visible: root.uptimeText.length > 0
                            text: "Up " + root.uptimeText
                            color: Theme.on_surface_variant
                            font.family: Theme.fontFamily; font.pixelSize: 10
                        }
                        Text {
                            visible: Battery.hasBattery
                            text: "·  " + Battery.icon + " " + Battery.percentage + "%"
                            color: Theme.on_surface_variant
                            font.family: Theme.fontFamily; font.pixelSize: 10
                        }
                    }

                    Rectangle { Layout.fillWidth: true; height: 1; color: Theme.outline_variant }

                    // 5 Action Tiles
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        Repeater {
                            model: root.actions
                            delegate: Rectangle {
                                id: tile
                                required property var modelData
                                required property int index
                                readonly property bool isPending: root.pendingActionId === modelData.id
                                readonly property bool isFocused: win.focusedIdx === index && root.pendingActionId === ""
                                readonly property color accent: modelData.danger ? Theme.error : Theme.primary

                                Layout.fillWidth: true
                                Layout.preferredHeight: 106
                                radius: Config.cornerRadius
                                color: isPending
                                    ? Theme.alpha(accent, 0.24)
                                    : ((tileM.containsMouse || isFocused) ? Theme.surface_variant : Theme.alpha(Theme.surface_variant, 0.45))
                                border.width: (isPending || tileM.containsMouse || isFocused) ? 1.5 : 1
                                border.color: (isPending || tileM.containsMouse || isFocused) ? accent : Theme.outline_variant

                                Behavior on color { ColorAnimation { duration: 110 } }
                                Behavior on border.color { ColorAnimation { duration: 110 } }

                                // Shortcut keycap in top-right corner
                                Rectangle {
                                    anchors.top: parent.top; anchors.right: parent.right; anchors.margins: 7
                                    width: 18; height: 18; radius: Config.cornerRadius
                                    color: Theme.background
                                    border.width: 1; border.color: Theme.outline_variant
                                    Text {
                                        anchors.centerIn: parent
                                        text: tile.modelData.key
                                        color: Theme.on_surface_variant
                                        font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true
                                    }
                                }

                                Column {
                                    anchors.centerIn: parent
                                    spacing: 6
                                    width: parent.width - 12

                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: tile.modelData.glyph
                                        color: (tile.isPending || tileM.containsMouse || tile.isFocused) ? tile.accent : Theme.foreground
                                        font.family: Theme.fontFamily; font.pixelSize: 26
                                    }
                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: tile.modelData.label
                                        color: Theme.foreground
                                        font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true
                                    }
                                }

                                MouseArea {
                                    id: tileM
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onEntered: win.focusedIdx = tile.index
                                    onClicked: root.triggerAction(tile.modelData.id)
                                }
                            }
                        }
                    }

                    // Cancelable 5-second countdown confirmation banner for destructive actions
                    Rectangle {
                        visible: root.pendingActionId.length > 0
                        Layout.fillWidth: true
                        implicitHeight: pendCol.implicitHeight + 16
                        radius: Config.cornerRadius
                        color: Theme.alpha(Theme.error, 0.14)
                        border.width: 1
                        border.color: Theme.alpha(Theme.error, 0.55)

                        ColumnLayout {
                            id: pendCol
                            anchors.fill: parent
                            anchors.margins: 8
                            spacing: 6

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8
                                readonly property var act: root.actionById(root.pendingActionId)

                                Text {
                                    Layout.fillWidth: true
                                    text: (parent.act ? parent.act.label : "Action") + " in " + root.countdownSecs + "s…"
                                    color: Theme.foreground
                                    font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true
                                }
                                Rectangle {
                                    width: nowLbl.implicitWidth + 16; height: 24; radius: Config.cornerRadius
                                    color: nowM.containsMouse ? Theme.error : Theme.alpha(Theme.error, 0.25)
                                    border.width: 1; border.color: Theme.error
                                    Text { id: nowLbl; anchors.centerIn: parent; text: "Confirm Now (↵)"; color: nowM.containsMouse ? Theme.on_primary : Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true }
                                    MouseArea { id: nowM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.executeAction(root.pendingActionId) }
                                }
                                Rectangle {
                                    width: canLbl.implicitWidth + 14; height: 24; radius: Config.cornerRadius
                                    color: canM.containsMouse ? Theme.surface_variant : Theme.surface
                                    border.width: 1; border.color: Theme.outline_variant
                                    Text { id: canLbl; anchors.centerIn: parent; text: "Cancel (Esc)"; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10 }
                                    MouseArea { id: canM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.cancelPending() }
                                }
                            }

                            Rectangle {
                                Layout.fillWidth: true; height: 3; radius: Config.cornerRadius
                                color: Theme.alpha(Theme.error, 0.22)
                                Rectangle {
                                    height: parent.height; radius: parent.radius
                                    width: parent.width * Math.max(0, Math.min(1, root.countdownSecs / 5.0))
                                    color: Theme.error
                                    Behavior on width { NumberAnimation { duration: 250; easing.type: Easing.OutCubic } }
                                }
                            }
                        }
                    }

                    // Footer key hint
                    Text {
                        visible: root.pendingActionId.length === 0
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        text: "Press L · S · E · R · P  or  ←/→ + Enter   ·   Esc to close"
                        color: Theme.outline
                        font.family: Theme.fontFamily; font.pixelSize: 10
                    }
                }
            }
            }
        }
    }
}
