import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

WidgetFrame {
    id: root
    widgetId: "sticky"
    title: "STICKY NOTE"
    icon: "󰎞"
    minWidth: 200; minHeight: 150; maxWidth: 520; maxHeight: 460
    compactWidth: 248; compactHeight: 188; expandedWidth: 340; expandedHeight: 280

    readonly property string tintName: {
        const d = Config.desktopWidgetData && Config.desktopWidgetData["sticky_cfg"];
        return (d && d.tint) ? String(d.tint) : "Warning";
    }
    readonly property color tintColor: {
        if (tintName === "Primary") return Theme.primary;
        if (tintName === "Success") return Theme.success;
        if (tintName === "Secondary") return Theme.secondary;
        if (tintName === "Error") return Theme.error;
        return Theme.warning;
    }

    property string savedNote: String(Config.getWidgetData("sticky_text", ""))
    wantsKeyboardFocus: edit.activeFocus || stickyHover.hovered
    function releaseFocus() { edit.focus = false; }

    Timer {
        id: saveTimer
        interval: 400
        repeat: false
        onTriggered: Config.setWidgetData("sticky_text", edit.text)
    }

    Component.onDestruction: {
        if (saveTimer.running) {
            saveTimer.stop();
            Config.setWidgetData("sticky_text", edit.text);
        }
    }

    headerActions: [
        Rectangle {
            width: 20; height: 20; radius: 3; anchors.verticalCenter: parent.verticalCenter
            color: scM.containsMouse ? Theme.alpha(root.tintColor, 0.22) : "transparent"
            Text { anchors.centerIn: parent; text: "󰆏"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 11 }
            MouseArea {
                id: scM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                onClicked: { Quickshell.execDetached(["wl-copy", "--", edit.text]); Notify.status("Sticky note copied"); }
            }
        }
    ]

    Rectangle {
        anchors.fill: parent
        anchors.margins: 8
        radius: 4
        color: Theme.alpha(root.tintColor, 0.14)
        border.width: 1
        border.color: edit.activeFocus ? root.tintColor : Theme.alpha(root.tintColor, 0.45)

        HoverHandler { id: stickyHover }

        Flickable {
            anchors.fill: parent
            anchors.margins: 10
            contentWidth: width
            contentHeight: Math.max(height, edit.paintedHeight)
            clip: true

            TextEdit {
                id: edit
                width: parent.width
                height: Math.max(parent.height, paintedHeight)
                text: root.savedNote
                wrapMode: TextEdit.Wrap
                color: Theme.foreground
                selectionColor: root.tintColor
                selectedTextColor: Theme.on_primary
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                selectByMouse: true
                onTextChanged: saveTimer.restart()
                Keys.onEscapePressed: edit.focus = false

                Text {
                    visible: edit.text.length === 0
                    text: "Write a quick reminder…"
                    color: Theme.alpha(Theme.foreground, 0.45)
                    font: edit.font
                }
            }
        }
    }
}
