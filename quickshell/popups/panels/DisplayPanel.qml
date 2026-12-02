import QtQuick
import QtQuick.Layouts
import Quickshell
import "../.."
import ".."

// Reusable Display & Monitor Manager panel (multi-monitor presets, resolution/Hz,
// scale, rotation, and internal/DDC brightness).
ColumnLayout {
    id: root

    property bool showBack: false
    property bool active: false
    signal backClicked()

    readonly property var scaleChoices: [1.0, 1.2, 1.25, 1.5, 2.0]
    readonly property var rotationChoices: [
        { val: 0, label: "0°" },
        { val: 1, label: "90°" },
        { val: 2, label: "180°" },
        { val: 3, label: "270°" }
    ]
    readonly property var vrrChoices: [
        { val: 0, label: "Off" },
        { val: 1, label: "On" },
        { val: 2, label: "Fullscreen" }
    ]

    spacing: 12

    onActiveChanged: {
        if (active) {
            Display.refresh();
            Display.refreshDdc();
            Brightness.refresh();
        }
    }

    Component.onCompleted: {
        if (active) {
            Display.refresh();
            Display.refreshDdc();
            Brightness.refresh();
        }
    }

    PanelHeader {
        showBack: root.showBack
        glyph: "󰍹"
        title: "Displays"
        subtitle: Display.primarySummary
        onBackClicked: root.backClicked()

        IconButton {
            glyph: "󰆓"
            onClicked: Display.saveLayout()
        }

        IconButton {
            glyph: "󰑐"
            active: Display.busy
            onClicked: {
                Display.refresh();
                Display.refreshDdc();
            }
        }
    }

    Divider {}

    // ---- Multi-Monitor Layout Presets (shown when 2+ monitors are connected) ----
    ColumnLayout {
        visible: Display.count >= 2
        Layout.fillWidth: true
        spacing: 6

        SectionLabel {
            title: "LAYOUT PRESET"
            detail: Display.count + " connected"
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Repeater {
                model: [
                    { id: "extend",   glyph: "󰍺", label: "Extend" },
                    { id: "mirror",   glyph: "󰍹", label: "Mirror" },
                    { id: "external", glyph: "󰔂", label: "External" },
                    { id: "internal", glyph: "󰌢", label: "Built-in" }
                ]
                delegate: Rectangle {
                    id: presetBtn
                    required property var modelData
                    readonly property bool isCur: Display.activePreset === modelData.id

                    Layout.fillWidth: true
                    implicitHeight: 42
                    radius: Config.cornerRadius
                    color: isCur ? Theme.primary : (prMouse.containsMouse ? Theme.surface_variant : "transparent")
                    border.width: 1
                    border.color: isCur ? Theme.primary : Theme.outline_variant

                    Column {
                        anchors.centerIn: parent
                        spacing: 2
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: presetBtn.modelData.glyph
                            font.family: Theme.fontFamily; font.pixelSize: 13
                            color: presetBtn.isCur ? Theme.on_primary : Theme.foreground
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: presetBtn.modelData.label
                            font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: presetBtn.isCur
                            color: presetBtn.isCur ? Theme.on_primary : Theme.on_surface_variant
                        }
                    }

                    MouseArea {
                        id: prMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Display.setPreset(presetBtn.modelData.id)
                    }
                }
            }
        }

        // Relative External Display Placement (when Extended)
        RowLayout {
            visible: Display.activePreset === "extend"
            Layout.fillWidth: true
            spacing: 4

            Text {
                text: "EXTERNAL:"
                font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true
                color: Theme.on_surface_variant
            }

            Repeater {
                model: [
                    { id: "left",  label: "Left" },
                    { id: "right", label: "Right" },
                    { id: "above", label: "Above" },
                    { id: "below", label: "Below" }
                ]
                delegate: Rectangle {
                    id: plChip
                    required property var modelData
                    readonly property bool sel: Display.activePlacement === modelData.id
                    Layout.fillWidth: true
                    implicitHeight: 24
                    radius: Config.cornerRadius
                    color: sel ? Theme.primary : (plM.containsMouse ? Theme.surface_variant : "transparent")
                    border.width: 1
                    border.color: sel ? Theme.primary : Theme.outline_variant
                    Text {
                        anchors.centerIn: parent
                        text: plChip.modelData.label
                        font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: plChip.sel
                        color: plChip.sel ? Theme.on_primary : Theme.foreground
                    }
                    MouseArea {
                        id: plM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: Display.setRelativePlacement(plChip.modelData.id)
                    }
                }
            }
        }
    }

    EmptyState {
        visible: Display.monitors.length === 0
        glyph: "󰍹"
        title: "No displays detected"
        subtitle: "Click refresh to query Hyprland monitors"
    }

    // ---- Per-Monitor Cards ----
    Repeater {
        model: Display.monitors
        delegate: Rectangle {
            id: monCard
            required property var modelData
            readonly property bool isInt: Display.isInternal(modelData)
            readonly property var ddcInfo: Display.ddcMap[modelData.name] || null
            readonly property string curModeStr: modelData.width + "x" + modelData.height + "@" + Number(modelData.refreshRate).toFixed(2) + "Hz"
            property bool modesExpanded: false

            Layout.fillWidth: true
            implicitHeight: cardCol.implicitHeight + 20
            radius: Config.cornerRadius
            color: Theme.surface_variant
            border.width: 1
            border.color: modelData.focused ? Theme.alpha(Theme.primary, 0.55) : Theme.outline_variant

            ColumnLayout {
                id: cardCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 10
                spacing: 8

                // Monitor header
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        text: monCard.isInt ? "󰌢" : "󰍹"
                        font.family: Theme.fontFamily; font.pixelSize: 16
                        color: monCard.modelData.disabled ? Theme.outline : Theme.primary
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1
                        Text {
                            Layout.fillWidth: true
                            text: monCard.modelData.name + (monCard.isInt ? "  (Built-in)" : "")
                            elide: Text.ElideRight
                            font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true
                            color: monCard.modelData.disabled ? Theme.on_surface_variant : Theme.foreground
                        }
                        Text {
                            Layout.fillWidth: true
                            text: monCard.modelData.disabled
                                  ? "Disabled"
                                  : (Display.formatMode(monCard.modelData) + "  ·  "
                                     + Number(monCard.modelData.scale || 1).toFixed(2).replace(/\.?0+$/, "") + "×"
                                     + (monCard.modelData.mirrorOf !== "none" ? ("  ·  Mirror of " + monCard.modelData.mirrorOf) : ""))
                            elide: Text.ElideRight
                            font.family: Theme.fontFamily; font.pixelSize: 10
                            color: Theme.on_surface_variant
                        }
                    }

                    ToggleSwitch {
                        visible: Display.count >= 2
                        checked: !monCard.modelData.disabled
                        interactive: monCard.modelData.disabled || Display.enabledCount > 1
                        onToggled: Display.applyMonitor(monCard.modelData, { disabled: !monCard.modelData.disabled })
                    }
                }

                // Scale selector
                ColumnLayout {
                    visible: !monCard.modelData.disabled
                    Layout.fillWidth: true
                    spacing: 4

                    Text {
                        text: "SCALE"
                        font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true; font.letterSpacing: 0.6
                        color: Theme.on_surface_variant
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 4

                        Repeater {
                            model: root.scaleChoices
                            delegate: Rectangle {
                                id: scChip
                                required property real modelData
                                readonly property bool active: Math.abs(Number(monCard.modelData.scale || 1) - modelData) < 0.03

                                Layout.fillWidth: true
                                implicitHeight: 24
                                radius: Config.cornerRadius
                                color: active ? Theme.primary : (scM.containsMouse ? Theme.surface : "transparent")
                                border.width: 1
                                border.color: active ? Theme.primary : Theme.outline_variant

                                Text {
                                    anchors.centerIn: parent
                                    text: scChip.modelData + "×"
                                    font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: scChip.active
                                    color: scChip.active ? Theme.on_primary : Theme.foreground
                                }

                                MouseArea {
                                    id: scM
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Display.applyMonitor(monCard.modelData, { scale: scChip.modelData })
                                }
                            }
                        }
                    }
                }

                // Rotation selector
                ColumnLayout {
                    visible: !monCard.modelData.disabled
                    Layout.fillWidth: true
                    spacing: 4

                    Text {
                        text: "ROTATION"
                        font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true; font.letterSpacing: 0.6
                        color: Theme.on_surface_variant
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 4

                        Repeater {
                            model: root.rotationChoices
                            delegate: Rectangle {
                                id: rotChip
                                required property var modelData
                                readonly property bool active: Number(monCard.modelData.transform || 0) === modelData.val

                                Layout.fillWidth: true
                                implicitHeight: 24
                                radius: Config.cornerRadius
                                color: active ? Theme.primary : (rM.containsMouse ? Theme.surface : "transparent")
                                border.width: 1
                                border.color: active ? Theme.primary : Theme.outline_variant

                                Text {
                                    anchors.centerIn: parent
                                    text: rotChip.modelData.label
                                    font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: rotChip.active
                                    color: rotChip.active ? Theme.on_primary : Theme.foreground
                                }

                                MouseArea {
                                    id: rM
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Display.applyMonitor(monCard.modelData, { transform: rotChip.modelData.val })
                                }
                            }
                        }
                    }
                }

                // Resolution & refresh rate selector (collapsible when many modes exist)
                ColumnLayout {
                    visible: !monCard.modelData.disabled && monCard.modelData.availableModes.length > 1
                    Layout.fillWidth: true
                    spacing: 4

                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            Layout.fillWidth: true
                            text: "RESOLUTION & REFRESH"
                            font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true; font.letterSpacing: 0.6
                            color: Theme.on_surface_variant
                        }
                        Text {
                            visible: monCard.modelData.availableModes.length > 4
                            text: monCard.modesExpanded ? "Hide" : ("All (" + monCard.modelData.availableModes.length + ")")
                            font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true
                            color: Theme.primary
                            MouseArea {
                                anchors.fill: parent; anchors.margins: -4
                                cursorShape: Qt.PointingHandCursor
                                onClicked: monCard.modesExpanded = !monCard.modesExpanded
                            }
                        }
                    }

                    Flow {
                        Layout.fillWidth: true
                        spacing: 4

                        Repeater {
                            model: monCard.modesExpanded
                                   ? monCard.modelData.availableModes
                                   : monCard.modelData.availableModes.slice(0, 4)
                            delegate: Rectangle {
                                id: mChip
                                required property string modelData
                                readonly property bool active: mChip.modelData === monCard.curModeStr
                                    || mChip.modelData.indexOf(monCard.modelData.width + "x" + monCard.modelData.height + "@" + Math.round(monCard.modelData.refreshRate)) === 0

                                width: mLbl.implicitWidth + 14
                                height: 24
                                radius: Config.cornerRadius
                                color: active ? Theme.primary : (mM.containsMouse ? Theme.surface : "transparent")
                                border.width: 1
                                border.color: active ? Theme.primary : Theme.outline_variant

                                Text {
                                    id: mLbl
                                    anchors.centerIn: parent
                                    text: mChip.modelData.replace(/\.00Hz$/, "Hz")
                                    font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: mChip.active
                                    color: mChip.active ? Theme.on_primary : Theme.foreground
                                }

                                MouseArea {
                                    id: mM
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Display.applyMonitor(monCard.modelData, { mode: mChip.modelData })
                                }
                            }
                        }
                    }
                }

                // Variable Refresh Rate (Adaptive Sync / VRR) selector
                ColumnLayout {
                    visible: !monCard.modelData.disabled
                    Layout.fillWidth: true
                    spacing: 4

                    Text {
                        text: "ADAPTIVE SYNC (VRR)"
                        font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true; font.letterSpacing: 0.6
                        color: Theme.on_surface_variant
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 4

                        Repeater {
                            model: root.vrrChoices
                            delegate: Rectangle {
                                id: vrrChip
                                required property var modelData
                                readonly property int curVrr: typeof monCard.modelData.vrr === "number"
                                    ? monCard.modelData.vrr
                                    : (monCard.modelData.vrr ? 1 : 0)
                                readonly property bool active: curVrr === modelData.val

                                Layout.fillWidth: true
                                implicitHeight: 24
                                radius: Config.cornerRadius
                                color: active ? Theme.primary : (vrrM.containsMouse ? Theme.surface : "transparent")
                                border.width: 1
                                border.color: active ? Theme.primary : Theme.outline_variant

                                Text {
                                    anchors.centerIn: parent
                                    text: vrrChip.modelData.label
                                    font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: vrrChip.active
                                    color: vrrChip.active ? Theme.on_primary : Theme.foreground
                                }

                                MouseArea {
                                    id: vrrM
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Display.setVrr(monCard.modelData.name, vrrChip.modelData.val)
                                }
                            }
                        }
                    }
                }

                // Internal backlight brightness slider
                QsSlider {
                    visible: !monCard.modelData.disabled && monCard.isInt && Brightness.available
                    glyph: Brightness.percent <= 30 ? "󰃞" : (Brightness.percent <= 70 ? "󰃟" : "󰃠")
                    value: Brightness.percent / 100.0
                    onGlyphClicked: Brightness.set(Brightness.percent <= 25 ? 80 : 25)
                    onMoved: (v) => Brightness.set(Math.max(1, Math.round(v * 100)))
                }

                // External monitor DDC/CI brightness slider (when ddcutil detects this display)
                QsSlider {
                    visible: !monCard.modelData.disabled && !monCard.isInt && Display.ddcAvailable && monCard.ddcInfo !== null
                    glyph: "󰃠"
                    value: monCard.ddcInfo ? (monCard.ddcInfo.percent / 100.0) : 0.5
                    onGlyphClicked: { if (monCard.ddcInfo) Display.setExternalBrightness(monCard.ddcInfo.bus, monCard.ddcInfo.percent <= 25 ? 80 : 25); }
                    onMoved: (v) => { if (monCard.ddcInfo) Display.setExternalBrightness(monCard.ddcInfo.bus, Math.round(v * 100)); }
                }
            }
        }
    }

    // Save / Reset persistent monitor layout bar
    RowLayout {
        visible: Display.monitors.length > 0
        Layout.fillWidth: true
        spacing: 6

        FooterButton {
            Layout.fillWidth: true
            glyph: "󰆓"
            label: "Save Layout"
            onClicked: Display.saveLayout()
        }

        Rectangle {
            Layout.preferredWidth: 82
            Layout.preferredHeight: 32
            radius: Config.cornerRadius
            color: rstLM.containsMouse ? Theme.alpha(Theme.error, 0.2) : "transparent"
            border.width: 1
            border.color: Theme.outline_variant
            Text {
                anchors.centerIn: parent
                text: "Reset"
                color: rstLM.containsMouse ? Theme.error : Theme.on_surface_variant
                font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true
            }
            MouseArea {
                id: rstLM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                onClicked: Display.resetSavedLayout()
            }
        }
    }
}
