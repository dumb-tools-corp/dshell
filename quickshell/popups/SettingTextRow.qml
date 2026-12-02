import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import ".."

// Settings labelled text input row committing on Enter / focus loss.
// When `folderPicker: true`, automatically includes a native XDG portal folder picker button.
RowLayout {
    id: root

    property string label: ""
    property string value: ""
    property string placeholder: ""
    property bool folderPicker: false
    property string pickerTitle: ""
    signal committed(string newValue)

    Layout.fillWidth: true
    spacing: 8

    function openFolderPicker() {
        if (pickProc.running) return;
        const cur = Config.expandHome((fieldIn.text || root.value || root.placeholder || "").trim());
        const title = root.pickerTitle.length > 0
            ? root.pickerTitle
            : ("Select " + (root.label.length > 0 ? root.label : "Folder") + " Folder");
        const cmd = [
            "python3",
            Quickshell.shellPath("scripts/pick_folder.py"),
            "--single",
            "--title", title,
            "--accept", "Select"
        ];
        if (cur.length > 0) {
            cmd.push("--current");
            cmd.push(cur);
        }
        ShellState.nativePickerActive = true;
        pickProc.command = cmd;
        pickProc.running = true;
    }

    Process {
        id: pickProc
        stdout: StdioCollector {
            onStreamFinished: {
                ShellState.nativePickerActive = false;
                try {
                    const obj = JSON.parse(String(text || "{}"));
                    if (Array.isArray(obj.paths) && obj.paths.length > 0 && obj.paths[0]) {
                        const chosen = Config.tildePath(String(obj.paths[0]));
                        fieldIn.text = chosen;
                        root.committed(chosen);
                    }
                } catch (e) {}
            }
        }
        onExited: ShellState.nativePickerActive = false
    }

    Component.onDestruction: {
        if (pickProc.running) ShellState.nativePickerActive = false;
    }

    Text {
        Layout.preferredWidth: 120
        text: root.label
        color: Theme.on_surface_variant
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSizeSmall
    }

    Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: 30
        radius: Config.cornerRadius
        color: Theme.background
        border.width: 1
        border.color: fieldIn.activeFocus ? Theme.primary : Theme.outline_variant

        TextInput {
            id: fieldIn
            anchors.fill: parent
            anchors.leftMargin: 9
            anchors.rightMargin: 9
            verticalAlignment: TextInput.AlignVCenter
            clip: true
            selectByMouse: true
            activeFocusOnTab: true
            color: Theme.foreground
            selectionColor: Theme.primary
            selectedTextColor: Theme.on_primary
            font.family: Theme.fontFamily
            font.pixelSize: 11
            Component.onCompleted: text = root.value
            onEditingFinished: {
                const trimmed = text.trim();
                if (trimmed.length > 0 && trimmed !== root.value) root.committed(trimmed);
            }

            Connections {
                target: root
                function onValueChanged() {
                    if (!fieldIn.activeFocus && fieldIn.text !== root.value) {
                        fieldIn.text = root.value;
                    }
                }
            }

            Text {
                visible: fieldIn.text.length === 0
                anchors.verticalCenter: parent.verticalCenter
                text: root.placeholder
                color: Theme.outline
                font.family: Theme.fontFamily
                font.pixelSize: 11
            }
        }
    }

    // Native XDG portal folder picker button (automatically shown for every folder row)
    Rectangle {
        visible: root.folderPicker
        Layout.preferredWidth: pickRow.implicitWidth + 14
        Layout.preferredHeight: 30
        radius: Config.cornerRadius
        color: pickM.containsMouse ? Theme.primary : Theme.surface_variant
        border.width: 1
        border.color: pickM.containsMouse ? Theme.primary : Theme.outline_variant

        Row {
            id: pickRow
            anchors.centerIn: parent
            spacing: 5
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "󰉋"
                color: pickM.containsMouse ? Theme.on_primary : Theme.primary
                font.family: Theme.fontFamily
                font.pixelSize: 13
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "Browse"
                color: pickM.containsMouse ? Theme.on_primary : Theme.foreground
                font.family: Theme.fontFamily
                font.pixelSize: 10
                font.bold: true
            }
        }

        MouseArea {
            id: pickM
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.openFolderPicker()
        }
    }
}
