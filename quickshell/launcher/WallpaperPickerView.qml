import QtQuick
import QtQuick.Layouts
import ".."

// Modular Wallpaper Picker Grid extracted from Launcher.qml.
// Preserves the exact 3-column 16:9 thumbnail grid, ACTIVE badge,
// hover selection, Shift+click / double-click apply-and-close, and keyboard scroll sync.
GridView {
    id: grid

    property var items: []
    property int selectedIndex: 0
    readonly property int cols: 3

    signal itemHovered(int index)
    signal itemActivated(var item, int actionIndex)

    function ensureVisible(idx) {
        if (idx >= 0 && idx < count) {
            positionViewAtIndex(idx, GridView.Contain);
        }
    }

    clip: true
    model: items
    boundsBehavior: Flickable.StopAtBounds
    cellWidth: Math.floor(width / cols)
    cellHeight: Math.round((cellWidth - 12) * (9.0 / 16.0)) + 30

    delegate: Item {
        id: wCell
        required property var modelData
        required property int index
        readonly property bool isSel: index === grid.selectedIndex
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
                onEntered: grid.itemHovered(wCell.index)
                onClicked: (ev) => {
                    grid.itemHovered(wCell.index);
                    const shift = (ev.modifiers & Qt.ShiftModifier) !== 0;
                    grid.itemActivated(wCell.modelData, shift ? 1 : 0);
                }
                onDoubleClicked: {
                    grid.itemHovered(wCell.index);
                    grid.itemActivated(wCell.modelData, 1);
                }
            }
        }
    }
}
