import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

WidgetFrame {
    id: root
    widgetId: "epoch"
    title: "UNIX EPOCH"
    icon: "󰔟"
    minWidth: 225; minHeight: 128; maxWidth: 440; maxHeight: 260
    compactWidth: 280; compactHeight: 146; expandedWidth: 360; expandedHeight: 214

    property double nowMs: Date.now()
    readonly property string secStr: String(Math.floor(nowMs / 1000))
    readonly property string isoStr: new Date(nowMs).toISOString()

    Timer { interval: 1000; running: root.visible && !ShellState.screenLocked; repeat: true; onTriggered: root.nowMs = Date.now() }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        Text {
            Layout.fillWidth: true
            text: root.secStr
            color: Theme.primary
            font.family: Theme.fontFamily; font.pixelSize: 22; font.bold: true
        }

        Text {
            Layout.fillWidth: true
            text: root.isoStr
            elide: Text.ElideRight
            color: Theme.on_surface_variant
            font.family: Theme.fontFamily; font.pixelSize: 10
        }

        RowLayout {
            Layout.fillWidth: true; spacing: 6
            Repeater {
                model: [{ l: "Copy Secs", k: "sec" }, { l: "Copy MS", k: "ms" }, { l: "Copy ISO", k: "iso" }]
                delegate: Rectangle {
                    id: cpB
                    required property var modelData
                    Layout.fillWidth: true; height: 24; radius: 4
                    color: cM.containsMouse ? Theme.primary : Theme.alpha(Theme.surface_variant, 0.72)
                    border.width: 1; border.color: Theme.outline_variant
                    Text { anchors.centerIn: parent; text: cpB.modelData.l; color: cM.containsMouse ? Theme.on_primary : Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true }
                    MouseArea {
                        id: cM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            const v = cpB.modelData.k === "sec" ? root.secStr : (cpB.modelData.k === "ms" ? String(Math.floor(root.nowMs)) : root.isoStr);
                            Quickshell.execDetached(["wl-copy", v]);
                            Notify.status("Copied " + v);
                        }
                    }
                }
            }
        }
    }
}
