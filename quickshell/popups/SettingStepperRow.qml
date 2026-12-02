import QtQuick
import QtQuick.Layouts
import ".."

// Settings numeric stepper row (- [value] +) with clamping & optional suffix/decimals.
RowLayout {
    id: root

    property string title: ""
    property string subtitle: ""
    property real value: 0
    property real step: 1
    property real minVal: 0
    property real maxVal: 100
    property string suffix: ""
    property int decimals: 0
    signal changed(real newValue)

    Layout.fillWidth: true
    spacing: 10

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 2

        Text {
            Layout.fillWidth: true
            text: root.title
            elide: Text.ElideRight
            color: Theme.foreground
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            font.bold: true
        }

        Text {
            visible: root.subtitle.length > 0
            Layout.fillWidth: true
            text: root.subtitle
            elide: Text.ElideRight
            color: Theme.on_surface_variant
            font.family: Theme.fontFamily
            font.pixelSize: 10
        }
    }

    Row {
        spacing: 4

        Rectangle {
            width: 28; height: 26; radius: Config.cornerRadius
            activeFocusOnTab: true
            color: (decM.containsMouse || activeFocus) ? Theme.surface_variant : Theme.surface
            border.width: activeFocus ? 2 : 1; border.color: activeFocus ? Theme.primary : Theme.outline_variant
            function stepDown() {
                const nxt = Math.max(root.minVal, Math.round((root.value - root.step) * 1000) / 1000);
                if (nxt !== root.value) root.changed(nxt);
            }
            Keys.onReturnPressed: stepDown()
            Keys.onSpacePressed: stepDown()
            Text { anchors.centerIn: parent; text: "−"; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 13; font.bold: true }
            MouseArea {
                id: decM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                onClicked: parent.stepDown()
            }
        }

        Rectangle {
            width: 68; height: 26; radius: Config.cornerRadius
            color: Theme.background
            border.width: 1; border.color: Theme.outline_variant
            Text {
                anchors.centerIn: parent
                text: (root.decimals > 0 ? Number(root.value).toFixed(root.decimals) : String(Math.round(root.value))) + root.suffix
                color: Theme.foreground
                font.family: Theme.fontFamily; font.pixelSize: 11; font.bold: true
            }
        }

        Rectangle {
            width: 28; height: 26; radius: Config.cornerRadius
            activeFocusOnTab: true
            color: (incM.containsMouse || activeFocus) ? Theme.surface_variant : Theme.surface
            border.width: activeFocus ? 2 : 1; border.color: activeFocus ? Theme.primary : Theme.outline_variant
            function stepUp() {
                const nxt = Math.min(root.maxVal, Math.round((root.value + root.step) * 1000) / 1000);
                if (nxt !== root.value) root.changed(nxt);
            }
            Keys.onReturnPressed: stepUp()
            Keys.onSpacePressed: stepUp()
            Text { anchors.centerIn: parent; text: "+"; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 13; font.bold: true }
            MouseArea {
                id: incM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                onClicked: parent.stepUp()
            }
        }
    }
}
