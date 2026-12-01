import QtQuick
import QtQuick.Layouts
import ".."

// Settings labelled text input row committing on Enter / focus loss.
RowLayout {
    id: root

    property string label: ""
    property string value: ""
    property string placeholder: ""
    signal committed(string newValue)

    Layout.fillWidth: true
    spacing: 10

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
            text: root.value
            color: Theme.foreground
            selectionColor: Theme.primary
            selectedTextColor: Theme.on_primary
            font.family: Theme.fontFamily
            font.pixelSize: 11
            onEditingFinished: {
                const trimmed = text.trim();
                if (trimmed.length > 0 && trimmed !== root.value) root.committed(trimmed);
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
}
