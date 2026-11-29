import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Pipewire
import ".."

WidgetFrame {
    id: root

    widgetId: "audio"
    title: "AUDIO"
    icon: "󰕾"
    minWidth: 220
    minHeight: 122
    maxWidth: 460
    maxHeight: 280
    compactWidth: 272
    compactHeight: 136
    expandedWidth: 348
    expandedHeight: 214

    readonly property var sink: Pipewire.defaultAudioSink
    PwObjectTracker { objects: [root.sink] }

    readonly property bool isMuted: sink && sink.audio ? sink.audio.muted : false
    readonly property real volume: sink && sink.audio ? sink.audio.volume : 0.0
    readonly property int pct: Math.round(volume * 100)

    function setVol(v) {
        if (!sink || !sink.audio) return;
        sink.audio.volume = Math.max(0.0, Math.min(1.5, v));
    }

    function toggleMute() {
        if (!sink || !sink.audio) return;
        sink.audio.muted = !sink.audio.muted;
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        RowLayout {
            Layout.fillWidth: true; spacing: 8
            Rectangle {
                width: 30; height: 30; radius: 4
                color: muteM.containsMouse ? Theme.surface_variant : Theme.alpha(Theme.surface_variant, 0.55)
                border.width: 1; border.color: root.isMuted ? Theme.error : Theme.outline_variant
                Text {
                    anchors.centerIn: parent
                    text: root.isMuted ? "󰝟" : (root.pct > 50 ? "󰕾" : "󰖀")
                    color: root.isMuted ? Theme.error : Theme.primary
                    font.family: Theme.fontFamily; font.pixelSize: 16
                }
                MouseArea { id: muteM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.toggleMute() }
            }

            ColumnLayout {
                Layout.fillWidth: true; spacing: 0
                Text {
                    Layout.fillWidth: true
                    text: (root.sink && root.sink.description) ? String(root.sink.description) : "Default Output"
                    elide: Text.ElideRight; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true
                }
                Text {
                    text: root.isMuted ? "Muted" : (root.pct + "%")
                    color: root.isMuted ? Theme.error : Theme.on_surface_variant
                    font.family: Theme.fontFamily; font.pixelSize: 11
                }
            }
        }

        // Interactive volume bar
        Rectangle {
            id: barTrack
            Layout.fillWidth: true; height: 10; radius: 5
            color: Theme.surface_variant
            Rectangle {
                width: parent.width * Math.min(1, root.volume)
                height: parent.height; radius: 5
                color: root.isMuted ? Theme.outline : Theme.primary
            }
            MouseArea {
                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                onPressed: (m) => root.setVol(m.x / barTrack.width)
                onPositionChanged: (m) => { if (pressed) root.setVol(m.x / barTrack.width); }
            }
        }

        // Quick preset volume buttons when expanded
        RowLayout {
            visible: root.expanded || root.isTall
            Layout.fillWidth: true; spacing: 6
            Repeater {
                model: [0, 25, 50, 75, 100]
                delegate: Rectangle {
                    required property int modelData
                    Layout.fillWidth: true; height: 24; radius: 3
                    color: pM.containsMouse ? Theme.alpha(Theme.primary, 0.22) : Theme.alpha(Theme.surface_variant, 0.65)
                    border.width: 1; border.color: Theme.outline_variant
                    Text { anchors.centerIn: parent; text: parent.modelData + "%"; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10 }
                    MouseArea { id: pM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.setVol(parent.modelData / 100.0) }
                }
            }
        }
    }
}
