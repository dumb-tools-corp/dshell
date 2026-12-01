import QtQuick
import QtQuick.Layouts
import Quickshell
import "../.."
import ".."

// Modular Input & Devices Settings panel (lazy-loaded inside SettingsCenter).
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
        visible: root.matchCard("input keyboard layout repeat rate delay mouse sensitivity follow touchpad natural scroll tap click")
        heading: "KEYBOARD"

        SettingChoiceRow {
            title: "Keyboard layout"
            currentValue: HyprSettings.kbLayout
            choices: [
                { label: "US", value: "us" },
                { label: "UK", value: "gb" },
                { label: "DE", value: "de" },
                { label: "FR", value: "fr" }
            ]
            onPicked: (v) => HyprSettings.setHypr("input.kb_layout", v, "Keyboard layout")
        }
        Divider {}
        SettingStepperRow {
            title: "Key repeat rate"
            subtitle: "Repeats per second when holding a key"
            value: HyprSettings.repeatRate; minVal: 15; maxVal: 60; step: 5; suffix: "/s"
            onChanged: (v) => HyprSettings.setHypr("input.repeat_rate", v, "Repeat rate")
        }
        Divider {}
        SettingStepperRow {
            title: "Key repeat delay"
            subtitle: "Delay before key repeat starts"
            value: HyprSettings.repeatDelay; minVal: 150; maxVal: 800; step: 50; suffix: "ms"
            onChanged: (v) => HyprSettings.setHypr("input.repeat_delay", v, "Repeat delay")
        }
    }

    SettingCard {
        visible: root.matchCard("input mouse pointer sensitivity follow focus touchpad natural scroll tap click")
        heading: "POINTER & TOUCHPAD"

        SettingChoiceRow {
            title: "Focus follows mouse"
            subtitle: "How pointer hover changes active window focus"
            currentValue: HyprSettings.followMouse
            choices: [
                { label: "Click",  value: 0 },
                { label: "Hover",  value: 1 },
                { label: "Strict", value: 2 }
            ]
            onPicked: (v) => HyprSettings.setHypr("input.follow_mouse", v, "Follow mouse")
        }
        Divider {}
        SettingStepperRow {
            title: "Pointer sensitivity"
            subtitle: "Acceleration offset (-1.0 to +1.0)"
            value: HyprSettings.sensitivity; minVal: -1.0; maxVal: 1.0; step: 0.1; decimals: 1
            onChanged: (v) => HyprSettings.setHypr("input.sensitivity", v, "Pointer sensitivity")
        }
        Divider {}
        SettingToggleRow {
            title: "Touchpad natural scrolling"
            subtitle: "Content follows finger direction"
            checked: HyprSettings.naturalScroll
            onToggled: HyprSettings.setHypr("input.touchpad.natural_scroll", !HyprSettings.naturalScroll, "Natural scroll")
        }
        Divider {}
        SettingToggleRow {
            title: "Touchpad tap-to-click"
            subtitle: "Single tap acts as left click"
            checked: HyprSettings.tapToClick
            onToggled: HyprSettings.setHypr("input.touchpad.tap_to_click", !HyprSettings.tapToClick, "Tap to click")
        }
    }
}
