import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import ".."

WidgetFrame {
    id: root

    widgetId: "battery"
    title: "POWER"
    icon: "󰁹"
    minWidth: 220
    minHeight: 126
    maxWidth: 460
    maxHeight: 320
    compactWidth: 268
    compactHeight: 142
    expandedWidth: 344
    expandedHeight: 240

    property int pct: 100
    property string stateText: "AC Power"
    property string wattsText: ""
    property string activeProfile: "balanced"

    readonly property var profiles: [
        { id: "power-saver", label: "Saver", icon: "󰌪" },
        { id: "balanced",    label: "Balanced", icon: "󰾅" },
        { id: "performance", label: "Perf", icon: "󰓅" }
    ]

    readonly property string readCmd:
        "b=$(ls -d /sys/class/power_supply/BAT* 2>/dev/null | head -n1); " +
        "if [ -n \"$b\" ]; then " +
        "  cat \"$b/capacity\" 2>/dev/null || echo 100; " +
        "  cat \"$b/status\" 2>/dev/null || echo Unknown; " +
        "  if [ -r \"$b/power_now\" ]; then awk '{printf \"%.1fW\\n\", $1/1000000}' \"$b/power_now\"; else echo ''; fi; " +
        "else printf '100\\nAC Power\\n\\n'; fi; " +
        "powerprofilesctl get 2>/dev/null || echo balanced"

    Process {
        id: batProc
        command: ["sh", "-c", root.readCmd]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.split("\n");
                if (lines[0]) root.pct = Math.max(0, Math.min(100, parseInt(lines[0]) || 0));
                if (lines[1]) root.stateText = lines[1].trim();
                root.wattsText = (lines[2] || "").trim();
                if (lines[3] && lines[3].trim()) root.activeProfile = lines[3].trim();
            }
        }
    }

    function setProfile(p) {
        activeProfile = p;
        Quickshell.execDetached(["powerprofilesctl", "set", p]);
    }

    Timer {
        interval: 8000
        running: root.visible
        repeat: true
        onTriggered: if (!batProc.running) batProc.running = true
    }
    Component.onCompleted: batProc.running = true

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            spacing: 10
            Text {
                text: Battery.icon
                color: Battery.color
                font.family: Theme.fontFamily; font.pixelSize: 28
            }
            ColumnLayout {
                Layout.fillWidth: true; spacing: 1
                RowLayout {
                    Text {
                        text: root.pct + "%"
                        color: Theme.foreground
                        font.family: Theme.fontFamily; font.pixelSize: 22; font.bold: true
                    }
                    Item { Layout.fillWidth: true }
                    Text {
                        visible: root.wattsText.length > 0
                        text: root.wattsText
                        color: Theme.secondary
                        font.family: Theme.fontFamily; font.pixelSize: 11; font.bold: true
                    }
                }
                Text {
                    text: root.stateText + " · " + root.activeProfile
                    color: Theme.on_surface_variant
                    font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true; height: 6; radius: 3
            color: Theme.surface_variant
            Rectangle {
                width: parent.width * (root.pct / 100.0)
                height: parent.height; radius: 3
                color: root.pct <= 20 ? Theme.error : (root.stateText === "Charging" ? Theme.success : Theme.primary)
                Behavior on width { NumberAnimation { duration: 250 } }
            }
        }

        RowLayout {
            visible: root.expanded || root.isTall || root.isWide
            Layout.fillWidth: true
            spacing: 6
            Repeater {
                model: root.profiles
                delegate: Rectangle {
                    required property var modelData
                    readonly property bool sel: root.activeProfile === modelData.id
                    Layout.fillWidth: true
                    height: 28; radius: 3
                    color: sel ? Theme.alpha(Theme.primary, 0.22) : Theme.alpha(Theme.surface_variant, 0.65)
                    border.width: 1; border.color: sel ? Theme.primary : Theme.outline_variant
                    Row {
                        anchors.centerIn: parent; spacing: 4
                        Text { text: parent.parent.modelData.icon; color: parent.parent.sel ? Theme.primary : Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 12 }
                        Text { text: parent.parent.modelData.label; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10 }
                    }
                    MouseArea {
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: root.setProfile(parent.modelData.id)
                    }
                }
            }
        }
    }
}
