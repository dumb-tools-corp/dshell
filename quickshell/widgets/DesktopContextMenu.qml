import QtQuick
import ".."

// Modular Right-Click Desktop Context Menu extracted from Desktop.qml.
Rectangle {
    id: menu

    property int undoCount: 0
    property bool hasStacks: false

    signal addFolderRequested()
    signal pasteFolderRequested()
    signal undoRequested()
    signal equalizeStacksRequested()
    signal unstackAllRequested()
    signal pickerRequested()
    signal toggleAutoHideRequested()
    signal wallpaperRequested()
    signal openConfigRequested()

    z: 9999
    width: 256
    height: menuColumn.implicitHeight + 18
    radius: Theme.popupRadius
    color: Theme.surface
    border.width: Theme.popupBorderWidth
    border.color: Theme.popupBorderColor

    Column {
        id: menuColumn
        anchors.fill: parent
        anchors.margins: 8
        spacing: 3

        Text {
            text: "DESKTOP"
            leftPadding: 10
            topPadding: 7
            bottomPadding: 7
            color: Theme.on_surface_variant
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            font.bold: true
        }

        Rectangle {
            width: parent.width
            height: 36
            radius: Config.cornerRadius
            color: addFolderAction.containsMouse ? Theme.alpha(Theme.primary, 0.18) : "transparent"
            Text {
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                anchors.leftMargin: 10
                text: "󰉋  Add folder to Desktop…"
                color: Theme.primary
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSize
                font.bold: true
            }
            MouseArea {
                id: addFolderAction
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: menu.addFolderRequested()
            }
        }

        Rectangle {
            width: parent.width
            height: 36
            radius: Config.cornerRadius
            color: pasteFolderAction.containsMouse ? Theme.surface_variant : "transparent"
            Text {
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                anchors.leftMargin: 10
                text: "󰅌  Paste folder to Desktop"
                color: Theme.foreground
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSize
            }
            MouseArea {
                id: pasteFolderAction
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: menu.pasteFolderRequested()
            }
        }

        Rectangle {
            width: parent.width
            height: 1
            color: Theme.outline_variant
        }

        Rectangle {
            visible: menu.undoCount > 0
            width: parent.width
            height: 36
            radius: Config.cornerRadius
            color: undoCtxAction.containsMouse ? Theme.surface_variant : "transparent"
            Text {
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                anchors.leftMargin: 10
                text: "󰕌  Undo layout (" + menu.undoCount + ")"
                color: Theme.warning
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSize
                font.bold: true
            }
            MouseArea {
                id: undoCtxAction
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: menu.undoRequested()
            }
        }

        Rectangle {
            visible: menu.hasStacks
            width: parent.width
            height: 36
            radius: Config.cornerRadius
            color: eqStackAction.containsMouse ? Theme.surface_variant : "transparent"
            Text {
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                anchors.leftMargin: 10
                text: "󰓩  Equalize stack sizes"
                color: Theme.foreground
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSize
            }
            MouseArea {
                id: eqStackAction
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: menu.equalizeStacksRequested()
            }
        }

        Rectangle {
            visible: menu.hasStacks
            width: parent.width
            height: 36
            radius: Config.cornerRadius
            color: unstackAllAction.containsMouse ? Theme.surface_variant : "transparent"
            Text {
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                anchors.leftMargin: 10
                text: "󰓪  Unstack all widgets"
                color: Theme.foreground
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSize
            }
            MouseArea {
                id: unstackAllAction
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: menu.unstackAllRequested()
            }
        }

        Rectangle {
            width: parent.width
            height: 36
            radius: Config.cornerRadius
            color: pickerAction.containsMouse ? Theme.surface_variant : "transparent"
            Text {
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                anchors.leftMargin: 10
                text: "󰕮  Customize widgets…"
                color: Theme.foreground
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSize
            }
            MouseArea {
                id: pickerAction
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: menu.pickerRequested()
            }
        }

        Rectangle {
            width: parent.width
            height: 36
            radius: Config.cornerRadius
            color: autoHideAction.containsMouse ? Theme.surface_variant : "transparent"
            Text {
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                anchors.leftMargin: 10
                text: Config.autoHideBar ? "󰘕  Pin top bar" : "󰘔  Auto-hide top bar"
                color: Theme.foreground
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSize
            }
            MouseArea {
                id: autoHideAction
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: menu.toggleAutoHideRequested()
            }
        }

        Rectangle {
            width: parent.width
            height: 1
            color: Theme.outline_variant
        }

        Rectangle {
            width: parent.width
            height: 36
            radius: Config.cornerRadius
            color: wallpaperAction.containsMouse ? Theme.surface_variant : "transparent"
            Text {
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                anchors.leftMargin: 10
                text: "󰸉  Change wallpaper…"
                color: Theme.foreground
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSize
            }
            MouseArea {
                id: wallpaperAction
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: menu.wallpaperRequested()
            }
        }

        Rectangle {
            width: parent.width
            height: 36
            radius: Config.cornerRadius
            color: configAction.containsMouse ? Theme.surface_variant : "transparent"
            Text {
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                anchors.leftMargin: 10
                text: "󰒓  Open Quickshell config"
                color: Theme.foreground
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSize
            }
            MouseArea {
                id: configAction
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: menu.openConfigRequested()
            }
        }
    }
}
