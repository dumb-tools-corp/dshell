import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

WidgetFrame {
    id: root

    widgetId: "bookmarks"
    title: "QUICK LINKS"
    icon: "󰌷"
    minWidth: 225
    minHeight: 146
    maxWidth: 480
    maxHeight: 360
    compactWidth: 276
    compactHeight: 172
    expandedWidth: 360
    expandedHeight: 256

    readonly property var links: [
        { label: "dsearch Web UI",  sub: "127.0.0.1:17891", icon: "󰍉", url: "http://127.0.0.1:17891" },
        { label: "GitHub",          sub: "github.com",      icon: "󰊤", url: "https://github.com" },
        { label: "Arch Wiki",       sub: "wiki.archlinux",  icon: "󰣇", url: "https://wiki.archlinux.org" },
        { label: "YouTube",         sub: "youtube.com",     icon: "󰗃", url: "https://youtube.com" },
        { label: "Hacker News",     sub: "news.ycombinator",icon: "󰎕", url: "https://news.ycombinator.com" },
        { label: "Hyprland Wiki",   sub: "wiki.hyprland",   icon: "󰖲", url: "https://wiki.hyprland.org" }
    ]

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 10
        spacing: 5

        Repeater {
            model: root.links.slice(0, (root.expanded || root.isTall) ? 6 : 4)
            delegate: Rectangle {
                id: lRow
                required property var modelData
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 3
                color: lM.containsMouse ? Theme.alpha(Theme.primary, 0.16) : Theme.alpha(Theme.surface_variant, 0.56)
                border.width: 1; border.color: lM.containsMouse ? Theme.primary : Theme.outline_variant

                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: 9; anchors.rightMargin: 9; spacing: 8
                    Text { text: lRow.modelData.icon; color: Theme.primary; font.family: Theme.fontFamily; font.pixelSize: 14 }
                    Text { Layout.fillWidth: true; text: lRow.modelData.label; elide: Text.ElideRight; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall }
                    Text { visible: root.isWide; text: lRow.modelData.sub; color: Theme.outline; font.family: Theme.fontFamily; font.pixelSize: 9 }
                }

                MouseArea {
                    id: lM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: Quickshell.execDetached(["xdg-open", lRow.modelData.url])
                }
            }
        }
    }
}
