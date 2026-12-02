import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

WidgetFrame {
    id: root
    widgetId: "zencard"
    title: "ZEN MANTRA"
    icon: "󱅻"
    minWidth: 225; minHeight: 120; maxWidth: 520; maxHeight: 300
    compactWidth: 288; compactHeight: 146; expandedWidth: 380; expandedHeight: 214

    readonly property var cfg: {
        const d = Config.desktopWidgetData && Config.desktopWidgetData["zencard_cfg"];
        return (d && typeof d === "object") ? d : ({ mantra: "Ship small. Think deep.", subtitle: "ONE THING AT A TIME" });
    }
    readonly property string mantra: String(cfg.mantra || "Ship small. Think deep.")
    readonly property string subtitle: String(cfg.subtitle || "ONE THING AT A TIME")

    property bool pulseHigh: false
    Timer { interval: 2800; running: root.visible && root.isStackTop; repeat: true; onTriggered: root.pulseHigh = !root.pulseHigh }

    Item {
        anchors.fill: parent
        anchors.margins: 14

        Rectangle {
            anchors.fill: parent
            radius: 6
            color: Theme.alpha(Theme.primary, root.pulseHigh ? 0.11 : 0.04)
            border.width: 1
            border.color: Theme.alpha(Theme.primary, root.pulseHigh ? 0.55 : 0.22)
            Behavior on color { ColorAnimation { duration: 2400; easing.type: Easing.InOutSine } }
            Behavior on border.color { ColorAnimation { duration: 2400; easing.type: Easing.InOutSine } }

            Column {
                anchors.centerIn: parent
                width: parent.width - 24
                spacing: 8

                Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    text: root.mantra
                    color: Theme.foreground
                    font.family: Theme.fontFamily
                    font.pixelSize: root.expanded ? 20 : 16
                    font.bold: true
                }

                Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: root.subtitle
                    color: Theme.primary
                    font.family: Theme.fontFamily
                    font.pixelSize: 9
                    font.bold: true
                    font.letterSpacing: 2.2
                }
            }
        }
    }
}
