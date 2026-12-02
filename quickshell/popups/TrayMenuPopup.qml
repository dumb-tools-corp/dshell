import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import ".."

// Right-click menu for system tray items with a "Never Show in Tray" option
// (hidden apps can be restored from General Settings).
PopupBase {
    id: root

    popupName: "traymenu"
    popupGravity: Edges.Bottom
    implicitWidth: 252
    implicitHeight: 476

    mask: Region {
        item: surfaceCard
    }

    property var stack: []

    readonly property var trayItem: parentBar ? parentBar.trayItem : null
    readonly property string appKey: trayItem ? String(trayItem.id || trayItem.title || "").trim() : ""
    readonly property string appLabel: trayItem ? String(trayItem.title || trayItem.id || "App").trim() : "App"
    readonly property var current: stack.length > 0 ? stack[stack.length - 1]
                                   : (trayItem && trayItem.hasMenu ? trayItem.menu : null)

    onTrayItemChanged: if (stack.length > 0) stack = []
    onOpenChanged: if (!open && stack.length > 0) stack = []

    QsMenuOpener {
        id: opener
        menu: root.current
    }

    PopupSurface {
        id: surfaceCard
        animProgress: root.animProgress
        surfaceHeight: Math.max(46, Math.min(list.implicitHeight, 460) + 16)
        animateHeight: root.open && root._animShown
        clip: true

        Flickable {
            id: flick
            anchors.fill: parent
            anchors.margins: 8
            clip: true
            contentWidth: width
            contentHeight: list.implicitHeight
            boundsBehavior: Flickable.StopAtBounds

            ColumnLayout {
                id: list
                width: flick.width
                spacing: 2

                // Back row when inside a submenu
                Rectangle {
                    visible: root.stack.length > 0
                    Layout.fillWidth: true
                    implicitHeight: 30
                    radius: Config.cornerRadius
                    color: backMouse.containsMouse ? Theme.alpha(Theme.foreground, 0.10) : "transparent"

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.leftMargin: 10
                        text: "‹  Back"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSize
                        color: Theme.on_surface_variant
                    }
                    MouseArea {
                        id: backMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: root.stack = root.stack.slice(0, -1)
                    }
                }

                Repeater {
                    model: root.current ? opener.children : []

                    delegate: Item {
                        id: row
                        required property var modelData
                        readonly property var e: modelData

                        Layout.fillWidth: true
                        implicitHeight: e.isSeparator ? 9 : 30

                        Rectangle {
                            visible: row.e.isSeparator
                            anchors.centerIn: parent
                            width: parent.width - 8
                            height: 1
                            color: Theme.outline_variant
                        }

                        Rectangle {
                            visible: !row.e.isSeparator
                            anchors.fill: parent
                            radius: Config.cornerRadius
                            color: (rowMouse.containsMouse && row.e.enabled)
                                   ? Theme.alpha(Theme.foreground, 0.10) : "transparent"

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 8
                                anchors.rightMargin: 8
                                spacing: 8

                                Text {
                                    visible: row.e.buttonType !== QsMenuButtonType.None
                                    Layout.preferredWidth: 14
                                    horizontalAlignment: Text.AlignHCenter
                                    text: row.e.buttonType === QsMenuButtonType.RadioButton
                                          ? (row.e.checkState === Qt.Checked ? "●" : "○")
                                          : (row.e.checkState === Qt.Checked ? "✓" : "☐")
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeSmall
                                    color: row.e.checkState === Qt.Checked ? Theme.primary : Theme.outline
                                }
                                IconImage {
                                    visible: row.e.icon !== ""
                                    implicitSize: 16
                                    source: row.e.icon
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: row.e.text
                                    elide: Text.ElideRight
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSize
                                    color: row.e.enabled ? Theme.foreground : Theme.outline
                                }
                                Text {
                                    visible: row.e.hasChildren
                                    text: "›"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSize
                                    color: Theme.on_surface_variant
                                }
                            }

                            MouseArea {
                                id: rowMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                enabled: !row.e.isSeparator && row.e.enabled
                                onClicked: {
                                    if (row.e.hasChildren) {
                                        root.stack = root.stack.concat([row.e]);
                                    } else {
                                        row.e.triggered();
                                        root.dismiss();
                                    }
                                }
                            }
                        }
                    }
                }

                // Divider before tray visibility action
                Rectangle {
                    visible: root.stack.length === 0 && root.current !== null && root.appKey.length > 0
                    Layout.fillWidth: true
                    Layout.topMargin: 4
                    Layout.bottomMargin: 4
                    height: 1
                    color: Theme.outline_variant
                }

                // Hide App from Tray permanently (restorable in General Settings)
                Rectangle {
                    visible: root.stack.length === 0 && root.appKey.length > 0
                    Layout.fillWidth: true
                    implicitHeight: 30
                    radius: Config.cornerRadius
                    color: hideMouse.containsMouse ? Theme.alpha(Theme.error, 0.18) : "transparent"

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        spacing: 8

                        Text {
                            text: "󰈉"
                            font.family: Theme.fontFamily
                            font.pixelSize: 13
                            color: Theme.error
                        }
                        Text {
                            Layout.fillWidth: true
                            text: "Never Show in Tray"
                            elide: Text.ElideRight
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                            color: hideMouse.containsMouse ? Theme.error : Theme.on_surface_variant
                        }
                    }

                    MouseArea {
                        id: hideMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            Config.hideTrayApp(root.appKey);
                            Notify.status("Hidden " + root.appLabel + " from system tray");
                            root.dismiss();
                        }
                    }
                }
            }
        }
    }
}
