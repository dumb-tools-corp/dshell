import QtQuick
import Quickshell
import Quickshell.Io
import ".."

Rectangle {
    id: root

    property var parentBar: null
    property string popupName: "calendar"
    property color fgColor: Theme.foreground
    property color hoverColor: Theme.alpha(Theme.foreground, 0.08)
    property bool textHalo: false
    property color haloColor: "transparent"
    property bool useScrim: false
    property color scrimColor: "transparent"
    property color scrimBorder: "transparent"

    readonly property bool isHovered: hoverHandler.hovered && (!parentBar || parentBar.pointerInsideBar)
    readonly property bool isActive: !!parentBar && (parentBar.activePopup === popupName || parentBar.activePopup === "clockformat")
    readonly property string tooltipText: {
        const now = sysClock.date;
        const fullDate = root.dayNames[now.getDay()] + ", " + root.ordinal(now.getDate()) + " "
                       + root.monthNames[now.getMonth()] + " " + now.getFullYear();
        if (CalendarService.nextEventSummary.length > 0) {
            return fullDate + "\n" + CalendarService.nextEventSummary;
        }
        return fullDate + "\nClick for calendar · Right-click for format";
    }

    onIsHoveredChanged: {
        if (!parentBar || !parentBar.showTooltip) return;
        if (isHovered && !isActive && parentBar.activePopup === "") {
            parentBar.showTooltip(root, tooltipText);
        } else {
            parentBar.hideTooltip(root);
        }
    }
    onTooltipTextChanged: {
        if (isHovered && parentBar && parentBar.updateTooltip) parentBar.updateTooltip(root, tooltipText);
    }

    height: Theme.barHeight
    width: clockText.implicitWidth + 22
    color: (isHovered || isActive) ? root.hoverColor : "transparent"
    radius: Theme.moduleRadius

    Process {
        id: tzProc
        command: [Config.terminalCmd, "-e", "tzselect"]
    }

    SystemClock {
        id: sysClock
        precision: SystemClock.Minutes
    }

    readonly property var dayNames: ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
    readonly property var shortDayNames: ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
    readonly property var monthNames: ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
    readonly property var shortMonthNames: ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

    function ordinal(day) {
        const mod100 = day % 100;
        if (mod100 >= 11 && mod100 <= 13) return day + "th";
        switch (day % 10) {
        case 1: return day + "st";
        case 2: return day + "nd";
        case 3: return day + "rd";
        default: return day + "th";
        }
    }

    readonly property string timeText: {
        const now = sysClock.date;
        const h = String(now.getHours()).padStart(2, "0");
        const m = String(now.getMinutes()).padStart(2, "0");
        const time = h + ":" + m;
        const weekday = root.dayNames[now.getDay()];

        if (Config.clockFormat === "long")
            return weekday + ", " + root.ordinal(now.getDate()) + " " + root.monthNames[now.getMonth()] + ", " + time;
        if (Config.clockFormat === "short")
            return root.shortDayNames[now.getDay()] + ", " + now.getDate() + " " + root.shortMonthNames[now.getMonth()] + " · " + time;
        if (Config.clockFormat === "time")
            return time;
        return weekday + " " + time;
    }

    Rectangle {
        visible: root.useScrim && !root.isHovered && !root.isActive
        anchors.centerIn: parent
        width: parent.width - 4
        height: Math.max(18, Theme.barHeight - 4)
        radius: Config.cornerRadius
        color: root.scrimColor
        border.width: 1
        border.color: root.scrimBorder
        Behavior on color { ColorAnimation { duration: 180 } }
    }

    Text {
        id: clockText
        anchors.centerIn: parent
        text: root.timeText
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSize
        font.bold: true
        color: root.fgColor
        style: root.textHalo ? Text.Raised : Text.Normal
        styleColor: root.haloColor
        Behavior on color { ColorAnimation { duration: 200 } }
    }

    HoverHandler {
        id: hoverHandler
        cursorShape: Qt.PointingHandCursor
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: false
        acceptedButtons: Qt.LeftButton | Qt.RightButton

        onClicked: (mouse) => {
            if (!parentBar) return;
            if (mouse.button === Qt.RightButton) {
                parentBar.activePopup = (parentBar.activePopup === "clockformat" ? "" : "clockformat");
            } else {
                parentBar.activePopup = (parentBar.activePopup === root.popupName ? "" : root.popupName);
            }
        }
    }
}
