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
        visible: root.matchCard("hyprland gaps in out border size rounding layout dwindle master scrolling monocle floating windows")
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
            title: "Workspace layout"
            subtitle: "Default Hyprland layout for workspaces"
            currentValue: HyprSettings.layout
            choices: [
                { label: "Dwindle",   value: "dwindle" },
                { label: "Master",    value: "master" },
                { label: "Scrolling", value: "scrolling" },
                { label: "Monocle",   value: "monocle" },
                { label: "Floating",  value: "lua:floating" }
            ]
            onPicked: (v) => HyprSettings.setHypr("general.layout", v, "Hyprland layout")
        }
    }

    SettingCard {
        visible: root.matchCard("floating snap split tiling windows 11 drag edge quarter halves thirds columns assist layouts bar unsnap gap threshold direction")
        heading: "FLOATING SNAP & SPLIT TILING"
        detail: "Active in lua:floating"

        SettingToggleRow {
            title: "Drag-to-snap window splitting"
            subtitle: "Show Windows 11-style split & tiling zones when dragging floating windows"
            checked: Config.floatSnapEnabled
            onToggled: HyprSettings.setConfig("floatSnapEnabled", !Config.floatSnapEnabled, "Floating snap tiling")
        }
        Divider { visible: Config.floatSnapEnabled }
        SettingToggleRow {
            visible: Config.floatSnapEnabled
            title: "Top-edge Snap Layouts bar"
            subtitle: "Drag upward to top-center to choose 50/50, 67/33, 1+2, 3-col, 2×2, or stack"
            checked: Config.floatSnapTopBar
            onToggled: HyprSettings.setConfig("floatSnapTopBar", !Config.floatSnapTopBar, "Snap Layouts bar")
        }
        Divider { visible: Config.floatSnapEnabled }
        SettingToggleRow {
            visible: Config.floatSnapEnabled
            title: "Directional travel & corner splits"
            subtitle: "Use drag direction & corners for quarters, top/bottom splits, and focus layouts"
            checked: Config.floatSnapDirectional
            onToggled: HyprSettings.setConfig("floatSnapDirectional", !Config.floatSnapDirectional, "Directional splits")
        }
        Divider { visible: Config.floatSnapEnabled }
        SettingToggleRow {
            visible: Config.floatSnapEnabled
            title: "Snap Assist companion picker"
            subtitle: "After snapping to a half/split, offer open windows to fill the remaining side"
            checked: Config.floatSnapAssist
            onToggled: HyprSettings.setConfig("floatSnapAssist", !Config.floatSnapAssist, "Snap Assist")
        }
        Divider { visible: Config.floatSnapEnabled }
        SettingToggleRow {
            visible: Config.floatSnapEnabled
            title: "Restore floating size on unsnap"
            subtitle: "Dragging a snapped window away restores its pre-snap floating dimensions"
            checked: Config.floatSnapUnsnapOnDrag
            onToggled: HyprSettings.setConfig("floatSnapUnsnapOnDrag", !Config.floatSnapUnsnapOnDrag, "Unsnap on drag")
        }
        Divider { visible: Config.floatSnapEnabled }
        SettingChoiceRow {
            visible: Config.floatSnapEnabled
            title: "Side-edge split mode"
            subtitle: "Default split ratio when dragging a window to the left or right edge"
            currentValue: Config.floatSnapSideMode
            choices: [
                { label: "50 / 50",  value: "halves" },
                { label: "67 / 33",  value: "thirds" },
                { label: "3 Cols",   value: "columns" }
            ]
            onPicked: (v) => HyprSettings.setConfig("floatSnapSideMode", v, "Side split mode")
        }
        Divider { visible: Config.floatSnapEnabled }
        SettingChoiceRow {
            visible: Config.floatSnapEnabled
            title: "Top-edge drag action"
            subtitle: "Action when dragging a window to the top edge"
            currentValue: Config.floatSnapTopAction
            choices: [
                { label: "Layouts + Max", value: "layouts" },
                { label: "Maximize",      value: "maximize" },
                { label: "Top Half",      value: "top_half" }
            ]
            onPicked: (v) => HyprSettings.setConfig("floatSnapTopAction", v, "Top-edge action")
        }
        Divider { visible: Config.floatSnapEnabled }
        SettingStepperRow {
            visible: Config.floatSnapEnabled
            title: "Edge trigger sensitivity"
            subtitle: "Distance from screen edge that activates snap preview"
            value: Config.floatSnapEdgeThreshold; minVal: 12; maxVal: 48; step: 4; suffix: "px"
            onChanged: (v) => HyprSettings.setConfig("floatSnapEdgeThreshold", v, "Snap trigger distance")
        }
        Divider { visible: Config.floatSnapEnabled }
        SettingStepperRow {
            visible: Config.floatSnapEnabled
            title: "Snap tiling gap"
            subtitle: "Spacing around and between snapped floating windows"
            value: Config.floatSnapGap; minVal: 0; maxVal: 24; step: 2; suffix: "px"
            onChanged: (v) => HyprSettings.setConfig("floatSnapGap", v, "Snap gap")
        }
        Divider { visible: Config.floatSnapEnabled }
        SettingChoiceRow {
            visible: Config.floatSnapEnabled
            title: "Auto-snap after preview"
            subtitle: "Automatically commit the snap tile after holding a preview zone"
            currentValue: Config.floatSnapAutoCommitMs
            choices: [
                { label: "Off",  value: 0 },
                { label: "1.0s", value: 1000 },
                { label: "1.5s", value: 1500 },
                { label: "2.0s", value: 2000 },
                { label: "3.0s", value: 3000 }
            ]
            onPicked: (v) => HyprSettings.setConfig("floatSnapAutoCommitMs", v, "Auto-snap delay")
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
