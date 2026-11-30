import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import ".."

// Live Hyprland keybind cheatsheet parsed directly from `hyprctl binds -j`.
//
// IPC:
//   qs ipc call keybinds toggle | open | close
Scope {
    id: root

    property bool open: false
    property string query: ""
    property var binds: []

    readonly property var targetScreen: {
        const fm = Hyprland.focusedMonitor;
        if (fm) {
            for (let i = 0; i < Quickshell.screens.length; i++)
                if (Quickshell.screens[i].name === fm.name) return Quickshell.screens[i];
        }
        return Quickshell.screens.length > 0 ? Quickshell.screens[0] : null;
    }

    function modNames(mask) {
        const out = [];
        const m = Number(mask) || 0;
        if (m & 64) out.push("SUPER");
        if (m & 4)  out.push("CTRL");
        if (m & 8)  out.push("ALT");
        if (m & 1)  out.push("SHIFT");
        return out;
    }

    function friendlyAction(disp, arg) {
        const d = String(disp || "");
        const a = String(arg || "").trim();
        if (d === "exec" || d === "execr") return a;
        if (d === "killactive") return "Close active window";
        if (d === "togglefloating") return "Toggle floating window";
        if (d === "fullscreen") return "Toggle fullscreen / maximize";
        if (d === "workspace") return "Switch to workspace " + a;
        if (d === "movetoworkspace") return "Move window to workspace " + a;
        if (d === "movefocus") return "Focus window (" + a + ")";
        if (d === "swapwindow") return "Swap window (" + a + ")";
        return a.length > 0 ? (d + " " + a) : d;
    }

    function loadBinds() {
        if (!bindsProc.running) bindsProc.running = true;
    }

    Process {
        id: bindsProc
        command: ["sh", "-c", "hyprctl binds -j 2>/dev/null || echo '[]'"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const arr = JSON.parse(text);
                    const out = [];
                    if (Array.isArray(arr)) {
                        for (let i = 0; i < arr.length; i++) {
                            const b = arr[i];
                            const key = String(b.key || "").trim();
                            if (!key) continue;
                            const mods = root.modNames(b.modmask);
                            const desc = (b.description && String(b.description).trim().length > 0)
                                         ? String(b.description).trim()
                                         : root.friendlyAction(b.dispatcher, b.arg);
                            out.push({
                                keys: mods.concat([key]),
                                combo: mods.concat([key]).join(" + "),
                                desc: desc,
                                disp: String(b.dispatcher || "")
                            });
                        }
                    }
                    root.binds = out;
                } catch (e) {}
            }
        }
    }

    readonly property var filtered: {
        const q = query.trim().toLowerCase();
        if (q.length === 0) return binds;
        return binds.filter(b => (b.combo + " " + b.desc).toLowerCase().indexOf(q) >= 0);
    }

    IpcHandler {
        target: "keybinds"
        function toggle(): void {
            root.open = !root.open;
            if (root.open) { root.query = ""; root.loadBinds(); }
        }
        function open(): void { root.open = true; root.query = ""; root.loadBinds(); }
        function close(): void { root.open = false; }
    }

    LazyLoader {
        active: root.open

        PanelWindow {
            screen: root.targetScreen
            anchors { top: true; bottom: true; left: true; right: true }
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore

            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-keybinds"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

            Rectangle {
                anchors.fill: parent
                color: Qt.rgba(0, 0, 0, 0.50)
                MouseArea { anchors.fill: parent; onClicked: root.open = false }

                Rectangle {
                    anchors.centerIn: parent
                    width: Math.min(parent.width - 80, 740)
                    height: Math.min(parent.height - 96, 540)
                    radius: Config.cornerRadius
                    color: Theme.surface
                    border.width: 1
                    border.color: Theme.outline_variant

                    MouseArea { anchors.fill: parent }

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 16
                        spacing: 12

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10
                            Text { text: "󰌌"; color: Theme.primary; font.family: Theme.fontFamily; font.pixelSize: 18 }
                            Text { text: "Keyboard Shortcuts"; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeLarge; font.bold: true }
                            Text { text: "(" + root.filtered.length + ")"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall }
                            Item { Layout.fillWidth: true }

                            Rectangle {
                                width: 220; height: 30; radius: Config.cornerRadius
                                color: Theme.surface_variant
                                border.width: 1; border.color: searchIn.activeFocus ? Theme.primary : Theme.outline_variant
                                TextInput {
                                    id: searchIn
                                    anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8
                                    verticalAlignment: Text.AlignVCenter
                                    focus: true
                                    color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall
                                    selectByMouse: true; clip: true
                                    onTextChanged: root.query = text
                                    Keys.onEscapePressed: root.open = false
                                    Component.onCompleted: Qt.callLater(() => forceActiveFocus())
                                    Text { anchors.verticalCenter: parent.verticalCenter; visible: parent.text.length === 0; text: "Filter shortcuts…"; color: Theme.outline; font: parent.font }
                                }
                            }
                        }

                        Rectangle { Layout.fillWidth: true; height: 1; color: Theme.outline_variant }

                        ListView {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            clip: true
                            spacing: 5
                            model: root.filtered
                            boundsBehavior: Flickable.StopAtBounds

                            delegate: Rectangle {
                                id: kbRow
                                required property var modelData
                                width: ListView.view.width
                                height: 36
                                radius: Config.cornerRadius
                                color: Theme.alpha(Theme.surface_variant, 0.55)
                                border.width: 1; border.color: Theme.alpha(Theme.outline_variant, 0.7)

                                RowLayout {
                                    anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10; spacing: 10

                                    Row {
                                        spacing: 4
                                        Repeater {
                                            model: kbRow.modelData.keys
                                            delegate: Rectangle {
                                                required property string modelData
                                                height: 22
                                                width: kLbl.implicitWidth + 12
                                                radius: Config.cornerRadius
                                                color: Theme.surface
                                                border.width: 1; border.color: Theme.outline
                                                Text {
                                                    id: kLbl; anchors.centerIn: parent
                                                    text: parent.modelData
                                                    color: Theme.primary
                                                    font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true
                                                }
                                            }
                                        }
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        horizontalAlignment: Text.AlignRight
                                        text: kbRow.modelData.desc
                                        elide: Text.ElideRight
                                        color: Theme.foreground
                                        font.family: Theme.fontFamily; font.pixelSize: 11
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
