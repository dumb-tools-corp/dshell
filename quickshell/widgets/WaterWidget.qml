import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

WidgetFrame {
    id: root

    widgetId: "water"
    title: "HYDRATION"
    icon: "󰖌"
    minWidth: 215
    minHeight: 140
    maxWidth: 420
    maxHeight: 300
    compactWidth: 252
    compactHeight: 156
    expandedWidth: 320
    expandedHeight: 230

    readonly property int goal: {
        const g = Config.desktopWidgetData && Config.desktopWidgetData["water_goal"];
        return Math.max(1, Math.min(20, Number(g) || 8));
    }
    property date currentDate: new Date()
    readonly property string todayKey: Qt.formatDate(currentDate, "yyyy-MM-dd")
    property int glasses: 0

    function syncToday() {
        const saved = Config.getWidgetData("water", null);
        glasses = (saved && saved.date === todayKey) ? Math.max(0, Number(saved.count) || 0) : 0;
    }

    onTodayKeyChanged: syncToday()
    Component.onCompleted: syncToday()

    Timer {
        interval: 60000; running: root.visible; repeat: true
        onTriggered: {
            const d = new Date();
            if (d.getDate() !== root.currentDate.getDate() || d.getMonth() !== root.currentDate.getMonth()) root.currentDate = d;
        }
    }

    function setGlasses(n) {
        const next = Math.max(0, Math.min(20, n));
        glasses = next;
        Config.setWidgetData("water", { date: todayKey, count: next });
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        RowLayout {
            Layout.fillWidth: true; spacing: 10
            Text { text: "󰖌"; color: Theme.color6; font.family: Theme.fontFamily; font.pixelSize: 28 }
            ColumnLayout {
                Layout.fillWidth: true; spacing: 1
                Text {
                    text: root.glasses + " / " + root.goal + " glasses"
                    color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 15; font.bold: true
                }
                Text {
                    text: (root.glasses * 250) + " ml  ·  " + Math.min(100, Math.round((root.glasses / root.goal) * 100)) + "%"
                    color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 10
                }
            }
        }

        // Visual fill meter
        Rectangle {
            Layout.fillWidth: true; height: 10; radius: 5; color: Theme.surface_variant; clip: true
            Rectangle {
                width: parent.width * Math.min(1, root.glasses / root.goal)
                height: parent.height; radius: 5
                color: root.glasses >= root.goal ? Theme.success : Theme.color6
                Behavior on width { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
            }
        }

        RowLayout {
            Layout.fillWidth: true; spacing: 6
            Rectangle {
                width: 34; height: 26; radius: 4
                color: mM.containsMouse ? Theme.surface_variant : Theme.alpha(Theme.surface_variant, 0.55)
                border.width: 1; border.color: Theme.outline_variant
                Text { anchors.centerIn: parent; text: "−"; color: Theme.foreground; font.bold: true }
                MouseArea { id: mM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.setGlasses(root.glasses - 1) }
            }
            Rectangle {
                Layout.fillWidth: true; height: 26; radius: 4
                color: pM.containsMouse ? Theme.color6 : Theme.alpha(Theme.color6, 0.22)
                border.width: 1; border.color: Theme.color6
                Text { anchors.centerIn: parent; text: "+ 1 Glass (250ml)"; color: pM.containsMouse ? Theme.on_primary : Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true }
                MouseArea { id: pM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.setGlasses(root.glasses + 1) }
            }
            Rectangle {
                width: 32; height: 26; radius: 4
                color: rM.containsMouse ? Theme.alpha(Theme.error, 0.2) : "transparent"
                border.width: 1; border.color: Theme.outline_variant
                Text { anchors.centerIn: parent; text: "󰑐"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 12 }
                MouseArea { id: rM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.setGlasses(0) }
            }
        }
    }
}
