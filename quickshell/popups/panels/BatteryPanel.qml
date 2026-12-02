import QtQuick
import QtQuick.Layouts
import "../.."
import ".."

// Reusable Battery & Power panel shared by BatteryPopup (bar) and SettingsPopup (Control Center).
ColumnLayout {
    id: root

    property bool showBack: false
    property bool active: true
    signal backClicked()

    readonly property var dev: Battery.dev
    readonly property int percentage: Battery.percentage
    readonly property bool isCharging: Battery.charging
    readonly property bool isDischarging: !Battery.plugged && Battery.hasBattery
    readonly property real watts: Battery.powerWatts
    readonly property bool limit80Active: Battery.healthModeEnabled && !Battery.topUpOnce
    readonly property bool saverPolicyOn: Battery.healthModeEnabled || Battery.topUpOnce

    property int hoveredBarIdx: -1

    readonly property var profiles: [
        { id: "power-saver", label: "Power-saver", glyph: "󰌪" },
        { id: "balanced",    label: "Balanced",    glyph: "󰾅" },
        { id: "performance", label: "Performance", glyph: "󰓅" }
    ]

    spacing: 14

    onActiveChanged: {
        if (active) {
            root.hoveredBarIdx = -1;
            Battery.refreshPowerProfile();
            Battery.refreshDetails();
        }
    }

    function formatTime(seconds) {
        if (!seconds || seconds <= 0 || seconds > 86400 * 2) return "—";
        const hrs = Math.floor(seconds / 3600);
        const mins = Math.floor((seconds % 3600) / 60);
        if (hrs > 0 && mins > 0) return hrs + "h " + mins + "m";
        if (hrs > 0) return hrs + "h";
        return Math.max(1, mins) + "m";
    }

    readonly property string rightTopLabel: {
        if (isCharging && dev && dev.timeToFull > 0 && dev.timeToFull <= 86400 * 2)
            return "Time to full";
        if (isDischarging && dev && dev.timeToEmpty > 0 && dev.timeToEmpty <= 86400 * 2)
            return "Time left";
        return "Cycle count";
    }

    readonly property string rightTopValue: {
        if (isCharging && dev && dev.timeToFull > 0 && dev.timeToFull <= 86400 * 2)
            return formatTime(dev.timeToFull);
        if (isDischarging && dev && dev.timeToEmpty > 0 && dev.timeToEmpty <= 86400 * 2)
            return formatTime(dev.timeToEmpty);
        return Battery.cycleCount > 0 ? String(Battery.cycleCount) : "—";
    }

    readonly property string rightBotLabel: {
        if (isCharging) return "Charging";
        if (isDischarging) return "Discharging";
        if (Battery.chargeLimitedActive) return "Charge limit";
        return "Power";
    }

    readonly property string rightBotValue: {
        if (watts >= 0.1) return watts.toFixed(1) + "W";
        if (Battery.chargeLimitedActive) return Battery.chargeLimitPercent + "% cap";
        if (Battery.full) return "Full";
        return "0.0W";
    }

    readonly property string historyHoverText: {
        const bars = Battery.historyBars;
        if (hoveredBarIdx < 0 || !bars || hoveredBarIdx >= bars.length) return "";
        const b = bars[hoveredBarIdx];
        if (!b || !b.hasData) return b ? (b.hour + " · No data") : "";
        const stateTag = b.charging ? " · Charging" : (!b.active ? " · Idle" : "");
        return b.hour + " · " + b.level + "%" + stateTag;
    }

    // 1. Header
    PanelHeader {
        showBack: root.showBack
        glyph: Battery.popupIcon
        glyphColor: Battery.barColor
        glyphSize: 24
        title: "Battery"
        titleSize: Theme.fontSizeLarge
        subtitle: Battery.statusSubtitle
        onBackClicked: root.backClicked()

        Text {
            text: Battery.hasBattery ? (root.percentage + "%") : "AC"
            font.family: Theme.fontFamily
            font.pixelSize: 26
            font.bold: true
            color: (Battery.percent <= 20 && !Battery.plugged) ? Theme.error : Theme.foreground
        }
    }

    // 2. Progress Bar with 80% Charge-Limit Notch
    Item {
        visible: Battery.hasBattery
        Layout.fillWidth: true
        implicitHeight: 14

        Rectangle {
            id: barTrack
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            height: 8
            radius: Config.cornerRadius > 0 ? Math.min(4, Config.cornerRadius) : 4
            color: Theme.surface_variant

            Rectangle {
                width: Math.max(0, Math.min(parent.width, parent.width * (Battery.percent / 100.0)))
                height: parent.height
                radius: parent.radius
                color: Battery.barColor
                Behavior on width { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
                Behavior on color { ColorAnimation { duration: 200 } }
            }
        }

        Rectangle {
            visible: Battery.healthModeSupported
            width: 2
            height: 14
            radius: 1
            anchors.verticalCenter: parent.verticalCenter
            x: Math.round(barTrack.width * (Battery.chargeLimitPercent / 100.0)) - 1
            color: root.saverPolicyOn ? Theme.foreground : Theme.outline
            opacity: root.saverPolicyOn ? 0.85 : 0.45
        }
    }

    // 3. Two-Column Hardware & Power Rate Stats
    GridLayout {
        visible: Battery.hasBattery
        Layout.fillWidth: true
        columns: 2
        columnSpacing: 18
        rowSpacing: 6

        RowLayout {
            Layout.fillWidth: true
            Text { text: "Battery size"; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; color: Theme.on_surface_variant }
            Item { Layout.fillWidth: true }
            Text { text: Battery.energyFullWh > 0 ? (Math.round(Battery.energyFullWh) + "Wh") : "—"; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true; color: Theme.foreground }
        }

        RowLayout {
            Layout.fillWidth: true
            Text { text: root.rightTopLabel; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; color: Theme.on_surface_variant }
            Item { Layout.fillWidth: true }
            Text { text: root.rightTopValue; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true; color: Theme.foreground }
        }

        RowLayout {
            Layout.fillWidth: true
            Text { text: "Battery health"; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; color: Theme.on_surface_variant }
            Item { Layout.fillWidth: true }
            Text { text: Battery.healthPercent + "%"; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true; color: Theme.foreground }
        }

        RowLayout {
            Layout.fillWidth: true
            Text { text: root.rightBotLabel; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; color: Theme.on_surface_variant }
            Item { Layout.fillWidth: true }
            Text { text: root.rightBotValue; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true; color: root.isCharging ? Theme.primary : Theme.foreground }
        }
    }

    Divider { visible: Battery.hasBattery }

    // 4. 24-Hour Battery History Bar Chart
    ColumnLayout {
        visible: Battery.hasBattery
        Layout.fillWidth: true
        spacing: 8

        SectionLabel {
            title: "BATTERY HISTORY"
            detail: root.historyHoverText.length > 0 ? root.historyHoverText : "24h"
            detailColor: root.historyHoverText.length > 0 ? Theme.primary : Theme.outline
        }

        Item {
            Layout.fillWidth: true
            implicitHeight: 54

            RowLayout {
                anchors.fill: parent
                spacing: 3

                Repeater {
                    model: Battery.historyBars.length === 24 ? Battery.historyBars : 24
                    delegate: Item {
                        id: barSlot
                        required property int index
                        readonly property var entry: (Battery.historyBars && Battery.historyBars.length === 24)
                                                     ? Battery.historyBars[index]
                                                     : ({ hour: "", level: 0, active: false, charging: false, hasData: false })
                        readonly property bool hovered: root.hoveredBarIdx === index

                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        Item {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.bottom: chargeStrip.top
                            anchors.bottomMargin: 4

                            Rectangle {
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                height: barSlot.entry.hasData
                                        ? Math.max(3, Math.round(parent.height * (barSlot.entry.level / 100.0)))
                                        : 3
                                radius: Config.cornerRadius > 0 ? Math.min(2, Config.cornerRadius) : 1
                                color: {
                                    if (!barSlot.entry.hasData) return Theme.alpha(Theme.outline_variant, 0.35);
                                    if (barSlot.hovered) return Qt.lighter(Theme.primary, 1.15);
                                    return barSlot.entry.active
                                           ? Theme.primary
                                           : Theme.alpha(Theme.on_surface_variant, 0.30);
                                }
                                Behavior on height { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                                Behavior on color { ColorAnimation { duration: 120 } }
                            }
                        }

                        Rectangle {
                            id: chargeStrip
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            height: 3
                            radius: 1
                            color: barSlot.entry.charging
                                   ? Theme.primary
                                   : Theme.alpha(Theme.outline_variant, 0.55)
                        }

                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            onEntered: root.hoveredBarIdx = barSlot.index
                            onExited: {
                                if (root.hoveredBarIdx === barSlot.index) root.hoveredBarIdx = -1;
                            }
                        }
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 12

            RowLayout {
                Layout.fillWidth: true
                Text { text: "Screen on (24h)"; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; color: Theme.on_surface_variant }
                Item { Layout.fillWidth: true }
                Text { text: Battery.detailsLoaded ? Battery.formatDuration(Battery.screenOnSeconds) : "—"; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true; color: Theme.foreground }
            }

            RowLayout {
                Layout.fillWidth: true
                Text { text: "Used (24h)"; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; color: Theme.on_surface_variant }
                Item { Layout.fillWidth: true }
                Text { text: Battery.detailsLoaded ? (Battery.usedPercent + "%") : "—"; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true; color: Theme.foreground }
            }
        }
    }

    // 5. Battery Saver (Hardware Charge Limit + One-Shot Top-Up)
    Divider { visible: Battery.healthModeSupported }

    ColumnLayout {
        visible: Battery.healthModeSupported
        Layout.fillWidth: true
        spacing: 8

        SectionLabel { title: "BATTERY SAVER" }

        RowLayout {
            Layout.fillWidth: true
            Text { text: "Charge to only " + Battery.chargeLimitPercent + "%"; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; color: Theme.foreground }
            Item { Layout.fillWidth: true }
            ToggleSwitch {
                checked: root.limit80Active
                interactive: !Battery.limitBusy
                onToggled: Battery.setHealthMode(!root.limit80Active)
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Text {
                text: "Top up to 100% once"
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.foreground
            }
            Item { Layout.fillWidth: true }
            ToggleSwitch {
                checked: Battery.topUpOnce
                interactive: !Battery.limitBusy
                onToggled: Battery.setTopUpOnce(!Battery.topUpOnce)
            }
        }
    }

    Divider {}

    // 6. Power Profile Selector
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8

        SectionLabel { title: "POWER PROFILE" }

        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Repeater {
                model: root.profiles
                delegate: Rectangle {
                    id: profBtn
                    required property var modelData
                    readonly property bool selected: Battery.powerProfileLoaded && Battery.powerProfile === modelData.id

                    Layout.fillWidth: true
                    height: 36
                    radius: Config.cornerRadius
                    color: selected
                           ? Theme.surface_variant
                           : (profMouse.containsMouse ? Theme.alpha(Theme.surface_variant, 0.7) : "transparent")
                    border.color: selected ? Theme.primary : Theme.outline_variant
                    border.width: 1

                    Behavior on color { ColorAnimation { duration: 120 } }
                    Behavior on border.color { ColorAnimation { duration: 120 } }

                    Row {
                        anchors.centerIn: parent
                        spacing: 6

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: profBtn.modelData.glyph
                            font.family: Theme.fontFamily
                            font.pixelSize: 13
                            color: profBtn.selected ? Theme.primary : Theme.on_surface_variant
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: profBtn.modelData.label
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                            font.bold: profBtn.selected
                            color: profBtn.selected ? Theme.foreground : Theme.on_surface_variant
                        }
                    }

                    MouseArea {
                        id: profMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Battery.setPowerProfile(profBtn.modelData.id)
                    }
                }
            }
        }
    }
}
