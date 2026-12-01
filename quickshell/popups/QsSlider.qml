import QtQuick
import QtQuick.Layouts
import ".."

// Icon button + slider + value. `value` is 0..1; dragging, clicking, or Left/Right keys emit moved(v).
Item {
    id: root

    property string glyph: ""
    property real value: 0
    property bool muted: false
    property bool showPercent: true
    property real keyStep: 0.05
    property bool showFocusRing: false
    readonly property bool focusHighlighted: activeFocus && showFocusRing
    signal moved(real v)
    signal glyphClicked()

    activeFocusOnTab: true
    Layout.fillWidth: true
    implicitHeight: 30

    Keys.onLeftPressed: (ev) => {
        ev.accepted = true;
        root.moved(Math.max(0, Math.min(1, root.value - root.keyStep)));
    }
    Keys.onRightPressed: (ev) => {
        ev.accepted = true;
        root.moved(Math.max(0, Math.min(1, root.value + root.keyStep)));
    }
    Keys.onSpacePressed: (ev) => {
        ev.accepted = true;
        root.glyphClicked();
    }
    Keys.onReturnPressed: (ev) => {
        ev.accepted = true;
        root.glyphClicked();
    }

    RowLayout {
        anchors.fill: parent
        spacing: 10

        Rectangle {
            Layout.preferredWidth: 30
            Layout.preferredHeight: 30
            radius: Config.cornerRadius
            color: glyphMouse.containsMouse ? Theme.surface_variant : "transparent"
            border.color: root.focusHighlighted ? Theme.primary : Theme.outline_variant
            border.width: root.focusHighlighted ? 2 : 1

            Text {
                anchors.centerIn: parent
                text: root.glyph
                font.family: Theme.fontFamily
                font.pixelSize: 15
                color: root.muted ? Theme.on_surface_variant : Theme.foreground
            }
            MouseArea {
                id: glyphMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.glyphClicked()
            }
        }

        Item {
            id: track
            Layout.fillWidth: true
            Layout.fillHeight: true

            readonly property real shown: root.muted ? 0 : Math.max(0, Math.min(1, root.value))

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width
                height: 4
                radius: Config.cornerRadius
                color: Theme.outline_variant

                Rectangle {
                    width: parent.width * track.shown
                    height: parent.height
                    radius: Config.cornerRadius
                    color: Theme.primary
                }
            }

            Rectangle {
                width: root.focusHighlighted ? 16 : 14
                height: root.focusHighlighted ? 16 : 14
                radius: Config.cornerRadius
                anchors.verticalCenter: parent.verticalCenter
                x: (track.width - width) * track.shown
                color: Theme.foreground
                border.color: Theme.primary
                border.width: 2
            }

            MouseArea {
                anchors.fill: parent
                preventStealing: true
                cursorShape: Qt.PointingHandCursor
                function emitAt(px) { root.moved(Math.max(0, Math.min(1, px / track.width))); }
                onPressed: (m) => emitAt(m.x)
                onPositionChanged: (m) => { if (pressed) emitAt(m.x); }
            }
        }

        Text {
            visible: root.showPercent
            Layout.preferredWidth: 34
            horizontalAlignment: Text.AlignRight
            text: root.muted ? "Mute" : Math.round(root.value * 100) + "%"
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            color: root.focusHighlighted ? Theme.foreground : Theme.on_surface_variant
        }
    }
}
