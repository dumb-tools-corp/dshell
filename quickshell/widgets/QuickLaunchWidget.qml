import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

WidgetFrame {
    id: root

    widgetId: "quicklaunch"
    title: "QUICK DOCK"
    icon: "󰀻"
    minWidth: 230
    minHeight: 122
    maxWidth: 500
    maxHeight: 280
    compactWidth: 284
    compactHeight: 138
    expandedWidth: 376
    expandedHeight: 214

    readonly property var apps: [
        { label: "Term",   icon: "󰆍", cmd: [Config.terminalCmd] },
        { label: "Web",    icon: "󰈹", cmd: ["firefox"] },
        { label: "Files",  icon: "󰉋", cmd: ["nautilus"] },
        { label: "Search", icon: "󰍉", cmd: ["quickshell", "ipc", "call", "launcher", "toggle", "all"] },
        { label: "Walls",  icon: "󰸉", cmd: ["quickshell", "ipc", "call", "wallpaper", "toggle"] },
        { label: "Snip",   icon: "󰄀", cmd: ["quickshell", "ipc", "call", "capture", "toggle", "smart"] },
        { label: "Theme",  icon: "󰏘", cmd: ["quickshell", "ipc", "call", "theme", "toggle"] },
        { label: "Lock",   icon: "󰌾", cmd: ["quickshell", "ipc", "call", "lockscreen", "lock"] }
    ]

    GridLayout {
        anchors.fill: parent
        anchors.margins: 10
        columns: 4
        columnSpacing: 6
        rowSpacing: 6

        Repeater {
            model: root.apps
            delegate: Rectangle {
                id: tile
                required property var modelData
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 4
                color: tM.containsMouse ? Theme.alpha(Theme.primary, 0.2) : Theme.alpha(Theme.surface_variant, 0.6)
                border.width: 1
                border.color: tM.containsMouse ? Theme.primary : Theme.outline_variant

                Column {
                    anchors.centerIn: parent
                    spacing: 2
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: tile.modelData.icon
                        color: tM.containsMouse ? Theme.primary : Theme.foreground
                        font.family: Theme.fontFamily; font.pixelSize: root.expanded ? 19 : 16
                    }
                    Text {
                        visible: root.expanded || root.height >= 132
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: tile.modelData.label
                        color: Theme.on_surface_variant
                        font.family: Theme.fontFamily; font.pixelSize: 9
                    }
                }

                MouseArea {
                    id: tM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: Quickshell.execDetached(tile.modelData.cmd)
                }
            }
        }
    }
}
