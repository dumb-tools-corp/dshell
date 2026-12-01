import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

// Modular Wallpaper Picker Grid extracted from Launcher.qml.
// Includes a per-monitor target selector bar (All / per-output) and a crisp
// 3-column 16:9 thumbnail grid with ACTIVE badge, hover selection & keyboard scroll sync.
ColumnLayout {
    id: root

    property var items: []
    property int selectedIndex: 0
    property string targetMonitor: "" // "" = All monitors
    readonly property int cols: 3

    signal itemHovered(int index)
    signal itemActivated(var item, int actionIndex)
    signal targetMonitorSelected(string monitorName)

    function ensureVisible(idx) {
        if (idx >= 0 && idx < grid.count) {
            grid.positionViewAtIndex(idx, GridView.Contain);
        }
    }

    spacing: 6

    // Per-monitor wallpaper target strip + slideshow status chip
    RowLayout {
        Layout.fillWidth: true
        Layout.leftMargin: 4
        Layout.rightMargin: 4
        spacing: 6

        Text {
            text: "TARGET"
            color: Theme.outline
            font.family: Theme.fontFamily
            font.pixelSize: 9
            font.bold: true
            font.letterSpacing: 0.7
        }

        // "All" monitors chip
        Rectangle {
            readonly property bool sel: root.targetMonitor === ""
            width: allLbl.implicitWidth + 14
            height: 22
            radius: Config.cornerRadius
            color: sel ? Theme.primary : (allM.containsMouse ? Theme.surface_variant : Theme.alpha(Theme.surface_variant, 0.55))
            border.width: 1
            border.color: sel ? Theme.primary : Theme.outline_variant
            Text {
                id: allLbl; anchors.centerIn: parent
                text: "󰍺 All"
                color: parent.sel ? Theme.on_primary : Theme.foreground
                font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: parent.sel
            }
            MouseArea {
                id: allM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                onClicked: root.targetMonitorSelected("")
            }
        }

        // Individual connected monitors
        Repeater {
            model: Quickshell.screens
            delegate: Rectangle {
                id: monChip
                required property var modelData
                readonly property string monName: String(modelData && modelData.name || "")
                readonly property bool sel: root.targetMonitor === monName && monName.length > 0
                visible: monName.length > 0
                width: monLbl.implicitWidth + 14
                height: 22
                radius: Config.cornerRadius
                color: sel ? Theme.primary : (monM.containsMouse ? Theme.surface_variant : Theme.alpha(Theme.surface_variant, 0.55))
                border.width: 1
                border.color: sel ? Theme.primary : Theme.outline_variant
                Text {
                    id: monLbl; anchors.centerIn: parent
                    text: "󰍹 " + monChip.monName
                    color: monChip.sel ? Theme.on_primary : Theme.foreground
                    font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: monChip.sel
                }
                MouseArea {
                    id: monM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: root.targetMonitorSelected(monChip.monName)
                }
            }
        }

        Item { Layout.fillWidth: true }

        // Quick slideshow interval toggle pill
        Rectangle {
            readonly property bool active: (Number(Config.wallpaperSlideshowMinutes) || 0) > 0
            width: ssLbl.implicitWidth + 14
            height: 22
            radius: Config.cornerRadius
            color: active ? Theme.alpha(Theme.primary, 0.20) : (ssM.containsMouse ? Theme.surface_variant : "transparent")
            border.width: 1
            border.color: active ? Theme.primary : Theme.outline_variant
            Text {
                id: ssLbl; anchors.centerIn: parent
                text: parent.active
                    ? ("󰑐 " + (Config.wallpaperSlideshowMinutes >= 60 ? (Math.round(Config.wallpaperSlideshowMinutes / 60) + "h") : (Config.wallpaperSlideshowMinutes + "m")))
                    : "󰑐 Slideshow: Off"
                color: parent.active ? Theme.primary : Theme.on_surface_variant
                font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: parent.active
            }
            MouseArea {
                id: ssM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                onClicked: {
                    const steps = [0, 15, 30, 60, 180];
                    const cur = Number(Config.wallpaperSlideshowMinutes) || 0;
                    const idx = steps.indexOf(cur);
                    const next = steps[(idx + 1) % steps.length];
                    Config.set("wallpaperSlideshowMinutes", next);
                    Notify.status(next > 0 ? ("Wallpaper slideshow: every " + (next >= 60 ? (next / 60 + "h") : (next + "m"))) : "Wallpaper slideshow: Off");
                }
            }
        }
    }

    GridView {
        id: grid
        Layout.fillWidth: true
        Layout.fillHeight: true
        clip: true
        model: root.items
        boundsBehavior: Flickable.StopAtBounds
        cellWidth: Math.floor(width / root.cols)
        cellHeight: Math.round((cellWidth - 12) * (9.0 / 16.0)) + 30

        delegate: Item {
            id: wCell
            required property var modelData
            required property int index
            readonly property bool isSel: index === root.selectedIndex
            width: grid.cellWidth
            height: grid.cellHeight

            Rectangle {
                anchors.fill: parent
                anchors.margins: 4
                radius: 0
                color: wCell.isSel ? Theme.alpha(Theme.primary, 0.16) : Theme.alpha(Theme.surface_variant, 0.55)
                border.width: wCell.isSel ? 2 : 1
                border.color: wCell.isSel ? Theme.primary : Theme.outline_variant
                clip: true

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 3
                    spacing: 4

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        color: Theme.background
                        clip: true

                        Image {
                            anchors.fill: parent
                            source: (wCell.modelData.thumbPath || wCell.modelData.wallPath)
                                ? ("file://" + (wCell.modelData.thumbPath || wCell.modelData.wallPath))
                                : ""
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            cache: true
                            sourceSize.width: 320
                            sourceSize.height: 180
                        }

                        Rectangle {
                            visible: !!wCell.modelData.isActive
                            anchors.top: parent.top
                            anchors.right: parent.right
                            anchors.margins: 5
                            width: activeTag.implicitWidth + 10
                            height: 16
                            color: Theme.primary

                            Text {
                                id: activeTag
                                anchors.centerIn: parent
                                text: "ACTIVE"
                                color: Theme.on_primary
                                font.family: Theme.fontFamily
                                font.pixelSize: 9
                                font.bold: true
                            }
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        Layout.leftMargin: 4
                        Layout.rightMargin: 4
                        text: String(wCell.modelData.title || "")
                        elide: Text.ElideRight
                        color: wCell.isSel ? Theme.foreground : Theme.on_surface_variant
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        font.bold: wCell.isSel
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onEntered: root.itemHovered(wCell.index)
                    onClicked: (ev) => {
                        root.itemHovered(wCell.index);
                        const shift = (ev.modifiers & Qt.ShiftModifier) !== 0;
                        root.itemActivated(wCell.modelData, shift ? 1 : 0);
                    }
                    onDoubleClicked: {
                        root.itemHovered(wCell.index);
                        root.itemActivated(wCell.modelData, 1);
                    }
                }
            }
        }
    }
}
