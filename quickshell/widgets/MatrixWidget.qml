import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

WidgetFrame {
    id: root
    widgetId: "eisenhower"
    title: "PRIORITY MATRIX"
    icon: "󰕰"
    minWidth: 250; minHeight: 170; maxWidth: 520; maxHeight: 420
    compactWidth: 300; compactHeight: 204; expandedWidth: 400; expandedHeight: 300

    property var quadItems: {
        const saved = Config.getWidgetData("matrix_items", null);
        if (saved && typeof saved === "object") return saved;
        return { q0: "Finish key task", q1: "Plan week", q2: "Reply messages", q3: "Social scroll" };
    }
    property var quadDone: {
        const saved = Config.getWidgetData("matrix_done", null);
        return (saved && typeof saved === "object") ? saved : ({});
    }

    function toggleQuad(k) {
        const next = Object.assign({}, quadDone);
        next[k] = !next[k];
        quadDone = next;
        Config.setWidgetData("matrix_done", next);
    }

    readonly property var quads: [
        { k: "q0", title: "DO NOW",    c: Theme.error },
        { k: "q1", title: "SCHEDULE",  c: Theme.primary },
        { k: "q2", title: "DELEGATE",  c: Theme.warning },
        { k: "q3", title: "ELIMINATE", c: Theme.outline }
    ]

    GridLayout {
        anchors.fill: parent
        anchors.margins: 10
        columns: 2
        columnSpacing: 6
        rowSpacing: 6

        Repeater {
            model: root.quads
            delegate: Rectangle {
                id: qBox
                required property var modelData
                readonly property bool isDone: !!(root.quadDone && root.quadDone[modelData.k])

                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 4
                color: Theme.alpha(modelData.c, isDone ? 0.06 : 0.14)
                border.width: 1
                border.color: Theme.alpha(modelData.c, isDone ? 0.25 : 0.55)

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 8
                    spacing: 4

                    RowLayout {
                        Layout.fillWidth: true
                        Text { text: qBox.modelData.title; color: qBox.modelData.c; font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true }
                        Item { Layout.fillWidth: true }
                        Text { text: qBox.isDone ? "󰄲" : "󰄱"; color: qBox.modelData.c; font.family: Theme.fontFamily; font.pixelSize: 12 }
                    }

                    Text {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        text: String((root.quadItems && root.quadItems[qBox.modelData.k]) || "")
                        wrapMode: Text.Wrap
                        elide: Text.ElideRight
                        font.strikeout: qBox.isDone
                        color: qBox.isDone ? Theme.outline : Theme.foreground
                        font.family: Theme.fontFamily; font.pixelSize: 10
                    }
                }

                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.toggleQuad(qBox.modelData.k) }
            }
        }
    }
}
