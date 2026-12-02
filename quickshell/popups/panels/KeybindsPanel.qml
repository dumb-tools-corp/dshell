import QtQuick
import QtQuick.Layouts
import Quickshell
import "../.."
import ".."

// Reusable Keybinds viewer & safe custom keybind manager for SettingsCenter.
// Custom shortcuts are stored in ~/.config/hypr/conf/dshell-keybinds.lua (never edits keymaps.lua).
ColumnLayout {
    id: root

    property bool active: false
    property string searchQuery: ""
    property string activeCategory: "All"

    spacing: 14

    onActiveChanged: if (active) Keybinds.refresh()
    Component.onCompleted: if (active) Keybinds.refresh()

    readonly property var filteredBinds: {
        const q = String(searchQuery || "").trim().toLowerCase();
        const cat = activeCategory;
        const src = Keybinds.binds || [];
        const out = [];
        for (let i = 0; i < src.length; i++) {
            const b = src[i];
            if (cat !== "All" && b.category !== cat) continue;
            if (q.length > 0 && (b.combo + " " + b.desc + " " + b.raw + " " + b.category).toLowerCase().indexOf(q) < 0) continue;
            out.push(b);
        }
        return out;
    }

    // ---- ADD CUSTOM KEYBIND CARD ----
    SettingCard {
        heading: "ADD CUSTOM KEYBIND"
        detail: "Saved to conf/dshell-keybinds.lua"

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Rectangle {
                Layout.preferredWidth: 165
                Layout.preferredHeight: 30
                radius: Config.cornerRadius
                color: Theme.background
                border.width: 1; border.color: comboIn.activeFocus ? Theme.primary : Theme.outline_variant

                TextInput {
                    id: comboIn
                    anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8
                    verticalAlignment: TextInput.AlignVCenter
                    clip: true
                    selectByMouse: true
                    color: Theme.foreground
                    selectionColor: Theme.primary
                    selectedTextColor: Theme.on_primary
                    font.family: Theme.fontFamily; font.pixelSize: 11
                    Text {
                        visible: !comboIn.text; anchors.verticalCenter: parent.verticalCenter
                        text: "SUPER + CTRL + S"
                        color: Theme.outline; font.family: Theme.fontFamily; font.pixelSize: 11
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 30
                radius: Config.cornerRadius
                color: Theme.background
                border.width: 1; border.color: cmdIn.activeFocus ? Theme.primary : Theme.outline_variant

                TextInput {
                    id: cmdIn
                    anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8
                    verticalAlignment: TextInput.AlignVCenter
                    clip: true
                    selectByMouse: true
                    color: Theme.foreground
                    selectionColor: Theme.primary
                    selectedTextColor: Theme.on_primary
                    font.family: Theme.fontFamily; font.pixelSize: 11
                    Text {
                        visible: !cmdIn.text; anchors.verticalCenter: parent.verticalCenter
                        text: "Command (e.g. quickshell ipc call settings toggle)"
                        color: Theme.outline; font.family: Theme.fontFamily; font.pixelSize: 11
                    }
                }
            }

            Rectangle {
                Layout.preferredWidth: 62
                Layout.preferredHeight: 30
                radius: Config.cornerRadius
                color: (comboIn.text.trim() && cmdIn.text.trim()) ? (addKbM.containsMouse ? Qt.lighter(Theme.primary, 1.1) : Theme.primary) : Theme.surface
                border.width: 1; border.color: Theme.outline_variant

                Text {
                    anchors.centerIn: parent; text: "Add"
                    color: (comboIn.text.trim() && cmdIn.text.trim()) ? Theme.on_primary : Theme.outline
                    font.family: Theme.fontFamily; font.pixelSize: 11; font.bold: true
                }

                MouseArea {
                    id: addKbM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (Keybinds.addCustomBind(comboIn.text, cmdIn.text, descIn.text)) {
                            comboIn.text = "";
                            cmdIn.text = "";
                            descIn.text = "";
                        }
                    }
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 28
            radius: Config.cornerRadius
            color: Theme.background
            border.width: 1; border.color: descIn.activeFocus ? Theme.primary : Theme.outline_variant

            TextInput {
                id: descIn
                anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8
                verticalAlignment: TextInput.AlignVCenter
                clip: true
                selectByMouse: true
                color: Theme.foreground
                selectionColor: Theme.primary
                selectedTextColor: Theme.on_primary
                font.family: Theme.fontFamily; font.pixelSize: 11
                Text {
                    visible: !descIn.text; anchors.verticalCenter: parent.verticalCenter
                    text: "Optional description (e.g. Open All System Settings)…"
                    color: Theme.outline; font.family: Theme.fontFamily; font.pixelSize: 11
                }
            }
        }
    }

    // ---- CUSTOM KEYBINDS LIST (when any exist) ----
    SettingCard {
        visible: Keybinds.customBinds.length > 0
        heading: "CUSTOM OVERRIDES"
        detail: Keybinds.customBinds.length + " active"

        Repeater {
            model: Keybinds.customBinds
            delegate: Rectangle {
                id: cRow
                required property var modelData
                required property int index
                Layout.fillWidth: true
                Layout.preferredHeight: 34
                radius: Config.cornerRadius
                color: Theme.surface
                border.width: 1; border.color: Theme.outline_variant

                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 8; spacing: 8
                    Text { text: cRow.modelData.combo; color: Theme.primary; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true }
                    Text { Layout.fillWidth: true; text: cRow.modelData.desc || cRow.modelData.cmd; elide: Text.ElideRight; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 11 }
                    Rectangle {
                        Layout.preferredWidth: 56; Layout.preferredHeight: 22; radius: Config.cornerRadius
                        color: rmKbM.containsMouse ? Theme.error : "transparent"
                        border.width: 1; border.color: Theme.alpha(Theme.error, 0.5)
                        Text { anchors.centerIn: parent; text: "Remove"; color: rmKbM.containsMouse ? Theme.on_primary : Theme.error; font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true }
                        MouseArea { id: rmKbM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Keybinds.removeCustomBind(cRow.index) }
                    }
                }
            }
        }
    }

    // ---- ALL ACTIVE SHORTCUTS (CATEGORIZED) ----
    SettingCard {
        heading: "ACTIVE HYPRLAND SHORTCUTS"
        detail: root.filteredBinds.length + " shown" + (Keybinds.conflictCount > 0 ? (" · " + Keybinds.conflictCount + " conflict") : "")

        Flow {
            Layout.fillWidth: true
            spacing: 5

            Repeater {
                model: Keybinds.categories
                delegate: Rectangle {
                    id: chip
                    required property string modelData
                    readonly property bool sel: root.activeCategory === modelData
                    width: chT.implicitWidth + 14; height: 24; radius: Config.cornerRadius
                    color: sel ? Theme.primary : (chM.containsMouse ? Theme.surface_variant : Theme.surface)
                    border.width: 1; border.color: sel ? Theme.primary : Theme.outline_variant
                    Text { id: chT; anchors.centerIn: parent; text: chip.modelData; color: chip.sel ? Theme.on_primary : Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: chip.sel }
                    MouseArea { id: chM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.activeCategory = chip.modelData }
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 4

            Repeater {
                model: root.filteredBinds
                delegate: Rectangle {
                    id: bRow
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.preferredHeight: 34
                    radius: Config.cornerRadius
                    color: Theme.surface
                    border.width: 1
                    border.color: bRow.modelData.conflict ? Theme.warning : Theme.outline_variant

                    RowLayout {
                        anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10; spacing: 10

                        Row {
                            spacing: 3
                            Repeater {
                                model: bRow.modelData.keys
                                delegate: Rectangle {
                                    required property string modelData
                                    width: kT.implicitWidth + 10; height: 20; radius: Config.cornerRadius
                                    color: Theme.background; border.width: 1; border.color: Theme.outline
                                    Text { id: kT; anchors.centerIn: parent; text: modelData; color: Theme.primary; font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true }
                                }
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            text: bRow.modelData.desc
                            elide: Text.ElideRight
                            color: Theme.foreground
                            font.family: Theme.fontFamily; font.pixelSize: 11
                        }

                        Text {
                            text: bRow.modelData.conflict ? "Conflict" : bRow.modelData.category
                            color: bRow.modelData.conflict ? Theme.warning : Theme.outline
                            font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: bRow.modelData.conflict
                        }
                    }
                }
            }
        }
    }
}
