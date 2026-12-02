import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

WidgetFrame {
    id: root

    widgetId: "notes"
    title: "SCRATCHPAD"
    icon: "󱞁"
    minWidth: 220
    minHeight: 140
    maxWidth: 620
    maxHeight: 520
    compactWidth: 280
    compactHeight: 176
    expandedWidth: 400
    expandedHeight: 320

    property string noteText: String(Config.getWidgetData("notes", ""))
    wantsKeyboardFocus: noteEdit.activeFocus || noteInputHover.hovered

    function releaseFocus() {
        noteEdit.focus = false;
    }

    Timer {
        id: saveDebounce
        interval: 450
        repeat: false
        onTriggered: Config.setWidgetData("notes", noteEdit.text)
    }

    Component.onDestruction: {
        if (saveDebounce.running) {
            saveDebounce.stop();
            Config.setWidgetData("notes", noteEdit.text);
        }
    }

    headerActions: [
        Rectangle {
            width: 20; height: 20; radius: 3
            anchors.verticalCenter: parent.verticalCenter
            color: cpM.containsMouse ? Theme.alpha(Theme.primary, 0.2) : "transparent"
            Text { anchors.centerIn: parent; text: "󰆏"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 11 }
            MouseArea {
                id: cpM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                onClicked: { Quickshell.execDetached(["wl-copy", "--", noteEdit.text]); Notify.status("Scratchpad copied"); }
            }
        },
        Rectangle {
            width: 20; height: 20; radius: 3
            anchors.verticalCenter: parent.verticalCenter
            color: clrM.containsMouse ? Theme.alpha(Theme.error, 0.2) : "transparent"
            Text { anchors.centerIn: parent; text: "󰆴"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 11 }
            MouseArea {
                id: clrM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                onClicked: { noteEdit.text = ""; Config.setWidgetData("notes", ""); }
            }
        }
    ]

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 10
        spacing: 6

        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: 3
            color: Theme.alpha(Theme.surface_variant, 0.65)
            border.width: 1
            border.color: noteEdit.activeFocus ? Theme.primary : Theme.outline_variant
            clip: true

            HoverHandler { id: noteInputHover }

            Flickable {
                anchors.fill: parent
                anchors.margins: 8
                contentWidth: width
                contentHeight: Math.max(height, noteEdit.paintedHeight)
                clip: true

                TextEdit {
                    id: noteEdit
                    width: parent.width
                    height: Math.max(parent.height, paintedHeight)
                    text: root.noteText
                    wrapMode: TextEdit.Wrap
                    color: Theme.foreground
                    selectionColor: Theme.primary
                    selectedTextColor: Theme.on_primary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    selectByMouse: true
                    onTextChanged: saveDebounce.restart()
                    Keys.onEscapePressed: noteEdit.focus = false

                    Text {
                        visible: noteEdit.text.length === 0
                        text: "Click to jot down quick notes…"
                        color: Theme.outline
                        font: noteEdit.font
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Text {
                readonly property int words: noteEdit.text.trim().length === 0 ? 0 : noteEdit.text.trim().split(/\s+/).length
                text: words + " words · " + noteEdit.text.length + " chars"
                color: Theme.outline
                font.family: Theme.fontFamily; font.pixelSize: 9
            }
            Item { Layout.fillWidth: true }
            Text {
                text: saveDebounce.running ? "Saving…" : "Saved"
                color: Theme.on_surface_variant
                font.family: Theme.fontFamily; font.pixelSize: 9
            }
        }
    }
}
