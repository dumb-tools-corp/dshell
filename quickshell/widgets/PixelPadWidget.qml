import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

WidgetFrame {
    id: root
    widgetId: "pixelpad"
    title: "PIXEL PAD 8×8"
    icon: "󰏘"
    minWidth: 220; minHeight: 230; maxWidth: 420; maxHeight: 440
    compactWidth: 256; compactHeight: 266; expandedWidth: 324; expandedHeight: 332

    readonly property var swatches: [Theme.primary, Theme.secondary, Theme.success, Theme.warning, Theme.error, Theme.foreground]
    property int brushIdx: 0

    property var pixels: {
        const saved = Config.getWidgetData("pixelpad_grid", null);
        if (Array.isArray(saved) && saved.length === 64) return saved;
        // Default tiny smiley sprite
        const g = new Array(64).fill(-1);
        const pts = [18, 21, 33, 38, 42, 43, 44, 45];
        for (let i = 0; i < pts.length; i++) g[pts[i]] = 0;
        return g;
    }

    function paintPixel(idx) {
        const next = pixels.slice();
        next[idx] = (next[idx] === brushIdx) ? -1 : brushIdx;
        pixels = next;
        Config.setWidgetData("pixelpad_grid", next);
    }

    function clearPad() {
        const next = new Array(64).fill(-1);
        pixels = next;
        Config.setWidgetData("pixelpad_grid", next);
    }

    headerActions: [
        Rectangle {
            width: 20; height: 20; radius: 3; anchors.verticalCenter: parent.verticalCenter
            color: clM.containsMouse ? Theme.alpha(Theme.error, 0.2) : "transparent"
            Text { anchors.centerIn: parent; text: "󰆴"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 11 }
            MouseArea { id: clM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.clearPad() }
        }
    ]

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 10
        spacing: 8

        GridLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            columns: 8
            columnSpacing: 2
            rowSpacing: 2

            Repeater {
                model: 64
                delegate: Rectangle {
                    id: px
                    required property int index
                    readonly property int val: Number(root.pixels[index])
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: 2
                    color: val >= 0 && val < root.swatches.length ? root.swatches[val] : Theme.alpha(Theme.surface_variant, 0.55)
                    border.width: 1
                    border.color: Theme.alpha(Theme.outline_variant, 0.45)

                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.paintPixel(px.index) }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            Repeater {
                model: root.swatches.length
                delegate: Rectangle {
                    id: sw
                    required property int index
                    Layout.fillWidth: true
                    height: 18; radius: 4
                    color: root.swatches[index]
                    border.width: root.brushIdx === index ? 2 : 1
                    border.color: root.brushIdx === index ? Theme.foreground : Theme.outline_variant
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.brushIdx = sw.index }
                }
            }
        }
    }
}
