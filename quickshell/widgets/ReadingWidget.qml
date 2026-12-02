import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

WidgetFrame {
    id: root
    widgetId: "reading"
    title: "BOOK PROGRESS"
    icon: "󰂺"
    minWidth: 225; minHeight: 140; maxWidth: 440; maxHeight: 300
    compactWidth: 276; compactHeight: 162; expandedWidth: 356; expandedHeight: 230

    readonly property var cfg: {
        const d = Config.desktopWidgetData && Config.desktopWidgetData["reading_cfg"];
        return (d && typeof d === "object") ? d : ({ title: "Designing Data-Intensive Apps", pages: 420 });
    }
    readonly property string bookTitle: String(cfg.title || "Current Book")
    readonly property int totalPages: Math.max(10, parseInt(cfg.pages) || 420)
    onTotalPagesChanged: {
        if (currentPage > totalPages) {
            currentPage = totalPages;
            Config.setWidgetData("reading_page", currentPage);
        }
    }
    property int currentPage: Math.max(0, Math.min(totalPages, parseInt(Config.getWidgetData("reading_page", 0)) || 0))
    readonly property real pct: Math.min(1, currentPage / totalPages)

    function bump(delta) {
        currentPage = Math.max(0, Math.min(totalPages, currentPage + delta));
        Config.setWidgetData("reading_page", currentPage);
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        Text {
            Layout.fillWidth: true
            text: root.bookTitle
            elide: Text.ElideRight
            color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true
        }

        RowLayout {
            Layout.fillWidth: true
            Text { text: "p. " + root.currentPage + " / " + root.totalPages; color: Theme.primary; font.family: Theme.fontFamily; font.pixelSize: 16; font.bold: true }
            Item { Layout.fillWidth: true }
            Text { text: Math.round(root.pct * 100) + "% · " + (root.totalPages - root.currentPage) + " left"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 10 }
        }

        Rectangle {
            Layout.fillWidth: true; height: 7; radius: 3; color: Theme.surface_variant
            Rectangle {
                width: parent.width * root.pct; height: parent.height; radius: 3
                color: root.pct >= 1 ? Theme.success : Theme.primary
                Behavior on width { NumberAnimation { duration: 180 } }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            Repeater {
                model: [{ l: "-10", d: -10 }, { l: "-1", d: -1 }, { l: "+1", d: 1 }, { l: "+10", d: 10 }, { l: "+25", d: 25 }]
                delegate: Rectangle {
                    id: pgB
                    required property var modelData
                    Layout.fillWidth: true; height: 24; radius: 4
                    color: pgM.containsMouse ? Theme.primary : Theme.alpha(Theme.surface_variant, 0.72)
                    border.width: 1; border.color: Theme.outline_variant
                    Text { anchors.centerIn: parent; text: pgB.modelData.l; color: pgM.containsMouse ? Theme.on_primary : Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true }
                    MouseArea { id: pgM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.bump(pgB.modelData.d) }
                }
            }
        }
    }
}
