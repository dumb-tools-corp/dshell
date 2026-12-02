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

    property string editingQuad: ""
    wantsKeyboardFocus: editingQuad.length > 0 || matrixHover.hovered
    function releaseFocus() { editingQuad = ""; }

    readonly property var cfgMatrix: {
        const d = Config.desktopWidgetData && Config.desktopWidgetData["eisenhower_cfg"];
        return (d && typeof d === "object") ? d : null;
    }
    property var quadItems: {
        const saved = Config.getWidgetData("matrix_items", null);
        if (saved && typeof saved === "object") return saved;
        if (cfgMatrix) {
            return {
                q0: String(cfgMatrix.q0 || "Finish key task"),
                q1: String(cfgMatrix.q1 || "Plan week"),
                q2: String(cfgMatrix.q2 || "Reply messages"),
                q3: String(cfgMatrix.q3 || "Social scroll")
            };
        }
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

    function updateQuadText(k, txt) {
        const next = Object.assign({}, quadItems);
        next[k] = String(txt || "").trim();
        quadItems = next;
        Config.setWidgetData("matrix_items", next);
        editingQuad = "";
    }

    onCfgMatrixChanged: {
        if (cfgMatrix) {
            const next = {
                q0: String(cfgMatrix.q0 || quadItems.q0 || ""),
                q1: String(cfgMatrix.q1 || quadItems.q1 || ""),
                q2: String(cfgMatrix.q2 || quadItems.q2 || ""),
                q3: String(cfgMatrix.q3 || quadItems.q3 || "")
            };
            quadItems = next;
            Config.setWidgetData("matrix_items", next);
        }
    }

    readonly property var quads: [
        { k: "q0", title: "DO NOW",    c: Theme.error },
        { k: "q1", title: "SCHEDULE",  c: Theme.primary },
        { k: "q2", title: "DELEGATE",  c: Theme.warning },
        { k: "q3", title: "ELIMINATE", c: Theme.outline }
    ]

    HoverHandler { id: matrixHover }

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
                readonly property bool isEditing: root.editingQuad === modelData.k

                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 4
                color: Theme.alpha(modelData.c, isDone ? 0.06 : 0.14)
                border.width: isEditing ? 1.5 : 1
                border.color: isEditing ? Theme.primary : Theme.alpha(modelData.c, isDone ? 0.25 : 0.55)

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 8
                    spacing: 4

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 4
                        Text { text: qBox.modelData.title; color: qBox.modelData.c; font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true }
                        Item { Layout.fillWidth: true }
                        Text {
                            text: "󰏫"
                            color: editM.containsMouse ? Theme.primary : Theme.outline
                            font.family: Theme.fontFamily; font.pixelSize: 10
                            MouseArea {
                                id: editM; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root.editingQuad = qBox.isEditing ? "" : qBox.modelData.k;
                                    if (root.editingQuad === qBox.modelData.k) Qt.callLater(() => qIn.forceActiveFocus());
                                }
                            }
                        }
                        Text {
                            text: qBox.isDone ? "󰄲" : "󰄱"
                            color: qBox.modelData.c; font.family: Theme.fontFamily; font.pixelSize: 12
                            MouseArea {
                                anchors.fill: parent; anchors.margins: -4; cursorShape: Qt.PointingHandCursor
                                onClicked: root.toggleQuad(qBox.modelData.k)
                            }
                        }
                    }

                    Text {
                        visible: !qBox.isEditing
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        text: String((root.quadItems && root.quadItems[qBox.modelData.k]) || "Click 󰏫 to edit…")
                        wrapMode: Text.Wrap
                        elide: Text.ElideRight
                        font.strikeout: qBox.isDone
                        color: qBox.isDone ? Theme.outline : Theme.foreground
                        font.family: Theme.fontFamily; font.pixelSize: 10

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.toggleQuad(qBox.modelData.k)
                            onDoubleClicked: {
                                root.editingQuad = qBox.modelData.k;
                                Qt.callLater(() => qIn.forceActiveFocus());
                            }
                        }
                    }

                    Rectangle {
                        visible: qBox.isEditing
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: 3
                        color: Theme.alpha(Theme.surface, 0.9)
                        border.width: 1; border.color: Theme.primary

                        TextInput {
                            id: qIn
                            anchors.fill: parent
                            anchors.margins: 4
                            text: String((root.quadItems && root.quadItems[qBox.modelData.k]) || "")
                            color: Theme.foreground
                            font.family: Theme.fontFamily; font.pixelSize: 10
                            wrapMode: TextInput.Wrap
                            selectByMouse: true
                            clip: true
                            onAccepted: root.updateQuadText(qBox.modelData.k, text)
                            onEditingFinished: if (qBox.isEditing) root.updateQuadText(qBox.modelData.k, text)
                            Keys.onEscapePressed: root.editingQuad = ""
                        }
                    }
                }
            }
        }
    }
}
