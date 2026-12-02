import QtQuick
import Quickshell
import Quickshell.Services.SystemTray
import Quickshell.Widgets
import ".."

Row {
    id: root

    property var parentBar: null
    property bool expanded: false
    property color fgColor: Theme.foreground
    property color hoverColor: Theme.alpha(Theme.foreground, 0.08)

    readonly property int iconSize: 16
    readonly property int expanderWidth: 24
    readonly property bool entriesShown: !Config.trayCollapsible || root.expanded

    readonly property int visibleTrayCount: {
        const _hidden = Config.trayHiddenApps;
        const vals = (SystemTray.items && SystemTray.items.values) ? SystemTray.items.values : [];
        let c = 0;
        for (let i = 0; i < vals.length; i++) {
            const it = vals[i];
            if (!it) continue;
            const key = String(it.id || it.title || "").trim();
            if (!Config.isTrayAppHidden(key)) c++;
        }
        return c;
    }

    readonly property var orderedTrayItems: {
        const vals = (SystemTray.items && SystemTray.items.values) ? SystemTray.items.values : [];
        const active = [];
        const passive = [];
        for (let i = 0; i < vals.length; i++) {
            const it = vals[i];
            if (!it) continue;
            if (it.status === Status.Passive) passive.push(it);
            else active.push(it);
        }
        return active.concat(passive);
    }

    spacing: 0
    visible: visibleTrayCount > 0

    component TrayEntry: Rectangle {
        id: entry

        required property var modelData
        property var trayRoot: null
        readonly property var item: modelData

        readonly property string appKey: item ? String(item.id || item.title || "").trim() : ""
        readonly property string tooltipText: item
            ? String(item.tooltipTitle || item.title || item.id || "").trim()
            : ""
        readonly property bool hiddenByUser: {
            const _h = Config.trayHiddenApps;
            return Config.isTrayAppHidden(appKey);
        }

        readonly property bool isHovered: trayHover.hovered && (!trayRoot || !trayRoot.parentBar || trayRoot.parentBar.pointerInsideBar)
        readonly property bool isActive: !!trayRoot && !!trayRoot.parentBar && trayRoot.parentBar.activePopup === "traymenu" && trayRoot.parentBar.trayItem === entry.item

        onIsHoveredChanged: {
            const bar = entry.trayRoot ? entry.trayRoot.parentBar : null;
            if (!bar || !bar.showTooltip) return;
            if (isHovered && !isActive && bar.activePopup === "" && tooltipText.length > 0) {
                bar.showTooltip(entry, tooltipText);
            } else {
                bar.hideTooltip(entry);
            }
        }
        onTooltipTextChanged: {
            const bar = entry.trayRoot ? entry.trayRoot.parentBar : null;
            if (isHovered && bar && bar.updateTooltip) bar.updateTooltip(entry, tooltipText);
        }
        Component.onDestruction: {
            const bar = entry.trayRoot ? entry.trayRoot.parentBar : null;
            if (bar && bar.hideTooltip) bar.hideTooltip(entry);
        }

        visible: !hiddenByUser
        width: (trayRoot && trayRoot.entriesShown && !hiddenByUser) ? Theme.moduleWidth : 0
        height: Theme.barHeight
        clip: true
        color: (isHovered || isActive) ? (trayRoot ? trayRoot.hoverColor : Theme.alpha(Theme.foreground, 0.08)) : "transparent"
        radius: 0

        Behavior on width {
            NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
        }
        Behavior on color { ColorAnimation { duration: 120 } }

        function openMenu() {
            const bar = entry.trayRoot ? entry.trayRoot.parentBar : null;
            if (!bar || !entry.item) return;
            if (bar.hideTooltip) bar.hideTooltip(entry);
            const same = bar.activePopup === "traymenu" && bar.trayItem === entry.item;
            bar.trayItem = entry.item;
            bar.trayAnchor = entry;
            bar.activePopup = same ? "" : "traymenu";
        }

        Text {
            anchors.centerIn: parent
            visible: trayIcon.status !== Image.Ready
            text: entry.item && entry.item.title ? entry.item.title.charAt(0).toUpperCase() : "?"
            font.family: Theme.fontFamily
            font.pixelSize: 13
            font.bold: true
            color: entry.trayRoot ? entry.trayRoot.fgColor : Theme.foreground
        }

        IconImage {
            id: trayIcon
            anchors.centerIn: parent
            width: entry.trayRoot ? entry.trayRoot.iconSize : 16
            height: entry.trayRoot ? entry.trayRoot.iconSize : 16
            implicitSize: entry.trayRoot ? entry.trayRoot.iconSize : 16
            mipmap: true
            source: entry.item ? entry.item.icon : ""
        }

        HoverHandler {
            id: trayHover
            cursorShape: Qt.PointingHandCursor
        }

        MouseArea {
            id: trayMouse
            anchors.fill: parent
            hoverEnabled: false
            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton

            onClicked: (mouse) => {
                if (!entry.item) return;
                if (mouse.button === Qt.RightButton) {
                    entry.openMenu();
                } else if (mouse.button === Qt.MiddleButton) {
                    entry.item.secondaryActivate();
                } else if (entry.item.onlyMenu) {
                    entry.openMenu();
                } else {
                    entry.item.activate();
                }
            }
        }
    }

    // Optional collapsible tray toggle button (hidden when Config.trayCollapsible is false)
    // Uses crisp filled sharp-cornered SVG icons for both collapsed and expanded states.
    Rectangle {
        id: expanderBtn
        visible: Config.trayCollapsible
        width: Config.trayCollapsible ? root.expanderWidth : 0
        height: Theme.barHeight
        radius: 0
        readonly property bool isHovered: expanderHover.hovered && (!root.parentBar || root.parentBar.pointerInsideBar)
        color: isHovered ? root.hoverColor : "transparent"

        readonly property string collapsedIconUri: {
            const col = String(root.fgColor || "#ededed");
            const raw = "<svg xmlns='http://www.w3.org/2000/svg' width='24' height='24' viewBox='0 0 24 24' fill='"
                + col + "'><path fill-rule='evenodd' d='M3 3h18v18H3V3zm4 7.5a1.5 1.5 0 1 0 0 3 1.5 1.5 0 0 0 0-3zm5 0a1.5 1.5 0 1 0 0 3 1.5 1.5 0 0 0 0-3zm5 0a1.5 1.5 0 1 0 0 3 1.5 1.5 0 0 0 0-3z'/></svg>";
            return "data:image/svg+xml;utf8," + encodeURIComponent(raw);
        }

        readonly property string expandedIconUri: {
            const col = String(root.fgColor || "#ededed");
            const raw = "<svg xmlns='http://www.w3.org/2000/svg' width='24' height='24' viewBox='0 0 24 24' fill='"
                + col + "'><path fill-rule='evenodd' d='M3 3h18v18H3V3zm7.1 4.4L8.6 8.9l3.1 3.1-3.1 3.1 1.5 1.5L14.7 12l-4.6-4.6z'/></svg>";
            return "data:image/svg+xml;utf8," + encodeURIComponent(raw);
        }

        Image {
            anchors.centerIn: parent
            width: 16
            height: 16
            sourceSize: Qt.size(32, 32)
            source: expanderBtn.collapsedIconUri
            smooth: true
            mipmap: true
            opacity: root.expanded ? 0.0 : 1.0
            scale: root.expanded ? 0.78 : 1.0
            visible: opacity > 0.01

            Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
            Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
        }

        Image {
            anchors.centerIn: parent
            width: 16
            height: 16
            sourceSize: Qt.size(32, 32)
            source: expanderBtn.expandedIconUri
            smooth: true
            mipmap: true
            opacity: root.expanded ? 1.0 : 0.0
            scale: root.expanded ? 1.0 : 0.78
            visible: opacity > 0.01

            Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
            Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
        }

        HoverHandler {
            id: expanderHover
            cursorShape: Qt.PointingHandCursor
        }

        MouseArea {
            anchors.fill: parent
            hoverEnabled: false
            cursorShape: Qt.PointingHandCursor
            onClicked: root.expanded = !root.expanded
        }
    }

    Repeater {
        id: trayRepeater
        model: root.orderedTrayItems
        delegate: TrayEntry {
            trayRoot: root
        }
    }
}
