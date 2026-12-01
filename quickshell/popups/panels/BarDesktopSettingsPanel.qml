import QtQuick
import QtQuick.Layouts
import Quickshell
import "../.."
import ".."

// Modular Top Bar, Desktop Widgets, Stack Rotation & Native OSD Settings panel (lazy-loaded inside SettingsCenter).
ColumnLayout {
    id: root

    property string searchQuery: ""
    readonly property string qLower: String(searchQuery || "").trim().toLowerCase()
    readonly property bool filtering: qLower.length > 0

    spacing: 14

    function matchCard(keywords) {
        if (!filtering) return true;
        return String(keywords || "").toLowerCase().indexOf(qLower) >= 0;
    }

    SettingCard {
        visible: root.matchCard("bar position top bottom height margin auto hide transparent smart contrast readability auto color text icons folder names opacity desktop widgets snap osd stack rotate focus preset")
        heading: "TOP BAR, DESKTOP & OSD"

        SettingChoiceRow {
            title: "Bar position"
            subtitle: "Anchor the panel and popups along the top or bottom edge"
            currentValue: Config.barPosition
            choices: [
                { label: "Top",    value: "top" },
                { label: "Bottom", value: "bottom" }
            ]
            onPicked: (v) => HyprSettings.setConfig("barPosition", v, "Bar position")
        }
        Divider {}
        SettingChoiceRow {
            title: "Bar height"
            currentValue: Config.barHeight
            choices: [
                { label: "22px", value: 22 },
                { label: "26px", value: 26 },
                { label: "30px", value: 30 },
                { label: "34px", value: 34 }
            ]
            onPicked: (v) => HyprSettings.setConfig("barHeight", v, "Bar height")
        }
        Divider {}
        SettingChoiceRow {
            title: "Bar outer margin"
            currentValue: Config.barMargin
            choices: [
                { label: "0px",  value: 0 },
                { label: "4px",  value: 4 },
                { label: "8px",  value: 8 },
                { label: "11px", value: 11 }
            ]
            onPicked: (v) => HyprSettings.setConfig("barMargin", v, "Bar margin")
        }
        Divider {}
        SettingToggleRow {
            title: "Auto-hide top bar"
            subtitle: "Slide away when idle; reveal on top-edge hover"
            checked: Config.autoHideBar
            onToggled: HyprSettings.setConfig("autoHideBar", !Config.autoHideBar, "Auto-hide bar")
        }
        Divider {}
        SettingToggleRow {
            title: "Transparent top bar"
            subtitle: "Show wallpaper directly behind the top bar"
            checked: Config.barTransparent
            onToggled: {
                const next = !Config.barTransparent;
                HyprSettings.setConfig("barTransparent", next, "Transparent bar");
                if (next && Config.barOpacity >= 0.7) Config.set("barOpacity", 0.0);
                else if (!next && Config.barOpacity < 0.5) Config.set("barOpacity", 1.0);
            }
        }
        Divider {}
        SettingToggleRow {
            title: "Auto-color bar text & icons"
            subtitle: "Adapt each bar module's color to the wallpaper behind it (turn off to use theme color)"
            checked: Config.barSmartContrast
            onToggled: HyprSettings.setConfig("barSmartContrast", !Config.barSmartContrast, "Bar auto text color")
        }
        Divider {}
        SettingToggleRow {
            title: "Auto-color desktop folder names"
            subtitle: "Adapt each pinned folder label to the wallpaper behind it (turn off to use theme color)"
            checked: Config.folderSmartContrast
            onToggled: HyprSettings.setConfig("folderSmartContrast", !Config.folderSmartContrast, "Folder auto text color")
        }
        Divider {}
        SettingToggleRow {
            title: "Native shell OSD pill"
            subtitle: "Show bottom-center OSD on volume, mic, brightness & power profile changes"
            checked: Config.nativeOsdEnabled
            onToggled: HyprSettings.setConfig("nativeOsdEnabled", !Config.nativeOsdEnabled, "Native OSD")
        }
        Divider {}
        SettingToggleRow {
            title: "Desktop widgets surface"
            subtitle: "Show draggable widgets, stacks, and pinned folders on desktop"
            checked: Config.desktopWidgetsEnabled
            onToggled: HyprSettings.setConfig("desktopWidgetsEnabled", !Config.desktopWidgetsEnabled, "Desktop widgets")
        }
        Divider {}
        SettingToggleRow {
            title: "Snap desktop widgets to grid & edges"
            checked: Config.desktopGridSnap
            onToggled: HyprSettings.setConfig("desktopGridSnap", !Config.desktopGridSnap, "Widget snap")
        }
        Divider {}
        SettingChoiceRow {
            title: "Widget stack auto-rotate"
            subtitle: "Periodically cycle through hydrated widgets inside stacks when idle"
            currentValue: Config.stackAutoRotateSeconds
            choices: [
                { label: "Off", value: 0 },
                { label: "20s", value: 20 },
                { label: "45s", value: 45 },
                { label: "90s", value: 90 }
            ]
            onPicked: (v) => HyprSettings.setConfig("stackAutoRotateSeconds", v, "Stack auto-rotate")
        }
        Divider {}
        SettingToggleRow {
            title: "Switch widget layout in Focus Mode"
            subtitle: "Apply the Focus widget preset on Focus Mode and restore on exit"
            checked: Config.autoPresetOnFocusMode
            onToggled: HyprSettings.setConfig("autoPresetOnFocusMode", !Config.autoPresetOnFocusMode, "Focus widget preset")
        }
    }

    SettingCard {
        id: barOrderCard
        visible: root.matchCard("bar modules order reorder left right workspaces layout mode media activity clock telemetry tray caffeine wifi bluetooth notifications battery volume")
        heading: "BAR MODULES & ORDER"

        readonly property var moduleMeta: ({
            ws:        { label: "Workspaces",       key: "showWorkspaces" },
            layout:    { label: "Layout Mode",      key: "showLayout" },
            mpris:     { label: "Media (MPRIS)",    key: "showMpris" },
            activity:  { label: "Activity Pill",    key: "showActivityPill" },
            telemetry: { label: "System Telemetry", key: "showSystemTelemetry" },
            tray:      { label: "System Tray",      key: "showTray" },
            bt:        { label: "Bluetooth",        key: "showBluetooth" },
            caffeine:  { label: "Caffeine",         key: "showCaffeine" },
            net:       { label: "Network",          key: "showNetwork" },
            vol:       { label: "Volume",           key: "" },
            bell:      { label: "Notifications",    key: "showNotificationsBell" },
            bat:       { label: "Battery",          key: "showBattery" }
        })

        function moveInOrder(configKey, defList, idx, delta) {
            const cur = (Array.isArray(Config[configKey]) && Config[configKey].length > 0)
                ? Config[configKey].slice() : defList.slice();
            const dst = idx + delta;
            if (dst < 0 || dst >= cur.length) return;
            const tmp = cur[idx];
            cur[idx] = cur[dst];
            cur[dst] = tmp;
            HyprSettings.setConfig(configKey, cur, "Bar module order");
        }

        RowLayout {
            Layout.fillWidth: true
            Text {
                Layout.fillWidth: true
                text: "Center Clock"
                color: Theme.foreground
                font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true
            }
            ToggleSwitch {
                checked: Config.showClock
                onToggled: HyprSettings.setConfig("showClock", !Config.showClock, "Clock")
            }
        }

        Divider {}

        // Left Cluster (ordered + toggleable)
        RowLayout {
            Layout.fillWidth: true
            Text {
                Layout.fillWidth: true
                text: "LEFT CLUSTER"
                color: Theme.on_surface_variant
                font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true; font.letterSpacing: 0.7
            }
            Rectangle {
                width: rstLeftLbl.implicitWidth + 12; height: 20; radius: Config.cornerRadius
                color: rstLeftM.containsMouse ? Theme.surface_variant : "transparent"
                border.width: 1; border.color: Theme.outline_variant
                Text { id: rstLeftLbl; anchors.centerIn: parent; text: "Reset"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 9 }
                MouseArea {
                    id: rstLeftM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: HyprSettings.setConfig("barLeftOrder", ["ws", "layout", "mpris", "activity"], "Reset left bar order")
                }
            }
        }

        Repeater {
            model: (Array.isArray(Config.barLeftOrder) && Config.barLeftOrder.length > 0)
                ? Config.barLeftOrder : ["ws", "layout", "mpris", "activity"]
            delegate: RowLayout {
                id: lModRow
                required property string modelData
                required property int index
                readonly property var info: barOrderCard.moduleMeta[modelData] || ({ label: modelData, key: "" })
                Layout.fillWidth: true
                spacing: 6

                Text {
                    Layout.fillWidth: true
                    text: lModRow.info.label
                    color: Theme.foreground
                    font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall
                }
                Rectangle {
                    width: 22; height: 22; radius: Config.cornerRadius
                    opacity: lModRow.index > 0 ? 1.0 : 0.35
                    color: lUpM.containsMouse && lModRow.index > 0 ? Theme.surface_variant : "transparent"
                    border.width: 1; border.color: Theme.outline_variant
                    Text { anchors.centerIn: parent; text: "↑"; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10 }
                    MouseArea {
                        id: lUpM; anchors.fill: parent; hoverEnabled: true; enabled: lModRow.index > 0; cursorShape: Qt.PointingHandCursor
                        onClicked: barOrderCard.moveInOrder("barLeftOrder", ["ws", "layout", "mpris", "activity"], lModRow.index, -1)
                    }
                }
                Rectangle {
                    width: 22; height: 22; radius: Config.cornerRadius
                    readonly property int total: (Array.isArray(Config.barLeftOrder) && Config.barLeftOrder.length > 0) ? Config.barLeftOrder.length : 4
                    opacity: lModRow.index < total - 1 ? 1.0 : 0.35
                    color: lDnM.containsMouse && lModRow.index < total - 1 ? Theme.surface_variant : "transparent"
                    border.width: 1; border.color: Theme.outline_variant
                    Text { anchors.centerIn: parent; text: "↓"; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10 }
                    MouseArea {
                        id: lDnM; anchors.fill: parent; hoverEnabled: true; enabled: lModRow.index < parent.total - 1; cursorShape: Qt.PointingHandCursor
                        onClicked: barOrderCard.moveInOrder("barLeftOrder", ["ws", "layout", "mpris", "activity"], lModRow.index, 1)
                    }
                }
                ToggleSwitch {
                    visible: lModRow.info.key.length > 0
                    checked: lModRow.info.key.length > 0 ? !!Config[lModRow.info.key] : true
                    onToggled: if (lModRow.info.key.length > 0) HyprSettings.setConfig(lModRow.info.key, !Config[lModRow.info.key], lModRow.info.label)
                }
            }
        }

        Divider {}

        // Right Cluster (ordered + toggleable)
        RowLayout {
            Layout.fillWidth: true
            Text {
                Layout.fillWidth: true
                text: "RIGHT CLUSTER"
                color: Theme.on_surface_variant
                font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true; font.letterSpacing: 0.7
            }
            Rectangle {
                width: rstRightLbl.implicitWidth + 12; height: 20; radius: Config.cornerRadius
                color: rstRightM.containsMouse ? Theme.surface_variant : "transparent"
                border.width: 1; border.color: Theme.outline_variant
                Text { id: rstRightLbl; anchors.centerIn: parent; text: "Reset"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 9 }
                MouseArea {
                    id: rstRightM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: HyprSettings.setConfig("barRightOrder", ["telemetry", "tray", "bt", "caffeine", "net", "vol", "bell", "bat"], "Reset right bar order")
                }
            }
        }

        Repeater {
            model: (Array.isArray(Config.barRightOrder) && Config.barRightOrder.length > 0)
                ? Config.barRightOrder : ["telemetry", "tray", "bt", "caffeine", "net", "vol", "bell", "bat"]
            delegate: RowLayout {
                id: rModRow
                required property string modelData
                required property int index
                readonly property var info: barOrderCard.moduleMeta[modelData] || ({ label: modelData, key: "" })
                Layout.fillWidth: true
                spacing: 6

                Text {
                    Layout.fillWidth: true
                    text: rModRow.info.label
                    color: Theme.foreground
                    font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall
                }
                Rectangle {
                    width: 22; height: 22; radius: Config.cornerRadius
                    opacity: rModRow.index > 0 ? 1.0 : 0.35
                    color: rUpM.containsMouse && rModRow.index > 0 ? Theme.surface_variant : "transparent"
                    border.width: 1; border.color: Theme.outline_variant
                    Text { anchors.centerIn: parent; text: "↑"; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10 }
                    MouseArea {
                        id: rUpM; anchors.fill: parent; hoverEnabled: true; enabled: rModRow.index > 0; cursorShape: Qt.PointingHandCursor
                        onClicked: barOrderCard.moveInOrder("barRightOrder", ["telemetry", "tray", "bt", "caffeine", "net", "vol", "bell", "bat"], rModRow.index, -1)
                    }
                }
                Rectangle {
                    width: 22; height: 22; radius: Config.cornerRadius
                    readonly property int total: (Array.isArray(Config.barRightOrder) && Config.barRightOrder.length > 0) ? Config.barRightOrder.length : 8
                    opacity: rModRow.index < total - 1 ? 1.0 : 0.35
                    color: rDnM.containsMouse && rModRow.index < total - 1 ? Theme.surface_variant : "transparent"
                    border.width: 1; border.color: Theme.outline_variant
                    Text { anchors.centerIn: parent; text: "↓"; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10 }
                    MouseArea {
                        id: rDnM; anchors.fill: parent; hoverEnabled: true; enabled: rModRow.index < parent.total - 1; cursorShape: Qt.PointingHandCursor
                        onClicked: barOrderCard.moveInOrder("barRightOrder", ["telemetry", "tray", "bt", "caffeine", "net", "vol", "bell", "bat"], rModRow.index, 1)
                    }
                }
                ToggleSwitch {
                    visible: rModRow.info.key.length > 0
                    checked: rModRow.info.key.length > 0 ? !!Config[rModRow.info.key] : true
                    onToggled: if (rModRow.info.key.length > 0) HyprSettings.setConfig(rModRow.info.key, !Config[rModRow.info.key], rModRow.info.label)
                }
                Item {
                    visible: rModRow.info.key.length === 0
                    Layout.preferredWidth: 34
                    Layout.preferredHeight: 18
                    Text { anchors.centerIn: parent; text: "Always"; color: Theme.outline; font.family: Theme.fontFamily; font.pixelSize: 9 }
                }
            }
        }
    }
}
