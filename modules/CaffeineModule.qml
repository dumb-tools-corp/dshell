import QtQuick
import Quickshell
import Quickshell.Io
import ".."

Rectangle {
    id: root

    property var parentBar: null
    // caffeine.sh creates / removes this flag file; we just watch it.
    readonly property string flagPath: "/tmp/caffeine_on"
    property bool isCaffeineOn: false

    // Event-driven: no polling process. loadFailed == flag file absent == off.
    FileView {
        id: flag
        path: root.flagPath
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.isCaffeineOn = true
        onLoadFailed: root.isCaffeineOn = false
    }

    Process {
        id: toggleProc
        command: [Quickshell.env("HOME") + "/.config/hypr/scripts/caffeine.sh", "toggle"]
        onExited: flag.reload()
    }

    readonly property bool isHovered: hoverHandler.hovered && (!parentBar || parentBar.pointerInsideBar)

    height: Theme.barHeight
    width: Theme.moduleWidth
    color: isHovered ? Theme.alpha(Theme.foreground, 0.08) : "transparent"
    radius: Theme.moduleRadius

    Text {
        id: cafIcon
        anchors.centerIn: parent
        text: root.isCaffeineOn ? "󰅶" : "󰛊"
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSize
        font.bold: true
        color: root.isCaffeineOn ? Theme.foreground : Theme.color7
    }

    HoverHandler {
        id: hoverHandler
        cursorShape: Qt.PointingHandCursor
        // Cheap resync in case the flag was toggled externally (keybind) before the watch caught it.
        onHoveredChanged: if (hovered) flag.reload()
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: false
        onClicked: {
            if (root.parentBar) root.parentBar.activePopup = "";
            toggleProc.running = true;
        }
    }
}
