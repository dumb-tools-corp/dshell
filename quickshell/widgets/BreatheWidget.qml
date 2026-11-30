import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

WidgetFrame {
    id: root

    widgetId: "breathe"
    title: "BREATHE"
    icon: "󰌪"
    minWidth: 215
    minHeight: 174
    maxWidth: 400
    maxHeight: 360
    compactWidth: 248
    compactHeight: 196
    expandedWidth: 312
    expandedHeight: 276

    property bool active: false
    property int phase: 0 // 0=Inhale, 1=Hold, 2=Exhale, 3=Hold
    property int secInPhase: 0
    property int cycles: 0
    readonly property var phaseLabels: ["Inhale", "Hold", "Exhale", "Hold"]
    readonly property real ringScale: {
        if (!active) return 0.52;
        if (phase === 0) return 0.96;
        if (phase === 1) return 0.96;
        if (phase === 2) return 0.48;
        return 0.48;
    }

    Timer {
        interval: 1000
        running: root.visible && root.active
        repeat: true
        onTriggered: {
            root.secInPhase++;
            if (root.secInPhase >= 4) {
                root.secInPhase = 0;
                root.phase = (root.phase + 1) % 4;
                if (root.phase === 0) root.cycles++;
            }
        }
    }

    headerActions: [
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: root.cycles + " cycles"
            color: Theme.outline; font.family: Theme.fontFamily; font.pixelSize: 9; rightPadding: 4
        }
    ]

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            readonly property real maxD: Math.max(54, Math.min(width, height) - 8)

            Rectangle {
                anchors.centerIn: parent
                width: parent.maxD
                height: parent.maxD
                radius: width / 2
                color: "transparent"
                border.width: 1
                border.color: Theme.outline_variant
            }

            Rectangle {
                anchors.centerIn: parent
                width: parent.maxD * root.ringScale
                height: width
                radius: width / 2
                color: Theme.alpha(Theme.primary, 0.2)
                border.width: 2
                border.color: Theme.primary

                Behavior on width {
                    NumberAnimation { duration: root.active ? 3600 : 350; easing.type: Easing.InOutSine }
                }
            }

            Column {
                anchors.centerIn: parent
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: root.active ? root.phaseLabels[root.phase] : "4-4-4-4"
                    color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 12; font.bold: true
                }
                Text {
                    visible: root.active
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: String(4 - root.secInPhase)
                    color: Theme.primary; font.family: Theme.fontFamily; font.pixelSize: 11
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true; height: 26; radius: 4
            color: bM.containsMouse ? Theme.primary : Theme.alpha(Theme.primary, 0.2)
            border.width: 1; border.color: Theme.primary
            Text { anchors.centerIn: parent; text: root.active ? "Stop" : "Start Breathing"; color: bM.containsMouse ? Theme.on_primary : Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true }
            MouseArea {
                id: bM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                onClicked: {
                    root.active = !root.active;
                    if (root.active) { root.phase = 0; root.secInPhase = 0; }
                }
            }
        }
    }
}
