import QtQuick
import QtQuick.Layouts
import ".."

// Desktop Battery widget consuming the centralised Battery singleton (zero duplicate polling).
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

    readonly property var profiles: [
        { id: "power-saver", label: "Saver",    icon: "󰌪" },
        { id: "balanced",    label: "Balanced", icon: "󰾅" },
        { id: "performance", label: "Perf",     icon: "󰓅" }
    ]

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            spacing: 10
            Text {
                text: Battery.popupIcon
                color: Battery.barColor
                font.family: Theme.fontFamily
                font.pixelSize: 28
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1
                RowLayout {
                    Text {
                        text: Battery.hasBattery ? (Battery.percentage + "%") : "AC"
                        color: Theme.foreground
                        font.family: Theme.fontFamily
                        font.pixelSize: 22
                        font.bold: true
                    }
                    Item { Layout.fillWidth: true }
                    Text {
                        visible: Battery.powerWatts >= 0.1
                        text: Battery.powerWatts.toFixed(1) + "W"
                        color: Theme.secondary
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        font.bold: true
                    }
                }
                Text {
                    text: Battery.statusText + " · " + Battery.powerProfileLabel
                    color: Theme.on_surface_variant
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            height: 6
            radius: Config.cornerRadius > 0 ? Math.min(3, Config.cornerRadius) : 3
            color: Theme.surface_variant
            Rectangle {
                width: parent.width * (Battery.percent / 100.0)
                height: parent.height
                radius: parent.radius
                color: Battery.barColor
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
                    id: profTile
                    required property var modelData
                    readonly property bool sel: Battery.powerProfile === modelData.id
                    Layout.fillWidth: true
                    height: 28
                    radius: Config.cornerRadius
                    color: sel ? Theme.alpha(Theme.primary, 0.22) : Theme.alpha(Theme.surface_variant, 0.65)
                    border.width: 1
                    border.color: sel ? Theme.primary : Theme.outline_variant
                    Row {
                        anchors.centerIn: parent
                        spacing: 4
                        Text { text: profTile.modelData.icon; color: profTile.sel ? Theme.primary : Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 12 }
                        Text { text: profTile.modelData.label; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10 }
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Battery.setPowerProfile(profTile.modelData.id)
                    }
                }
            }
        }
    }
}
