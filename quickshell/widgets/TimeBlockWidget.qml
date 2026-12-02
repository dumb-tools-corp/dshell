import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

WidgetFrame {
    id: root
    widgetId: "timeblock"
    title: "TIMEBLOCKER"
    icon: "󰔠"
    minWidth: 230; minHeight: 160; maxWidth: 480; maxHeight: 460
    compactWidth: 290; compactHeight: 196; expandedWidth: 376; expandedHeight: 310

    readonly property var cfg: {
        const d = Config.desktopWidgetData && Config.desktopWidgetData["timeblock_cfg"];
        return (d && typeof d === "object") ? d : ({ startHour: 8, endHour: 20 });
    }
    readonly property int startH: {
        const v = (cfg.startHour !== undefined && cfg.startHour !== null && cfg.startHour !== "") ? parseInt(cfg.startHour) : 8;
        return Math.max(0, Math.min(18, isNaN(v) ? 8 : v));
    }
    readonly property int endH: {
        const v = (cfg.endHour !== undefined && cfg.endHour !== null && cfg.endHour !== "") ? parseInt(cfg.endHour) : 20;
        return Math.max(startH + 2, Math.min(23, isNaN(v) ? 20 : v));
    }

    property date now: new Date()
    property var blocks: {
        const saved = Config.getWidgetData("timeblock_slots", null);
        return (saved && typeof saved === "object") ? saved : ({});
    }

    readonly property var hours: {
        const arr = [];
        for (let h = startH; h <= endH; h++) arr.push(h);
        return arr;
    }

    function toggleSlot(h) {
        const key = Qt.formatDate(now, "yyyy-MM-dd") + "-" + h;
        const next = Object.assign({}, blocks);
        const cur = Number(next[key]) || 0;
        next[key] = (cur + 1) % 3; // 0=Free, 1=Deep Work, 2=Meeting/Break
        blocks = next;
        Config.setWidgetData("timeblock_slots", next);
    }

    function slotState(h) {
        const key = Qt.formatDate(now, "yyyy-MM-dd") + "-" + h;
        return Number(blocks[key]) || 0;
    }

    Timer { interval: 30000; running: root.visible && root.isStackTop; repeat: true; onTriggered: root.now = new Date() }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 10
        spacing: 6

        RowLayout {
            Layout.fillWidth: true
            Text { text: "Click slot: Focus / Break"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 9 }
            Item { Layout.fillWidth: true }
            Text { text: Qt.formatTime(root.now, "HH:mm"); color: Theme.primary; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true }
        }

        ListView {
            id: slotList
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 4
            model: root.hours
            Component.onCompleted: {
                const idx = root.hours.indexOf(root.now.getHours());
                if (idx >= 0) positionViewAtIndex(idx, ListView.Center);
            }
            delegate: Rectangle {
                id: hRow
                required property int modelData
                readonly property int st: root.slotState(modelData)
                readonly property bool isNow: root.now.getHours() === modelData

                width: ListView.view.width
                height: 24
                radius: 3
                color: st === 1 ? Theme.alpha(Theme.primary, 0.24)
                     : (st === 2 ? Theme.alpha(Theme.secondary, 0.22) : Theme.alpha(Theme.surface_variant, 0.45))
                border.width: 1
                border.color: isNow ? Theme.primary : (st > 0 ? Theme.outline : Theme.outline_variant)

                // Live minute progress strip inside the active hour
                Rectangle {
                    visible: hRow.isNow
                    anchors.left: parent.left
                    anchors.bottom: parent.bottom
                    height: 2
                    radius: 1
                    width: parent.width * Math.max(0.04, Math.min(1, root.now.getMinutes() / 60.0))
                    color: Theme.primary
                }

                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8; spacing: 8
                    Text {
                        text: String(hRow.modelData).padStart(2, "0") + ":00"
                        color: hRow.isNow ? Theme.primary : Theme.on_surface_variant
                        font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: hRow.isNow
                    }
                    Rectangle { width: 1; height: 12; color: Theme.outline_variant }
                    Text {
                        Layout.fillWidth: true
                        text: hRow.st === 1 ? "Deep Work" : (hRow.st === 2 ? "Meeting / Break" : "Open")
                        color: hRow.st === 1 ? Theme.foreground : (hRow.st === 2 ? Theme.secondary : Theme.outline)
                        font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: hRow.st === 1
                    }
                    Rectangle {
                        visible: hRow.isNow
                        width: 6; height: 6; radius: 3; color: Theme.primary
                    }
                }

                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.toggleSlot(hRow.modelData) }
            }
        }
    }
}
