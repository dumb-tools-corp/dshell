import QtQuick
import Quickshell
import Quickshell.Services.Mpris
import ".."

Rectangle {
    id: root

    property var parentBar: null
    property string popupName: "mpris"
    property color fgColor: Theme.foreground
    property color mutedColor: Theme.color7
    property color hoverColor: Theme.alpha(Theme.foreground, 0.08)
    property bool textHalo: false
    property color haloColor: "transparent"
    property bool useScrim: false
    property color scrimColor: "transparent"
    property color scrimBorder: "transparent"

    // Find the primary or active player
    readonly property var activePlayer: {
        if (!Mpris.players || !Mpris.players.values || Mpris.players.values.length === 0) return null;
        for (let i = 0; i < Mpris.players.values.length; i++) {
            let p = Mpris.players.values[i];
            if (p && p.isPlaying) return p;
        }
        return Mpris.players.values[0];
    }

    readonly property bool hasMedia: activePlayer !== null && activePlayer.trackTitle && activePlayer.trackTitle.length > 0
    readonly property bool isHovered: hoverHandler.hovered && (!parentBar || parentBar.pointerInsideBar)
    readonly property bool isActive: !!parentBar && parentBar.activePopup === popupName
    visible: hasMedia
    height: Theme.barHeight
    width: visible ? (contentRow.implicitWidth + 14) : 0
    color: (isHovered || isActive) ? root.hoverColor : "transparent"
    radius: Theme.moduleRadius

    Rectangle {
        visible: root.useScrim && !root.isHovered && !root.isActive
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
        id: contentRow
        anchors.centerIn: parent
        spacing: 6

        // Icon
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: {
                if (!root.activePlayer) return "󰝚";
                if (!root.activePlayer.isPlaying) return "󰏤";
                if (root.activePlayer.identity && root.activePlayer.identity.toLowerCase().indexOf("spotify") !== -1) return "";
                return "󰝚";
            }
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSize
            font.bold: true
            color: (root.activePlayer && root.activePlayer.isPlaying) ? root.fgColor : root.mutedColor
            style: root.textHalo ? Text.Raised : Text.Normal
            styleColor: root.haloColor
            Behavior on color { ColorAnimation { duration: 200 } }
        }

        // Title text (truncated to 27 chars like waybar)
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: {
                if (!root.activePlayer) return "";
                let title = root.activePlayer.trackTitle || "";
                let artist = root.activePlayer.trackArtist || "";
                let str = artist ? (title + " - " + artist) : title;
                if (str.length > 27) {
                    return str.substring(0, 24) + "...";
                }
                return str;
            }
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSize
            font.bold: true
            font.italic: root.activePlayer && !root.activePlayer.isPlaying
            color: (root.activePlayer && root.activePlayer.isPlaying) ? root.fgColor : root.mutedColor
            style: root.textHalo ? Text.Raised : Text.Normal
            styleColor: root.haloColor
            Behavior on color { ColorAnimation { duration: 200 } }
        }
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
            if (mouse.button === Qt.RightButton) {
                if (root.activePlayer) root.activePlayer.togglePlaying();
            } else {
                if (parentBar) {
                    parentBar.activePopup = (parentBar.activePopup === root.popupName ? "" : root.popupName);
                }
            }
        }

        onWheel: (wheel) => {
            if (!root.activePlayer) return;
            if (wheel.angleDelta.y < 0) {
                root.activePlayer.next();
            } else {
                root.activePlayer.previous();
            }
        }
    }
}
