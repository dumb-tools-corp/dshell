import QtQuick
import Quickshell
import ".."

// Bar Notification Bell & Do Not Disturb indicator.
// Left-click: toggle Notification Center. Right-click: toggle Do Not Disturb.
Rectangle {
    id: root

    property var parentBar: null
    property var notifications: parentBar ? parentBar.notifications : null
    property color fgColor: Theme.foreground
    property color mutedColor: Theme.color8
    property color hoverColor: Theme.alpha(Theme.foreground, 0.08)
    property bool textHalo: false
    property color haloColor: "transparent"
    property bool useScrim: false
    property color scrimColor: "transparent"
    property color scrimBorder: "transparent"

    readonly property bool isDnd: !!(notifications && notifications.dnd)
    readonly property int unread: notifications ? Number(notifications.unreadCount || 0) : 0
    readonly property bool isOpen: !!(notifications && notifications.centerOpen)
    readonly property bool isHovered: hoverHandler.hovered && (!parentBar || parentBar.pointerInsideBar)
    readonly property string tooltipText: {
        if (isDnd) return "Do Not Disturb: On\nRight-click to disable";
        if (unread > 0) return unread + " unread notification" + (unread === 1 ? "" : "s");
        return "Notifications · All caught up";
    }

    onIsHoveredChanged: {
        if (!parentBar || !parentBar.showTooltip) return;
        if (isHovered && !isOpen && parentBar.activePopup === "") {
            parentBar.showTooltip(root, tooltipText);
        } else {
            parentBar.hideTooltip(root);
        }
    }
    onTooltipTextChanged: {
        if (isHovered && parentBar && parentBar.updateTooltip) parentBar.updateTooltip(root, tooltipText);
    }

    width: (unread > 0 && !isDnd) ? Math.max(Theme.moduleWidth, bellRow.implicitWidth + 14) : Theme.moduleWidth
    height: Theme.barHeight
    radius: Theme.moduleRadius
    color: (isOpen || isHovered) ? root.hoverColor : "transparent"

    Behavior on color { ColorAnimation { duration: 120 } }

    Rectangle {
        visible: root.useScrim && !root.isOpen && !root.isHovered
        anchors.centerIn: parent
        width: parent.width - 2
        height: Math.max(18, Theme.barHeight - 4)
        radius: Config.cornerRadius
        color: root.scrimColor
        border.width: 1
        border.color: root.scrimBorder
        Behavior on color { ColorAnimation { duration: 180 } }
    }

    Row {
        id: bellRow
        anchors.centerIn: parent
        spacing: 4

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: root.isDnd ? "󰂛" : (root.unread > 0 ? "󱅫" : "󰂚")
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSize
            color: root.isDnd ? Theme.warning : (root.unread > 0 ? Theme.primary : root.fgColor)
            style: root.textHalo ? Text.Raised : Text.Normal
            styleColor: root.haloColor
            Behavior on color { ColorAnimation { duration: 160 } }
        }

        Text {
            visible: root.unread > 0 && !root.isDnd
            anchors.verticalCenter: parent.verticalCenter
            text: root.unread > 99 ? "99+" : String(root.unread)
            font.family: Theme.fontFamily
            font.pixelSize: Math.max(9, Theme.fontSizeSmall - 1)
            font.bold: true
            color: Theme.primary
            style: root.textHalo ? Text.Raised : Text.Normal
            styleColor: root.haloColor
        }
    }

    // Subtle DND amber dot in corner when silenced
    Rectangle {
        visible: root.isDnd
        width: 5
        height: 5
        radius: Config.cornerRadius
        color: Theme.warning
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.topMargin: 4
        anchors.rightMargin: 5
    }

    HoverHandler {
        id: hoverHandler
        cursorShape: Qt.PointingHandCursor
    }

    MouseArea {
        anchors.fill: parent
        hoverEnabled: false
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: (mouse) => {
            if (root.parentBar) root.parentBar.activePopup = "";
            if (!root.notifications) {
                Quickshell.execDetached(["quickshell", "ipc", "call", "notifications",
                    mouse.button === Qt.RightButton ? "toggleDnd" : "toggleCenter"]);
                return;
            }
            if (mouse.button === Qt.RightButton) {
                root.notifications.dnd = !root.notifications.dnd;
                root.notifications.announce("Do Not Disturb", root.notifications.dnd ? "On" : "Off");
            } else {
                root.notifications.toggleCenter();
            }
        }
    }
}
