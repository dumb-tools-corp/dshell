import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

WidgetFrame {
    id: root

    widgetId: "countdown"
    title: "COUNTDOWN"
    icon: "󱎫"
    minWidth: 230
    minHeight: 126
    maxWidth: 460
    maxHeight: 300
    compactWidth: 276
    compactHeight: 138
    expandedWidth: 350
    expandedHeight: 230

    readonly property var cfg: {
        const d = Config.desktopWidgetData && Config.desktopWidgetData["countdown"];
        if (d && d.targetIso) return d;
        const yr = new Date().getFullYear() + 1;
        return { label: "New Year " + yr, targetIso: yr + "-01-01" };
    }
    property date now: new Date()

    readonly property real targetMs: {
        const t = Date.parse(String(cfg.targetIso || "") + "T00:00:00");
        return isNaN(t) ? (Date.now() + 86400000) : t;
    }
    readonly property int diffSecs: Math.max(0, Math.floor((targetMs - now.getTime()) / 1000))
    readonly property int days: Math.floor(diffSecs / 86400)
    readonly property int hours: Math.floor((diffSecs % 86400) / 3600)
    readonly property int mins: Math.floor((diffSecs % 3600) / 60)
    readonly property int secs: diffSecs % 60
    wantsKeyboardFocus: lblIn.activeFocus || dateIn.activeFocus || targetEditorHover.hovered || dateEditorHover.hovered

    function releaseFocus() {
        lblIn.focus = false;
        dateIn.focus = false;
    }

    function saveTarget() {
        const lbl = lblIn.text.trim() || "Target";
        const iso = dateIn.text.trim();
        if (!/^\d{4}-\d{2}-\d{2}$/.test(iso)) return;
        Config.setWidgetData("countdown", { label: lbl, targetIso: iso });
    }

    Timer {
        interval: 1000
        running: root.visible && !ShellState.screenLocked
        repeat: true
        onTriggered: root.now = new Date()
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        Text {
            Layout.fillWidth: true
            text: String(root.cfg.label || "Target")
            elide: Text.ElideRight
            color: Theme.primary
            font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            Repeater {
                model: [
                    { v: String(root.days), u: "D" },
                    { v: String(root.hours).padStart(2, "0"), u: "H" },
                    { v: String(root.mins).padStart(2, "0"), u: "M" },
                    { v: String(root.secs).padStart(2, "0"), u: "S" }
                ]
                delegate: Rectangle {
                    required property var modelData
                    Layout.fillWidth: true
                    height: 46; radius: 4
                    color: Theme.alpha(Theme.surface_variant, 0.72)
                    border.width: 1; border.color: Theme.outline_variant
                    Column {
                        anchors.centerIn: parent
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: parent.parent.modelData.v
                            color: Theme.foreground
                            font.family: Theme.fontFamily; font.pixelSize: 18; font.bold: true
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: parent.parent.modelData.u
                            color: Theme.outline
                            font.family: Theme.fontFamily; font.pixelSize: 9
                        }
                    }
                }
            }
        }

        // Inline target editor when expanded
        ColumnLayout {
            visible: root.expanded || root.isTall
            Layout.fillWidth: true
            spacing: 5
            Rectangle { Layout.fillWidth: true; height: 1; color: Theme.outline_variant }
            RowLayout {
                Layout.fillWidth: true; spacing: 6
                Rectangle {
                    Layout.fillWidth: true; height: 24; radius: 3; color: Theme.surface_variant; border.width: 1; border.color: Theme.outline_variant
                    HoverHandler { id: targetEditorHover }
                    TextInput {
                        id: lblIn; anchors.fill: parent; anchors.margins: 5; verticalAlignment: Text.AlignVCenter
                        text: String(root.cfg.label || ""); color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10
                        onAccepted: root.saveTarget()
                        Keys.onEscapePressed: lblIn.focus = false
                    }
                }
                Rectangle {
                    Layout.preferredWidth: 88; height: 24; radius: 3; color: Theme.surface_variant; border.width: 1; border.color: Theme.outline_variant
                    HoverHandler { id: dateEditorHover }
                    TextInput {
                        id: dateIn; anchors.fill: parent; anchors.margins: 5; verticalAlignment: Text.AlignVCenter
                        text: String(root.cfg.targetIso || ""); color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10
                        onAccepted: root.saveTarget()
                        Keys.onEscapePressed: dateIn.focus = false
                    }
                }
                Rectangle {
                    width: 40; height: 24; radius: 3; color: svM.containsMouse ? Theme.primary : Theme.surface_variant; border.width: 1; border.color: Theme.outline_variant
                    Text { anchors.centerIn: parent; text: "Set"; color: svM.containsMouse ? Theme.on_primary : Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10 }
                    MouseArea { id: svM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.saveTarget() }
                }
            }
        }
    }
}
