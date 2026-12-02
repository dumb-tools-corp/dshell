import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import ".."
import "../popups"

// Categorized, searchable Hyprland keybind cheatsheet backed by `Keybinds` singleton.
// IPC: quickshell ipc call keybinds toggle | open | close
Scope {
    id: root

    property bool open: false
    property string query: ""
    property string activeCategory: "All"

    readonly property var targetScreen: {
        const fm = Hyprland.focusedMonitor;
        if (fm) {
            for (let i = 0; i < Quickshell.screens.length; i++)
                if (Quickshell.screens[i].name === fm.name) return Quickshell.screens[i];
        }
        return Quickshell.screens.length > 0 ? Quickshell.screens[0] : null;
    }

    readonly property var filtered: {
        const q = query.trim().toLowerCase();
        const cat = activeCategory;
        const src = Keybinds.binds || [];
        const out = [];
        for (let i = 0; i < src.length; i++) {
            const b = src[i];
            if (cat !== "All" && b.category !== cat) continue;
            if (q.length > 0 && (b.combo + " " + b.desc + " " + b.category).toLowerCase().indexOf(q) < 0) continue;
            out.push(b);
        }
        return out;
    }

    IpcHandler {
        target: "keybinds"
        function toggle(): void {
            root.open = !root.open;
            if (root.open) { root.query = ""; root.activeCategory = "All"; Keybinds.refresh(); }
        }
        function open(): void { root.open = true; root.query = ""; root.activeCategory = "All"; Keybinds.refresh(); }
        function close(): void { root.open = false; }
    }

    LazyLoader {
        active: root.open
        onActiveChanged: if (!active) Qt.callLater(gc)

        PanelWindow {
            id: kbWin
            screen: root.targetScreen
            anchors { top: true; bottom: true; left: true; right: true }
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-keybinds"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

            Component.onCompleted: Qt.callLater(() => searchField.forceActiveFocus())

            Rectangle {
                anchors.fill: parent
                color: Qt.rgba(0, 0, 0, 0.50)
                MouseArea { anchors.fill: parent; onClicked: root.open = false }
            }

            Rectangle {
                id: card
                width: Math.min(820, parent.width - 80)
                height: Math.min(580, parent.height - 96)
                anchors.centerIn: parent
                radius: Theme.popupRadius
                color: Theme.surface
                border.width: Theme.popupBorderWidth
                border.color: Theme.popupBorderColor

                MouseArea { anchors.fill: parent }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 16
                    spacing: 12

                    // Header + Search
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        Text { text: "󰌌"; color: Theme.primary; font.family: Theme.fontFamily; font.pixelSize: 18 }
                        Text {
                            text: "Keybinds"
                            color: Theme.foreground
                            font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeLarge; font.bold: true
                        }
                        Text {
                            text: root.filtered.length + " shortcuts"
                            color: Theme.on_surface_variant
                            font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall
                        }

                        Item { Layout.fillWidth: true }

                        Rectangle {
                            width: 240; height: 30; radius: Config.cornerRadius
                            color: Theme.background
                            border.width: 1; border.color: searchField.activeFocus ? Theme.primary : Theme.outline_variant

                            TextInput {
                                id: searchField
                                anchors.fill: parent
                                anchors.leftMargin: 10; anchors.rightMargin: 10
                                verticalAlignment: Text.AlignVCenter
                                color: Theme.foreground
                                font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall
                                Component.onCompleted: { if (text !== root.query) text = root.query; }
                                Connections {
                                    target: root
                                    function onQueryChanged() {
                                        if (searchField.text !== root.query) searchField.text = root.query;
                                    }
                                }
                                onTextEdited: root.query = text
                                Keys.onEscapePressed: root.open = false

                                Text {
                                    visible: !searchField.text
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "Filter shortcuts…"
                                    color: Theme.outline
                                    font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall
                                }
                            }
                        }
                    }

                    // Category Filter Chips
                    Flow {
                        Layout.fillWidth: true
                        spacing: 6

                        Repeater {
                            model: Keybinds.categories
                            delegate: Rectangle {
                                id: catChip
                                required property string modelData
                                readonly property bool sel: root.activeCategory === modelData
                                width: catLbl.implicitWidth + 16
                                height: 24
                                radius: Config.cornerRadius
                                color: sel ? Theme.primary : (catM.containsMouse ? Theme.surface_variant : "transparent")
                                border.width: 1
                                border.color: sel ? Theme.primary : Theme.outline_variant

                                Text {
                                    id: catLbl
                                    anchors.centerIn: parent
                                    text: catChip.modelData
                                    color: catChip.sel ? Theme.on_primary : Theme.foreground
                                    font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: catChip.sel
                                }
                                MouseArea {
                                    id: catM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: root.activeCategory = catChip.modelData
                                }
                            }
                        }
                    }

                    Divider {}

                    // Two-column shortcut grid
                    GridView {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        cellWidth: Math.floor(width / 2)
                        cellHeight: 40
                        model: root.filtered
                        boundsBehavior: Flickable.StopAtBounds

                        delegate: Item {
                            id: cell
                            required property var modelData
                            width: GridView.view.cellWidth
                            height: GridView.view.cellHeight

                            Rectangle {
                                anchors.fill: parent
                                anchors.margins: 3
                                radius: Config.cornerRadius
                                color: Theme.alpha(Theme.surface_variant, 0.50)
                                border.width: 1
                                border.color: cell.modelData.conflict ? Theme.warning : Theme.outline_variant

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 8; anchors.rightMargin: 8
                                    spacing: 8

                                    Row {
                                        spacing: 3
                                        Repeater {
                                            model: cell.modelData.keys
                                            delegate: Rectangle {
                                                required property string modelData
                                                width: kTxt.implicitWidth + 10; height: 20
                                                radius: Config.cornerRadius
                                                color: Theme.background
                                                border.width: 1; border.color: Theme.outline
                                                Text {
                                                    id: kTxt; anchors.centerIn: parent
                                                    text: modelData
                                                    color: Theme.primary
                                                    font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true
                                                }
                                            }
                                        }
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: cell.modelData.desc
                                        elide: Text.ElideRight
                                        color: Theme.foreground
                                        font.family: Theme.fontFamily; font.pixelSize: 11
                                    }
                                }
                            }
                        }
                    }

                    // Footer
                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            Layout.fillWidth: true
                            text: "Esc Close  ·  Type to filter  ·  Edit custom bindings in All Settings → Keybinds"
                            color: Theme.outline
                            font.family: Theme.fontFamily; font.pixelSize: 10
                        }
                        Text {
                            visible: Keybinds.conflictCount > 0
                            text: "󰀦 " + Keybinds.conflictCount + " conflicting"
                            color: Theme.warning
                            font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true
                        }
                    }
                }
            }
        }
    }
}
