import QtQuick
import Quickshell
import Quickshell.Wayland
import ".."

// Floating always-on-top pinned reference image window (extracted from CaptureStudio).
// Supports drag-to-move, scroll-to-zoom, opacity toggle, copy, annotate, and close.
PanelWindow {
    id: pinWin

    required property var modelData
    property var targetScreen: null

    signal copyRequested(string path)
    signal editRequested(string path)
    signal closeRequested(int pinId)

    readonly property var resolvedScreen: {
        const sName = modelData && modelData.screenName ? String(modelData.screenName) : "";
        if (sName.length > 0) {
            for (let i = 0; i < Quickshell.screens.length; i++) {
                if (Quickshell.screens[i] && Quickshell.screens[i].name === sName) return Quickshell.screens[i];
            }
        }
        return targetScreen || (Quickshell.screens.length > 0 ? Quickshell.screens[0] : null);
    }

    function clampPos(nx, ny, w, h) {
        const scr = pinWin.resolvedScreen;
        const maxX = scr ? Math.max(0, Math.round(scr.width - w)) : 10000;
        const maxY = scr ? Math.max(0, Math.round(scr.height - h)) : 10000;
        return {
            x: Math.max(0, Math.min(maxX, Math.round(nx))),
            y: Math.max(0, Math.min(maxY, Math.round(ny)))
        };
    }

    screen: resolvedScreen
    anchors { top: true; left: true }
    margins.left: pinX
    margins.top: pinY
    implicitWidth: pinW
    implicitHeight: pinH
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-pin"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    property int pinX: Number(modelData.x) || 80
    property int pinY: Number(modelData.y) || 80
    property int pinW: Number(modelData.w) || 420
    property int pinH: Number(modelData.h) || 280
    property real pinOpacity: Number(modelData.opacity) || 1.0

    Rectangle {
        id: pinCard
        anchors.fill: parent
        radius: Config.cornerRadius
        opacity: pinWin.pinOpacity
        color: Theme.alpha(Theme.surface, 0.92)
        border.width: 2
        border.color: pinHover.hovered ? Theme.primary : Theme.outline_variant
        clip: true

        HoverHandler { id: pinHover }

        Image {
            id: pinImg
            anchors.fill: parent
            anchors.margins: 2
            source: "file://" + pinWin.modelData.path + "?s=" + pinWin.modelData.seq
            cache: false
            fillMode: Image.PreserveAspectFit
            smooth: true
            onStatusChanged: {
                if (status === Image.Ready && implicitWidth > 0 && implicitHeight > 0) {
                    const maxW = 520, maxH = 420;
                    const scale = Math.min(1.0, maxW / implicitWidth, maxH / implicitHeight);
                    pinWin.pinW = Math.max(140, Math.round(implicitWidth * scale) + 4);
                    pinWin.pinH = Math.max(90, Math.round(implicitHeight * scale) + 4);
                }
            }
        }

        MouseArea {
            anchors.fill: parent
            property real grabX: 0
            property real grabY: 0
            cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
            onPressed: (m) => { grabX = m.x; grabY = m.y; }
            onPositionChanged: (m) => {
                if (!pressed) return;
                const pos = pinWin.clampPos(pinWin.pinX + (m.x - grabX), pinWin.pinY + (m.y - grabY), pinWin.pinW, pinWin.pinH);
                pinWin.pinX = pos.x;
                pinWin.pinY = pos.y;
            }
            onWheel: (w) => {
                const factor = w.angleDelta.y > 0 ? 1.1 : 0.9;
                const scr = pinWin.resolvedScreen;
                const limW = scr ? Math.min(1200, Math.round(scr.width)) : 1200;
                const limH = scr ? Math.min(900, Math.round(scr.height)) : 900;
                const nw = Math.max(140, Math.min(limW, Math.round(pinWin.pinW * factor)));
                const nh = Math.max(90, Math.min(limH, Math.round(pinWin.pinH * factor)));
                pinWin.pinW = nw;
                pinWin.pinH = nh;
                const pos = pinWin.clampPos(pinWin.pinX, pinWin.pinY, nw, nh);
                pinWin.pinX = pos.x;
                pinWin.pinY = pos.y;
            }
        }

        Rectangle {
            visible: pinHover.hovered
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.margins: 6
            width: pinBarRow.implicitWidth + 10
            height: 24
            radius: Config.cornerRadius
            color: Theme.alpha(Theme.surface, 0.94)
            border.width: 1; border.color: Theme.outline_variant
            z: 10

            Row {
                id: pinBarRow
                anchors.centerIn: parent
                spacing: 4

                Text {
                    text: "󰆏"
                    font.family: Theme.fontFamily; font.pixelSize: 11; color: Theme.foreground
                    padding: 3
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: pinWin.copyRequested(pinWin.modelData.path) }
                }
                Text {
                    text: "󰏫"
                    font.family: Theme.fontFamily; font.pixelSize: 11; color: Theme.foreground
                    padding: 3
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: pinWin.editRequested(pinWin.modelData.path) }
                }
                Text {
                    text: pinWin.pinOpacity < 0.9 ? "󰛐" : "󰛑"
                    font.family: Theme.fontFamily; font.pixelSize: 11; color: Theme.foreground
                    padding: 3
                    MouseArea {
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: pinWin.pinOpacity = (pinWin.pinOpacity < 0.9) ? 1.0 : 0.58
                    }
                }
                Text {
                    text: "󰅖"
                    font.family: Theme.fontFamily; font.pixelSize: 11; color: Theme.error
                    padding: 3
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: pinWin.closeRequested(pinWin.modelData.id) }
                }
            }
        }
    }
}
