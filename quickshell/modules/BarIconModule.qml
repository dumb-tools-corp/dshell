import QtQuick
import ".."

// Shared icon-pill base for right-side status bar modules (Battery, Network, Bluetooth, Volume, Caffeine).
// Handles bar hover state, hover tooltips, active popup highlight, smart-contrast outline halo, click & wheel signals.
Rectangle {
    id: root

    property var parentBar: null
    property string popupName: ""
    property string glyph: ""
    property string tooltipText: ""
    property color fgColor: Theme.foreground
    property color mutedColor: Theme.color7
    property color glyphColor: fgColor
    property color hoverColor: Theme.alpha(Theme.foreground, 0.08)
    property bool textHalo: false
    property color haloColor: "transparent"
    property int acceptedButtons: Qt.LeftButton

    signal clicked(var mouse)
    signal wheelScrolled(var wheel)

    readonly property bool isHovered: hoverHandler.hovered && (!parentBar || parentBar.pointerInsideBar)
    readonly property bool isActive: popupName.length > 0 && !!parentBar && parentBar.activePopup === popupName

    function togglePopup() {
        if (parentBar && parentBar.hideTooltip) parentBar.hideTooltip(root);
        if (parentBar && popupName.length > 0) {
            parentBar.activePopup = (parentBar.activePopup === popupName ? "" : popupName);
        }
    }

    onIsHoveredChanged: {
        if (!parentBar || !parentBar.showTooltip) return;
        if (isHovered && tooltipText.length > 0 && !isActive && parentBar.activePopup === "") {
            parentBar.showTooltip(root, tooltipText);
        } else {
            parentBar.hideTooltip(root);
        }
    }

    onTooltipTextChanged: {
        if (isHovered && parentBar && parentBar.updateTooltip) {
            parentBar.updateTooltip(root, tooltipText);
        }
    }

    height: Theme.barHeight
    width: Theme.moduleWidth
    color: (isHovered || isActive) ? root.hoverColor : "transparent"
    radius: Theme.moduleRadius

    Text {
        anchors.centerIn: parent
        text: root.glyph
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSize
        font.bold: true
        color: root.glyphColor
        style: root.textHalo ? Text.Outline : Text.Normal
        styleColor: root.haloColor
        Behavior on color { ColorAnimation { duration: 200 } }
    }

    HoverHandler {
        id: hoverHandler
        cursorShape: Qt.PointingHandCursor
    }

    MouseArea {
        anchors.fill: parent
        hoverEnabled: false
        acceptedButtons: root.acceptedButtons
        onClicked: (mouse) => {
            if (parentBar && parentBar.hideTooltip) parentBar.hideTooltip(root);
            root.clicked(mouse);
        }
        onWheel: (wheel) => root.wheelScrolled(wheel)
    }
}
