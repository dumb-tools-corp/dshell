import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

WidgetFrame {
    id: root
    widgetId: "goalring"
    title: "GOAL RING"
    icon: "󰓾"
    minWidth: 210; minHeight: 168; maxWidth: 420; maxHeight: 360
    compactWidth: 244; compactHeight: 190; expandedWidth: 310; expandedHeight: 260

    readonly property var cfg: {
        const d = Config.desktopWidgetData && Config.desktopWidgetData["goalring_cfg"];
        return (d && typeof d === "object") ? d : ({ label: "Daily Commits", target: 10, step: 1, unit: "done" });
    }
    readonly property string goalLabel: String(cfg.label || "Daily Commits")
    readonly property int targetVal: Math.max(1, parseInt(cfg.target) || 10)
    readonly property int stepVal: Math.max(1, parseInt(cfg.step) || 1)
    readonly property string unitText: String(cfg.unit || "done")

    property int currentVal: Math.max(0, parseInt(Config.getWidgetData("goalring_val", 0)) || 0)
    readonly property real progress: Math.min(1, currentVal / targetVal)

    function adjust(delta) {
        currentVal = Math.max(0, currentVal + delta);
        Config.setWidgetData("goalring_val", currentVal);
        ringCanvas.requestPaint();
    }

    onProgressChanged: ringCanvas.requestPaint()

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        Text {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            text: root.goalLabel
            elide: Text.ElideRight
            color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true
        }

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            Canvas {
                id: ringCanvas
                anchors.centerIn: parent
                width: Math.max(64, Math.min(parent.width, parent.height))
                height: width
                onPaint: {
                    const ctx = getContext("2d");
                    ctx.clearRect(0, 0, width, height);
                    const cx = width / 2, cy = height / 2, r = width / 2 - 7;
                    ctx.lineWidth = 6;
                    ctx.lineCap = "round";
                    ctx.strokeStyle = Theme.outline_variant;
                    ctx.beginPath();
                    ctx.arc(cx, cy, r, 0, Math.PI * 2);
                    ctx.stroke();

                    if (root.progress > 0) {
                        ctx.strokeStyle = root.progress >= 1 ? Theme.success : Theme.primary;
                        ctx.beginPath();
                        ctx.arc(cx, cy, r, -Math.PI / 2, -Math.PI / 2 + Math.PI * 2 * root.progress);
                        ctx.stroke();
                    }
                }
                Component.onCompleted: requestPaint()
            }

            Column {
                anchors.centerIn: parent
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: root.currentVal + "/" + root.targetVal
                    color: root.progress >= 1 ? Theme.success : Theme.foreground
                    font.family: Theme.fontFamily; font.pixelSize: 15; font.bold: true
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Math.round(root.progress * 100) + "% " + root.unitText
                    color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 9
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            Rectangle {
                Layout.fillWidth: true; height: 24; radius: 4
                color: mBtn.containsMouse ? Theme.surface_variant : "transparent"
                border.width: 1; border.color: Theme.outline_variant
                Text { anchors.centerIn: parent; text: "-" + root.stepVal; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true }
                MouseArea { id: mBtn; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.adjust(-root.stepVal) }
            }
            Rectangle {
                Layout.fillWidth: true; height: 24; radius: 4
                color: pBtn.containsMouse ? Theme.primary : Theme.alpha(Theme.primary, 0.2)
                border.width: 1; border.color: Theme.primary
                Text { anchors.centerIn: parent; text: "+" + root.stepVal; color: pBtn.containsMouse ? Theme.on_primary : Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true }
                MouseArea { id: pBtn; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.adjust(root.stepVal) }
            }
            Rectangle {
                width: 28; height: 24; radius: 4
                color: rBtn.containsMouse ? Theme.surface_variant : "transparent"
                border.width: 1; border.color: Theme.outline_variant
                Text { anchors.centerIn: parent; text: "󰑐"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 11 }
                MouseArea { id: rBtn; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.adjust(-root.currentVal) }
            }
        }
    }
}
