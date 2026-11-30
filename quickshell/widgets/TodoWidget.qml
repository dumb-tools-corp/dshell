import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

WidgetFrame {
    id: root

    widgetId: "todo"
    title: "TASKS"
    icon: "󰄲"
    minWidth: 230
    minHeight: 168
    maxWidth: 520
    maxHeight: 520
    compactWidth: 284
    compactHeight: 210
    expandedWidth: 380
    expandedHeight: 340

    property var tasks: {
        const saved = Config.getWidgetData("todo", null);
        if (Array.isArray(saved)) return saved;
        return [
            { text: "Review today's calendar", done: false },
            { text: "Organize desktop folders", done: false }
        ];
    }

    readonly property int doneCount: tasks.filter(t => t && t.done).length
    wantsKeyboardFocus: newTaskInput.activeFocus || taskInputHover.hovered

    function releaseFocus() {
        newTaskInput.focus = false;
    }

    function persist(next) {
        tasks = next;
        Config.setWidgetData("todo", next);
    }

    function addTask() {
        const t = newTaskInput.text.trim();
        if (t.length === 0) return;
        const next = tasks.slice();
        next.unshift({ text: t, done: false });
        newTaskInput.text = "";
        persist(next);
    }

    function toggleTask(idx) {
        const next = tasks.slice();
        next[idx] = { text: next[idx].text, done: !next[idx].done };
        persist(next);
    }

    function removeTask(idx) {
        const next = tasks.filter((_, i) => i !== idx);
        persist(next);
    }

    headerActions: [
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: root.doneCount + "/" + root.tasks.length
            color: Theme.primary
            font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true
            rightPadding: 4
        }
    ]

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 10
        spacing: 7

        // Progress strip
        Rectangle {
            Layout.fillWidth: true; height: 4; radius: 2
            color: Theme.surface_variant
            Rectangle {
                width: root.tasks.length > 0 ? parent.width * (root.doneCount / root.tasks.length) : 0
                height: parent.height; radius: 2
                color: Theme.success
                Behavior on width { NumberAnimation { duration: 200 } }
            }
        }

        // Quick add input
        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            Rectangle {
                Layout.fillWidth: true; height: 26; radius: 3
                color: Theme.alpha(Theme.surface_variant, 0.75)
                border.width: 1; border.color: newTaskInput.activeFocus ? Theme.primary : Theme.outline_variant
                HoverHandler { id: taskInputHover }
                TextInput {
                    id: newTaskInput
                    anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8
                    verticalAlignment: Text.AlignVCenter
                    color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall
                    selectByMouse: true; clip: true
                    onAccepted: root.addTask()
                    Keys.onEscapePressed: newTaskInput.focus = false
                    Text {
                        anchors.fill: parent; verticalAlignment: Text.AlignVCenter
                        visible: parent.text.length === 0
                        text: "Add task…"; color: Theme.outline; font: parent.font
                    }
                }
            }
            Rectangle {
                width: 26; height: 26; radius: 3
                color: addM.containsMouse ? Theme.primary : Theme.surface_variant
                border.width: 1; border.color: Theme.outline_variant
                Text { anchors.centerIn: parent; text: "+"; color: addM.containsMouse ? Theme.on_primary : Theme.foreground; font.bold: true }
                MouseArea { id: addM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.addTask() }
            }
        }

        ListView {
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 4
            model: root.tasks
            delegate: Rectangle {
                id: tRow
                required property var modelData
                required property int index
                width: ListView.view.width
                height: 28; radius: 3
                color: Theme.alpha(Theme.surface_variant, tRow.modelData.done ? 0.35 : 0.7)
                border.width: 1; border.color: Theme.alpha(Theme.outline_variant, 0.7)

                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 6; spacing: 8
                    Text {
                        text: tRow.modelData.done ? "󰄲" : "󰄱"
                        color: tRow.modelData.done ? Theme.success : Theme.on_surface_variant
                        font.family: Theme.fontFamily; font.pixelSize: 14
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.toggleTask(tRow.index) }
                    }
                    Text {
                        Layout.fillWidth: true
                        text: String(tRow.modelData.text || "")
                        elide: Text.ElideRight
                        font.strikeout: !!tRow.modelData.done
                        color: tRow.modelData.done ? Theme.outline : Theme.foreground
                        font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.toggleTask(tRow.index) }
                    }
                    Text {
                        text: "󰅖"
                        color: delM.containsMouse ? Theme.error : Theme.outline
                        font.family: Theme.fontFamily; font.pixelSize: 11
                        MouseArea { id: delM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.removeTask(tRow.index) }
                    }
                }
            }
        }
    }
}
