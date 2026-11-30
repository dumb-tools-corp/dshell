import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

WidgetFrame {
    id: root
    widgetId: "tally"
    title: "TALLY COUNTERS"
    icon: "󰐕"
    minWidth: 225; minHeight: 152; maxWidth: 440; maxHeight: 320
    compactWidth: 280; compactHeight: 176; expandedWidth: 360; expandedHeight: 256

    readonly property var names: {
        const d = Config.desktopWidgetData && Config.desktopWidgetData["tally_cfg"];
        const raw = (d && d.names) ? String(d.names) : "Coffees, Pull-ups, Bugs Fixed";
        const arr = raw.split(",").map(s => s.trim()).filter(s => s.length > 0);
        return [arr[0] || "Counter 1", arr[1] || "Counter 2", arr[2] || "Counter 3"];
    }

    property var counts: {
        const saved = Config.getWidgetData("tally_vals", null);
        return (Array.isArray(saved) && saved.length === 3) ? saved : [0, 0, 0];
    }

    function bump(idx, delta) {
        const next = counts.slice();
        next[idx] = Math.max(0, (Number(next[idx]) || 0) + delta);
        counts = next;
        Config.setWidgetData("tally_vals", next);
    }

    function resetAll() {
        counts = [0, 0, 0];
        Config.setWidgetData("tally_vals", [0, 0, 0]);
    }

    headerActions: [
        Rectangle {
            width: 20; height: 20; radius: 3; anchors.verticalCenter: parent.verticalCenter
            color: rM.containsMouse ? Theme.surface_variant : "transparent"
            Text { anchors.centerIn: parent; text: "󰑐"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 11 }
            MouseArea { id: rM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.resetAll() }
        }
    ]

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 10
        spacing: 6

        Repeater {
            model: 3
            delegate: Rectangle {
                id: tRow
                required property int index
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 4
                color: Theme.alpha(Theme.surface_variant, 0.58)
                border.width: 1; border.color: Theme.outline_variant

                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 8; spacing: 8
                    Text { Layout.fillWidth: true; text: root.names[tRow.index]; elide: Text.ElideRight; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 11; font.bold: true }
                    Rectangle {
                        width: 24; height: 24; radius: 4; color: mM.containsMouse ? Theme.surface_variant : Theme.surface; border.width: 1; border.color: Theme.outline_variant
                        Text { anchors.centerIn: parent; text: "-"; color: Theme.foreground; font.bold: true }
                        MouseArea { id: mM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.bump(tRow.index, -1) }
                    }
                    Text {
                        Layout.preferredWidth: 32; horizontalAlignment: Text.AlignHCenter
                        text: String(root.counts[tRow.index] || 0)
                        color: Theme.primary; font.family: Theme.fontFamily; font.pixelSize: 14; font.bold: true
                    }
                    Rectangle {
                        width: 24; height: 24; radius: 4; color: pM.containsMouse ? Theme.primary : Theme.alpha(Theme.primary, 0.22); border.width: 1; border.color: Theme.primary
                        Text { anchors.centerIn: parent; text: "+"; color: pM.containsMouse ? Theme.on_primary : Theme.foreground; font.bold: true }
                        MouseArea { id: pM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.bump(tRow.index, 1) }
                    }
                }
            }
        }
    }
}
