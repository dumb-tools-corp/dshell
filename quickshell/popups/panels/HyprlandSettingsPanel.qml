import QtQuick
import QtQuick.Layouts
import Quickshell
import "../.."
import ".."

// Modular Hyprland Settings panel (lazy-loaded inside SettingsCenter).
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
        visible: root.matchCard("hyprland gaps in out border size rounding layout dwindle master windows")
        heading: "GAPS, BORDERS & LAYOUT"
        detail: "Live via hyprctl"

        SettingStepperRow {
            title: "Inner window gaps (gaps_in)"
            subtitle: "Space between adjacent tiled windows"
            value: HyprSettings.gapsIn; minVal: 0; maxVal: 32; step: 1; suffix: "px"
            onChanged: (v) => HyprSettings.setHypr("general.gaps_in", v, "Inner gaps")
        }
        Divider {}
        SettingStepperRow {
            title: "Outer screen gaps (gaps_out)"
            subtitle: "Distance from bar & screen edges (popups sync automatically)"
            value: HyprSettings.gapsOut; minVal: 0; maxVal: 40; step: 1; suffix: "px"
            onChanged: (v) => HyprSettings.setHypr("general.gaps_out", v, "Outer gaps")
        }
        Divider {}
        SettingStepperRow {
            title: "Window border width"
            subtitle: "Thickness of focused & unfocused window borders"
            value: HyprSettings.borderSize; minVal: 0; maxVal: 6; step: 1; suffix: "px"
            onChanged: (v) => HyprSettings.setHypr("general.border_size", v, "Border size")
        }
        Divider {}
        SettingStepperRow {
            title: "Window corner rounding"
            subtitle: "Corner radius of tiled & floating windows"
            value: HyprSettings.rounding; minVal: 0; maxVal: 24; step: 2; suffix: "px"
            onChanged: (v) => HyprSettings.setHypr("decoration.rounding", v, "Window rounding")
        }
        Divider {}
        SettingChoiceRow {
            title: "Tiling layout"
            currentValue: HyprSettings.layout
            choices: [
                { label: "Dwindle", value: "dwindle" },
                { label: "Master",  value: "master" }
            ]
            onPicked: (v) => HyprSettings.setHypr("general.layout", v, "Hyprland layout")
        }
    }

    SettingCard {
        visible: root.matchCard("hyprland opacity active inactive dim blur passes size animations")
        heading: "OPACITY, BLUR & ANIMATIONS"

        SettingStepperRow {
            title: "Active window opacity"
            value: HyprSettings.activeOpacity; minVal: 0.5; maxVal: 1.0; step: 0.02; decimals: 2
            onChanged: (v) => HyprSettings.setHypr("decoration.active_opacity", v, "Active opacity")
        }
        Divider {}
        SettingStepperRow {
            title: "Inactive window opacity"
            value: HyprSettings.inactiveOpacity; minVal: 0.5; maxVal: 1.0; step: 0.02; decimals: 2
            onChanged: (v) => HyprSettings.setHypr("decoration.inactive_opacity", v, "Inactive opacity")
        }
        Divider {}
        SettingToggleRow {
            title: "Dim inactive windows"
            subtitle: "Subtly darken unfocused windows"
            checked: HyprSettings.dimInactive
            onToggled: HyprSettings.setHypr("decoration.dim_inactive", !HyprSettings.dimInactive, "Dim inactive")
        }
        Divider {}
        SettingStepperRow {
            visible: HyprSettings.dimInactive
            title: "Inactive dim strength"
            value: HyprSettings.dimStrength; minVal: 0.0; maxVal: 0.5; step: 0.05; decimals: 2
            onChanged: (v) => HyprSettings.setHypr("decoration.dim_strength", v, "Dim strength")
        }
        Divider { visible: HyprSettings.dimInactive }
        SettingToggleRow {
            title: "Background blur"
            subtitle: "Dual-kawase blur behind translucent windows"
            checked: HyprSettings.blurEnabled
            onToggled: HyprSettings.setHypr("decoration.blur.enabled", !HyprSettings.blurEnabled, "Blur enabled")
        }
        Divider { visible: HyprSettings.blurEnabled }
        SettingStepperRow {
            visible: HyprSettings.blurEnabled
            title: "Blur size"
            value: HyprSettings.blurSize; minVal: 1; maxVal: 20; step: 1
            onChanged: (v) => HyprSettings.setHypr("decoration.blur.size", v, "Blur size")
        }
        Divider { visible: HyprSettings.blurEnabled }
        SettingStepperRow {
            visible: HyprSettings.blurEnabled
            title: "Blur passes"
            value: HyprSettings.blurPasses; minVal: 1; maxVal: 5; step: 1
            onChanged: (v) => HyprSettings.setHypr("decoration.blur.passes", v, "Blur passes")
        }
        Divider {}
        SettingToggleRow {
            title: "Compositor animations"
            subtitle: "Window open, close & workspace slide transitions"
            checked: HyprSettings.animationsEnabled
            onToggled: HyprSettings.setHypr("animations.enabled", !HyprSettings.animationsEnabled, "Animations")
        }
    }
}
