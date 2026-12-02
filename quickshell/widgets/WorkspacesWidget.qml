import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import ".."

WidgetFrame {
    id: root

    widgetId: "workspaces"
    title: "WORKSPACES"
    icon: "󰖲"
    minWidth: 230
    minHeight: 132
    maxWidth: 500
    maxHeight: 320
    compactWidth: 284
    compactHeight: 148
    expandedWidth: 372
    expandedHeight: 244

    readonly property var roman: ["I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X"]
    readonly property int focusedId: Hyprland.focusedWorkspace ? Hyprland.focusedWorkspace.id : 1

    function isOccupied(wsId) {
        const list = (Hyprland.workspaces && Hyprland.workspaces.values) ? Hyprland.workspaces.values : [];
        for (let i = 0; i < list.length; i++) {
            if (list[i] && list[i].id === wsId) return true;
        }
        return false;
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        GridLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            columns: 5
            columnSpacing: 6
            rowSpacing: 6

            Repeater {
                model: 10
                delegate: Rectangle {
                    required property int index
                    readonly property int wsId: index + 1
                    readonly property bool focused: root.focusedId === wsId
                    readonly property bool occupied: root.isOccupied(wsId)
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: 4
                    color: focused
                        ? Theme.primary
                        : (occupied ? Theme.alpha(Theme.surface_variant, 0.9) : Theme.alpha(Theme.surface_variant, 0.35))
                    border.width: 1
                    border.color: focused ? Theme.primary : (occupied ? Theme.outline : Theme.outline_variant)

                    Text {
                        anchors.centerIn: parent
                        text: root.roman[parent.index]
                        color: parent.focused ? Theme.on_primary : (parent.occupied ? Theme.foreground : Theme.outline)
                        font.family: Theme.fontFamily; font.pixelSize: 12; font.bold: parent.focused
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Hyprland.dispatch("workspace " + parent.wsId)
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            Text {
                Layout.fillWidth: true
                elide: Text.ElideRight
                text: {
                    const top = Hyprland.activeToplevel;
                    const t = top && top.title ? String(top.title).trim() : "";
                    return t.length > 0 ? ("WS " + root.focusedId + " · " + t) : ("Active: Workspace " + root.focusedId);
                }
                color: Theme.on_surface_variant
                font.family: Theme.fontFamily; font.pixelSize: 10
            }
            Text {
                text: Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : ""
                color: Theme.outline
                font.family: Theme.fontFamily; font.pixelSize: 10
            }
        }
    }
}
