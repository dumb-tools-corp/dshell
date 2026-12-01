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
        visible: root.matchCard("bar height margin auto hide transparent smart contrast readability auto color text icons folder names opacity desktop widgets snap osd stack rotate focus preset")
        heading: "TOP BAR, DESKTOP & OSD"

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
        visible: root.matchCard("bar modules workspaces layout mode media activity clock telemetry tray caffeine wifi bluetooth notifications battery")
        heading: "BAR MODULES"

        GridLayout {
            Layout.fillWidth: true
            columns: 2
            columnSpacing: 20
            rowSpacing: 8

            Repeater {
                model: [
                    { label: "Workspaces",       key: "showWorkspaces" },
                    { label: "Layout Mode",      key: "showLayout" },
                    { label: "Media (MPRIS)",    key: "showMpris" },
                    { label: "Activity Pill",    key: "showActivityPill" },
                    { label: "Clock",            key: "showClock" },
                    { label: "System Telemetry", key: "showSystemTelemetry" },
                    { label: "System Tray",      key: "showTray" },
                    { label: "Caffeine",         key: "showCaffeine" },
                    { label: "Network",          key: "showNetwork" },
                    { label: "Bluetooth",        key: "showBluetooth" },
                    { label: "Notifications",    key: "showNotificationsBell" },
                    { label: "Battery",          key: "showBattery" }
                ]
                delegate: RowLayout {
                    id: bmRow
                    required property var modelData
                    Layout.fillWidth: true
                    Text {
                        Layout.fillWidth: true
                        text: bmRow.modelData.label
                        color: Theme.foreground
                        font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall
                    }
                    ToggleSwitch {
                        checked: !!Config[bmRow.modelData.key]
                        onToggled: HyprSettings.setConfig(bmRow.modelData.key, !Config[bmRow.modelData.key], bmRow.modelData.label)
                    }
                }
            }
        }
    }
}
