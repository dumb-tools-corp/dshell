import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import ".."
import "../modules"
import "../popups"

PanelWindow {
    id: barWindow

    required property var modelData
    screen: modelData

    anchors {
        top: true
        left: true
        right: true
    }
    margins {
        left: Theme.barMargin
        right: Theme.barMargin
        top: Theme.barMargin
    }

    implicitHeight: Theme.barHeight
    color: "transparent"

    // In auto-hide mode, reserve zero screen space so tiled/maximized apps never
    // resize, and float on Overlay so the sliding bar sits cleanly on top of apps.
    exclusionMode: Config.autoHideBar ? ExclusionMode.Ignore : ExclusionMode.Auto
    WlrLayershell.layer: Config.autoHideBar ? WlrLayer.Overlay : WlrLayer.Top
    WlrLayershell.namespace: "quickshell"

    // When auto-hidden, shrink the Wayland input region to a 2px top hover edge
    // so clicks pass straight through to browser tabs / app titlebars underneath.
    mask: Region {
        item: inputMaskItem
    }

    property string activePopup: ""
    property string _closingPopup: ""
    property string _prevActivePopup: ""
    property var notifications: null
    property var trayItem: null
    property var trayAnchor: null
    readonly property bool pointerInsideBar: hoverSensor.hovered

    // ---- Shared lightweight bar hover tooltip host ----
    property var tooltipAnchor: null
    property string tooltipText: ""
    property bool tooltipVisible: false

    Timer {
        id: tooltipDelay
        interval: 320
        repeat: false
        onTriggered: {
            if (barWindow.tooltipAnchor && barWindow.tooltipText.length > 0
                    && barWindow.activePopup === "" && barWindow.pointerInsideBar) {
                barWindow.tooltipVisible = true;
            }
        }
    }

    function showTooltip(anchor, text) {
        if (!anchor || !text || barWindow.activePopup !== "") {
            hideTooltip(anchor);
            return;
        }
        const alreadyShowing = barWindow.tooltipVisible;
        barWindow.tooltipAnchor = anchor;
        barWindow.tooltipText = String(text);
        if (alreadyShowing) {
            tooltipDelay.stop();
            barWindow.tooltipVisible = true;
        } else {
            tooltipDelay.restart();
        }
    }

    function updateTooltip(anchor, text) {
        if (barWindow.tooltipAnchor === anchor) {
            barWindow.tooltipText = String(text || "");
            if (barWindow.tooltipText.length === 0) barWindow.tooltipVisible = false;
        }
    }

    function hideTooltip(anchor) {
        if (anchor && barWindow.tooltipAnchor && barWindow.tooltipAnchor !== anchor) return;
        tooltipDelay.stop();
        barWindow.tooltipVisible = false;
        barWindow.tooltipAnchor = null;
    }

    onPointerInsideBarChanged: if (!pointerInsideBar) hideTooltip(null)

    // Auto-hide keeps a tiny hover target at the top edge so the bar can
    // always be revealed without reserving the full bar height.
    property bool barShown: !Config.autoHideBar
    readonly property int revealHeight: 2

    // ---- Transparent Bar & Smart Per-Zone Brightness/Whiteness Contrast ----
    readonly property real effectiveBgAlpha: Config.barTransparent
        ? Math.max(0.0, Math.min(0.65, Config.barOpacity))
        : (Config.autoHideBar ? Math.min(0.95, Math.max(0.0, Config.barOpacity)) : Math.max(0.0, Math.min(1.0, Config.barOpacity)))

    readonly property bool smartContrastActive: Config.barSmartContrast && (Config.barTransparent || effectiveBgAlpha < 0.55)

    property bool leftLightBg: !Theme.isDark
    property bool centerLightBg: !Theme.isDark
    property bool rightLightBg: !Theme.isDark
    property bool leftBusy: false
    property bool centerBusy: false
    property bool rightBusy: false
    property real leftScore: 0.0
    property real centerScore: 0.0
    property real rightScore: 0.0

    readonly property color leftFg: smartContrastActive ? (leftLightBg ? "#101016" : "#f8f8fc") : Theme.foreground
    readonly property color leftMuted: smartContrastActive ? (leftLightBg ? "#343440" : "#c6c6d2") : Theme.color7
    readonly property color leftWsMuted: smartContrastActive ? (leftLightBg ? "#2c2c38" : "#e2e2ec") : Theme.color15
    readonly property color leftHover: smartContrastActive ? (leftLightBg ? Qt.rgba(0, 0, 0, 0.11) : Qt.rgba(1, 1, 1, 0.14)) : Theme.alpha(Theme.foreground, 0.08)
    readonly property color leftHalo: leftLightBg ? Qt.rgba(1, 1, 1, 0.65) : Qt.rgba(0, 0, 0, 0.55)

    readonly property color centerFg: smartContrastActive ? (centerLightBg ? "#101016" : "#f8f8fc") : Theme.foreground
    readonly property color centerHover: smartContrastActive ? (centerLightBg ? Qt.rgba(0, 0, 0, 0.11) : Qt.rgba(1, 1, 1, 0.14)) : Theme.alpha(Theme.foreground, 0.08)
    readonly property color centerHalo: centerLightBg ? Qt.rgba(1, 1, 1, 0.65) : Qt.rgba(0, 0, 0, 0.55)

    readonly property color rightFg: smartContrastActive ? (rightLightBg ? "#101016" : "#f8f8fc") : Theme.foreground
    readonly property color rightMuted: smartContrastActive ? (rightLightBg ? "#343440" : "#c6c6d2") : Theme.color7
    readonly property color rightHover: smartContrastActive ? (rightLightBg ? Qt.rgba(0, 0, 0, 0.11) : Qt.rgba(1, 1, 1, 0.14)) : Theme.alpha(Theme.foreground, 0.08)
    readonly property color rightHalo: rightLightBg ? Qt.rgba(1, 1, 1, 0.65) : Qt.rgba(0, 0, 0, 0.55)
    readonly property color dividerColor: smartContrastActive ? (rightLightBg ? Qt.rgba(0, 0, 0, 0.28) : Qt.rgba(1, 1, 1, 0.30)) : Theme.outline

    function monitorOffset() {
        const mons = (Hyprland.monitors && Hyprland.monitors.values) ? Hyprland.monitors.values : [];
        const sName = barWindow.screen ? barWindow.screen.name : "";
        for (let i = 0; i < mons.length; i++) {
            const m = mons[i];
            if (m && m.name === sName) {
                return { x: Math.round(Number(m.x) || 0), y: Math.round(Number(m.y) || 0) };
            }
        }
        return { x: 0, y: 0 };
    }

    function requestLumaSample() {
        if (!barWindow.smartContrastActive || !barWindow.visible || !barWindow.barShown) {
            Theme.barSmartState = {
                active: false,
                leftLight: false, leftScore: 0,
                centerLight: false, centerScore: 0,
                rightLight: false, rightScore: 0
            };
            return;
        }
        if (lumaProc.running) return;
        const off = barWindow.monitorOffset();
        const gx = off.x + Theme.barMargin;
        const gy = off.y + Theme.barMargin;
        const gw = Math.max(120, Math.round(barWindow.width || (barWindow.screen ? barWindow.screen.width : 1600)));
        const gh = Math.max(12, Math.round(Theme.barHeight));
        lumaProc.command = [
            "python3",
            Quickshell.shellPath("scripts/bar_luma.py"),
            String(gx), String(gy), String(gw), String(gh)
        ];
        lumaProc.running = true;
    }

    Process {
        id: lumaProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const res = JSON.parse(text);
                    if (!res || !res.ok) return;
                    const a = barWindow.effectiveBgAlpha;
                    const surfLuma = 0.2126 * Theme.surface.r + 0.7152 * Theme.surface.g + 0.0722 * Theme.surface.b;
                    function evalZone(z, prevLight) {
                        const raw = Number(z && z.score !== undefined ? z.score : 0.1);
                        const blended = raw * (1.0 - a) + surfLuma * a;
                        const isLight = prevLight ? (blended > 0.42) : (blended > 0.52);
                        const busy = (Number(z && z.spread || 0) > 0.26) && (a < 0.25);
                        return { isLight: isLight, score: blended, busy: busy };
                    }
                    const l = evalZone(res.left, barWindow.leftLightBg);
                    const c = evalZone(res.center, barWindow.centerLightBg);
                    const r = evalZone(res.right, barWindow.rightLightBg);
                    barWindow.leftLightBg = l.isLight;
                    barWindow.centerLightBg = c.isLight;
                    barWindow.rightLightBg = r.isLight;
                    barWindow.leftBusy = l.busy;
                    barWindow.centerBusy = c.busy;
                    barWindow.rightBusy = r.busy;
                    barWindow.leftScore = l.score;
                    barWindow.centerScore = c.score;
                    barWindow.rightScore = r.score;
                    Theme.barSmartState = {
                        active: true,
                        leftLight: l.isLight, leftScore: Math.round(l.score * 100),
                        centerLight: c.isLight, centerScore: Math.round(c.score * 100),
                        rightLight: r.isLight, rightScore: Math.round(r.score * 100)
                    };
                } catch (e) {}
            }
        }
    }

    Timer {
        id: lumaDebounce
        interval: 220
        repeat: false
        onTriggered: barWindow.requestLumaSample()
    }

    Timer {
        id: lumaPeriodic
        interval: 2600
        repeat: true
        running: barWindow.smartContrastActive && barWindow.visible && barWindow.barShown
        onTriggered: barWindow.requestLumaSample()
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (!barWindow.smartContrastActive) return;
            const name = event ? String(event.name || "") : "";
            if (name === "workspace" || name === "activewindow" || name === "openwindow"
                    || name === "closewindow" || name === "fullscreen" || name === "movewindow") {
                lumaDebounce.restart();
            }
        }
    }

    Connections {
        target: Theme
        function onLastTextChanged() { if (barWindow.smartContrastActive) lumaDebounce.restart(); }
        function onModeChanged() { if (barWindow.smartContrastActive) lumaDebounce.restart(); }
    }

    onSmartContrastActiveChanged: lumaDebounce.restart()
    onEffectiveBgAlphaChanged: if (smartContrastActive) lumaDebounce.restart()
    onBarShownChanged: if (barShown && smartContrastActive) lumaDebounce.restart()

    Item {
        id: inputMaskItem
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: (Config.autoHideBar && !barWindow.barShown) ? barWindow.revealHeight : barWindow.height
    }

    Timer {
        id: hideTimer
        interval: 380
        repeat: false
        onTriggered: {
            if (Config.autoHideBar
                    && !hoverSensor.hovered
                    && barWindow.activePopup === "") {
                barWindow.barShown = false;
            }
        }
    }

    Component.onCompleted: {
        if (Config.autoHideBar) {
            barShown = false;
            hideTimer.start();
        }
        if (smartContrastActive) {
            lumaDebounce.restart();
        }
    }

    Connections {
        target: Config

        function onAutoHideBarChanged() {
            if (!Config.autoHideBar) {
                hideTimer.stop();
                barWindow.barShown = true;
            } else if (!hoverSensor.hovered && barWindow.activePopup === "") {
                hideTimer.restart();
            }
        }
    }

    Timer {
        id: popupUnloadTimer
        interval: 180
        repeat: false
        onTriggered: barWindow._closingPopup = ""
    }

    onActivePopupChanged: {
        if (activePopup !== "") hideTooltip(null);
        const prev = _prevActivePopup;
        _prevActivePopup = activePopup;
        if (prev !== "" && prev !== activePopup && prev !== "battery" && prev !== "settings") {
            _closingPopup = prev;
            popupUnloadTimer.restart();
        } else if (activePopup !== "" && activePopup === _closingPopup) {
            _closingPopup = "";
            popupUnloadTimer.stop();
        }

        if (activePopup !== "") {
            hideTimer.stop();
            barWindow.barShown = true;
        } else if (Config.autoHideBar && !hoverSensor.hovered) {
            hideTimer.restart();
        }
    }

    // Clicks pass through the transparent bar area except where modules
    // provide their own controls. This area only handles empty-space clicks.
    MouseArea {
        anchors.fill: parent
        z: -1
        onClicked: barWindow.activePopup = ""
    }

    // HoverHandler observes pointer movement without sitting above the
    // modules or intercepting their hover and click interactions.
    Item {
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: (Config.autoHideBar && !barWindow.barShown) ? barWindow.revealHeight : parent.height
        z: 10

        HoverHandler {
            id: hoverSensor

            onHoveredChanged: {
                if (hovered) {
                    hideTimer.stop();
                    barWindow.barShown = true;
                } else if (Config.autoHideBar && barWindow.activePopup === "") {
                    hideTimer.restart();
                }
            }
        }
    }

    Item {
        id: barContent
        width: parent.width
        height: parent.height
        y: (Config.autoHideBar && !barWindow.barShown) ? -Theme.barHeight : 0
        opacity: (Config.autoHideBar && !barWindow.barShown) ? 0.0 : 1.0

        Behavior on y {
            NumberAnimation {
                duration: 200
                easing.type: Easing.OutCubic
            }
        }
        Behavior on opacity {
            NumberAnimation {
                duration: 160
                easing.type: Easing.OutCubic
            }
        }

        // Background surface slides with barContent so hidden state is completely invisible.
        Rectangle {
            anchors.fill: parent
            radius: Theme.barMargin > 0 ? Theme.barRadius : 0
            color: Theme.alpha(Theme.surface, barWindow.effectiveBgAlpha)
            border.width: (Config.autoHideBar && barWindow.effectiveBgAlpha > 0.15) ? 1 : 0
            border.color: Theme.outline_variant
            Behavior on color { ColorAnimation { duration: 180 } }
        }

        Row {
            id: leftModules
            anchors.left: parent.left
            anchors.leftMargin: 0
            anchors.verticalCenter: parent.verticalCenter
            spacing: 0

            Workspaces {
                parentBar: barWindow
                visible: Config.showWorkspaces
                fgColor: barWindow.leftFg
                mutedColor: barWindow.leftWsMuted
                hoverColor: barWindow.leftHover
                textHalo: barWindow.smartContrastActive && barWindow.leftBusy
                haloColor: barWindow.leftHalo
            }

            MprisModule {
                id: mprisMod
                parentBar: barWindow
                visible: Config.showMpris
                fgColor: barWindow.leftFg
                mutedColor: barWindow.leftMuted
                hoverColor: barWindow.leftHover
                textHalo: barWindow.smartContrastActive && barWindow.leftBusy
                haloColor: barWindow.leftHalo
            }

            Item {
                width: activityMod.visible ? 6 : 0
                height: Theme.barHeight
            }

            ActivityPillModule {
                id: activityMod
                parentBar: barWindow
                fgColor: barWindow.leftFg
                hoverColor: barWindow.leftHover
                textHalo: barWindow.smartContrastActive && barWindow.leftBusy
                haloColor: barWindow.leftHalo
            }
        }

        ClockModule {
            id: clockMod
            anchors.centerIn: parent
            parentBar: barWindow
            visible: Config.showClock
            fgColor: barWindow.centerFg
            hoverColor: barWindow.centerHover
            textHalo: barWindow.smartContrastActive && barWindow.centerBusy
            haloColor: barWindow.centerHalo
        }

        Row {
            id: rightModules
            anchors.right: parent.right
            anchors.rightMargin: 2
            anchors.verticalCenter: parent.verticalCenter
            spacing: 0

            SystemTrayModule {
                id: trayMod
                parentBar: barWindow
                visible: Config.showTray
                fgColor: barWindow.rightFg
                hoverColor: barWindow.rightHover
            }

            BluetoothModule {
                id: btMod
                parentBar: barWindow
                visible: Config.showBluetooth
                fgColor: barWindow.rightFg
                mutedColor: barWindow.rightMuted
                hoverColor: barWindow.rightHover
                textHalo: barWindow.smartContrastActive && barWindow.rightBusy
                haloColor: barWindow.rightHalo
            }

            CaffeineModule {
                parentBar: barWindow
                visible: Config.showCaffeine
                fgColor: barWindow.rightFg
                mutedColor: barWindow.rightMuted
                hoverColor: barWindow.rightHover
                textHalo: barWindow.smartContrastActive && barWindow.rightBusy
                haloColor: barWindow.rightHalo
            }

            NetworkModule {
                id: netMod
                parentBar: barWindow
                visible: Config.showNetwork
                fgColor: barWindow.rightFg
                mutedColor: barWindow.rightMuted
                hoverColor: barWindow.rightHover
                textHalo: barWindow.smartContrastActive && barWindow.rightBusy
                haloColor: barWindow.rightHalo
            }

            // Keep the subtle separators between the right-side status groups.
            Item {
                width: 10
                height: Theme.barHeight
                Rectangle {
                    anchors.centerIn: parent
                    width: 1
                    height: 14
                    radius: Config.cornerRadius
                    color: barWindow.dividerColor
                    Behavior on color { ColorAnimation { duration: 200 } }
                }
            }

            VolumeModule {
                id: volMod
                parentBar: barWindow
                fgColor: barWindow.rightFg
                mutedColor: barWindow.rightMuted
                hoverColor: barWindow.rightHover
                textHalo: barWindow.smartContrastActive && barWindow.rightBusy
                haloColor: barWindow.rightHalo
            }

            NotificationBellModule {
                id: bellMod
                parentBar: barWindow
                notifications: barWindow.notifications
                visible: Config.showNotificationsBell
                fgColor: barWindow.rightFg
                mutedColor: barWindow.rightMuted
                hoverColor: barWindow.rightHover
                textHalo: barWindow.smartContrastActive && barWindow.rightBusy
                haloColor: barWindow.rightHalo
            }

            Item {
                width: Config.showBattery ? 10 : 0
                height: Theme.barHeight
                visible: Config.showBattery
                Rectangle {
                    anchors.centerIn: parent
                    width: 1
                    height: 14
                    radius: Config.cornerRadius
                    color: barWindow.dividerColor
                    Behavior on color { ColorAnimation { duration: 200 } }
                }
            }

            BatteryModule {
                id: batMod
                parentBar: barWindow
                visible: Config.showBattery
                fgColor: barWindow.rightFg
                hoverColor: barWindow.rightHover
                textHalo: barWindow.smartContrastActive && barWindow.rightBusy
                haloColor: barWindow.rightHalo
            }
        }

        // Visually and spatially invisible top-right corner trigger behind the charger/battery icon.
        Item {
            id: settingsCornerHotspot
            anchors.top: parent.top
            anchors.right: parent.right
            width: 10
            height: parent.height
            z: 25

            MouseArea {
                anchors.fill: parent
                hoverEnabled: false
                onClicked: barWindow.activePopup = (barWindow.activePopup === "settings" ? "" : "settings")
            }
        }
    }

    // Lazy-load bar popups on demand (and unload after their close animation completes)
    // to minimize idle memory, except Battery and General Settings which stay pre-loaded.
    LazyLoader {
        activeAsync: barWindow.activePopup === "wifi" || barWindow._closingPopup === "wifi"
        WifiPopup {
            parentBar: barWindow
            anchorItem: netMod
            open: barWindow.activePopup === "wifi"
        }
    }

    LazyLoader {
        activeAsync: barWindow.activePopup === "volume" || barWindow._closingPopup === "volume"
        VolumePopup {
            parentBar: barWindow
            anchorItem: volMod
            open: barWindow.activePopup === "volume"
        }
    }

    LazyLoader {
        activeAsync: barWindow.activePopup === "bluetooth" || barWindow._closingPopup === "bluetooth"
        BluetoothPopup {
            parentBar: barWindow
            anchorItem: btMod
            open: barWindow.activePopup === "bluetooth"
        }
    }

    // Keep Battery and General Settings pre-loaded for instant opening.
    BatteryPopup {
        id: batteryPopup
        parentBar: barWindow
        anchorItem: batMod
        open: barWindow.activePopup === "battery"
    }

    LazyLoader {
        activeAsync: barWindow.activePopup === "traymenu" || barWindow._closingPopup === "traymenu"
        TrayMenuPopup {
            parentBar: barWindow
            anchorItem: barWindow.trayAnchor
            open: barWindow.activePopup === "traymenu"
        }
    }

    LazyLoader {
        activeAsync: barWindow.activePopup === "calendar" || barWindow._closingPopup === "calendar"
        CalendarPopup {
            parentBar: barWindow
            anchorItem: clockMod
            open: barWindow.activePopup === "calendar"
        }
    }

    LazyLoader {
        activeAsync: barWindow.activePopup === "clockformat" || barWindow._closingPopup === "clockformat"
        ClockFormatPopup {
            parentBar: barWindow
            anchorItem: clockMod
            open: barWindow.activePopup === "clockformat"
        }
    }

    LazyLoader {
        activeAsync: barWindow.activePopup === "mpris" || barWindow._closingPopup === "mpris"
        MprisPopup {
            parentBar: barWindow
            anchorItem: mprisMod
            player: mprisMod.activePlayer
            open: barWindow.activePopup === "mpris"
        }
    }

    SettingsPopup {
        id: settingsPopup
        parentBar: barWindow
        anchorItem: settingsCornerHotspot
        open: barWindow.activePopup === "settings"
    }

    // Shared bar icon hover tooltip (lazy-loaded, non-interactive click-through overlay)
    LazyLoader {
        active: barWindow.tooltipVisible && barWindow.tooltipAnchor !== null && barWindow.tooltipText.length > 0

        PanelWindow {
            id: tooltipWin
            screen: barWindow.screen
            anchors { top: true; left: true }
            margins.top: barWindow.margins.top + barWindow.height + Theme.popupGapTop
            margins.left: {
                if (!barWindow.tooltipAnchor) return Theme.popupGapLeft;
                const p = barWindow.tooltipAnchor.mapToItem(null, 0, 0);
                const screenW = barWindow.width + barWindow.margins.left + barWindow.margins.right;
                const desired = p.x + barWindow.margins.left + barWindow.tooltipAnchor.width / 2 - implicitWidth / 2;
                return Math.round(Math.max(Theme.popupGapLeft, Math.min(screenW - implicitWidth - Theme.popupGapRight, desired)));
            }
            implicitWidth: Math.min(300, Math.ceil(tipText.implicitWidth) + 20)
            implicitHeight: Math.ceil(tipText.implicitHeight) + 14
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-tooltip"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            mask: Region {}

            Rectangle {
                anchors.fill: parent
                radius: Theme.popupRadius
                color: Theme.alpha(Theme.surface, 0.96)
                border.width: Theme.popupBorderWidth
                border.color: Theme.popupBorderColor

                Text {
                    id: tipText
                    anchors.centerIn: parent
                    width: Math.min(280, implicitWidth)
                    text: barWindow.tooltipText
                    wrapMode: Text.WordWrap
                    lineHeight: 1.25
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.foreground
                }
            }
        }
    }
}
