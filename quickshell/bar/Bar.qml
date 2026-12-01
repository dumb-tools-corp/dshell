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

    readonly property bool isBottom: Config.barPosition === "bottom"

    anchors {
        top: !barWindow.isBottom
        bottom: barWindow.isBottom
        left: true
        right: true
    }
    margins {
        left: Theme.barMargin
        right: Theme.barMargin
        top: barWindow.isBottom ? 0 : Theme.barMargin
        bottom: barWindow.isBottom ? Theme.barMargin : 0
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

    // ---- Transparent Bar & Per-Module Wallpaper-Based Smart Contrast ----
    readonly property real effectiveBgAlpha: Config.barTransparent
        ? Math.max(0.0, Math.min(0.65, Config.barOpacity))
        : (Config.autoHideBar ? Math.min(0.95, Math.max(0.0, Config.barOpacity)) : Math.max(0.0, Math.min(1.0, Config.barOpacity)))

    readonly property bool smartContrastActive: Config.barSmartContrast && (Config.barTransparent || effectiveBgAlpha < 0.55)

    // Per-module contrast map keyed by module id ("ws", "mpris", "clock", "caffeine", "net", "vol", "bat", etc.)
    // Computed ONCE per wallpaper / layout change directly from the wallpaper image (zero polling, zero oscillation).
    property var moduleContrast: ({})
    property string _lastLayoutSig: ""
    property bool _pendingForceSample: false

    function modEntry(key) {
        const m = barWindow.moduleContrast;
        return (m && m[key]) ? m[key] : null;
    }

    function modIsSplit(key) {
        if (!barWindow.smartContrastActive || barWindow.effectiveBgAlpha >= 0.42) return false;
        const e = barWindow.modEntry(key);
        return !!(e && e.split);
    }

    function modIsLight(key) {
        if (!barWindow.smartContrastActive) return !Theme.isDark;
        const e = barWindow.modEntry(key);
        if (!e) return !Theme.isDark;
        // When a module straddles a stark dark/light boundary (e.g. 50/50 split wallpaper),
        // it uses a subtle scrim pill matching the shell theme so text stays crisp & stable.
        if (e.split && barWindow.effectiveBgAlpha < 0.42) return !Theme.isDark;
        return !!e.isLight;
    }

    function modIsBusy(key) {
        return false;
    }

    function modFg(key) {
        if (!barWindow.smartContrastActive) return Theme.foreground;
        return barWindow.modIsLight(key) ? "#101016" : "#f8f8fc";
    }

    function modMuted(key) {
        if (!barWindow.smartContrastActive) return Theme.color7;
        return barWindow.modIsLight(key) ? "#343440" : "#c6c6d2";
    }

    function modWsMuted(key) {
        if (!barWindow.smartContrastActive) return Theme.color15;
        return barWindow.modIsLight(key) ? "#2c2c38" : "#e2e2ec";
    }

    function modHover(key) {
        if (!barWindow.smartContrastActive) return Theme.alpha(Theme.foreground, 0.08);
        return barWindow.modIsLight(key) ? Qt.rgba(0, 0, 0, 0.11) : Qt.rgba(1, 1, 1, 0.14);
    }

    function modHalo(key) {
        return barWindow.modIsLight(key) ? Qt.rgba(1, 1, 1, 0.76) : Qt.rgba(0, 0, 0, 0.78);
    }

    function modScrimBg(key) {
        return barWindow.modIsLight(key) ? Qt.rgba(0.97, 0.97, 0.99, 0.80) : Qt.rgba(0.05, 0.05, 0.08, 0.72);
    }

    function modScrimBorder(key) {
        return barWindow.modIsLight(key) ? Qt.rgba(0, 0, 0, 0.14) : Qt.rgba(1, 1, 1, 0.16);
    }

    function modDividerColor(key) {
        if (!barWindow.smartContrastActive) return Theme.outline;
        return barWindow.modIsLight(key) ? Qt.rgba(0, 0, 0, 0.30) : Qt.rgba(1, 1, 1, 0.32);
    }

    function collectBarRegions() {
        const items = [
            { id: "ws",        item: wsMod },
            { id: "layout",    item: layoutMod },
            { id: "mpris",     item: mprisMod },
            { id: "activity",  item: activityMod },
            { id: "clock",     item: clockMod },
            { id: "telemetry", item: telemetryMod },
            { id: "tray",      item: trayMod },
            { id: "bt",        item: btMod },
            { id: "caffeine",  item: cafMod },
            { id: "net",       item: netMod },
            { id: "div1",      item: div1 },
            { id: "vol",       item: volMod },
            { id: "bell",      item: bellMod },
            { id: "div2",      item: div2 },
            { id: "bat",       item: batMod }
        ];
        const sh = Math.max(120, Math.round(barWindow.screen ? barWindow.screen.height : 900));
        const regs = [];
        for (let i = 0; i < items.length; i++) {
            const it = items[i].item;
            if (!it || !it.visible || it.width <= 0 || it.height <= 0) continue;
            const p = it.mapToItem(barContent, 0, 0);
            const ry = barWindow.isBottom
                ? Math.max(0, Math.round(sh - Theme.barMargin - barWindow.height + p.y))
                : Math.max(0, Math.round(Theme.barMargin + p.y));
            regs.push({
                id: items[i].id,
                x: Math.max(0, Math.round(Theme.barMargin + p.x)),
                y: ry,
                w: Math.max(4, Math.round(it.width)),
                h: Math.max(8, Math.round(it.height))
            });
        }
        return regs;
    }

    function buildLayoutSig(regs) {
        // Quantize positions/widths to 16px buckets so minute ticks (e.g. 11:59 -> 12:00)
        // never trigger redundant re-sampling, while real module toggles/changes do.
        const parts = [];
        for (let i = 0; i < regs.length; i++) {
            const r = regs[i];
            parts.push(r.id + ":" + Math.round(r.x / 16) + ":" + Math.round(r.w / 16));
        }
        return (barWindow.screen ? barWindow.screen.name : "") + "|" + Config.barPosition + "|" + Theme.wallpaperRevision + "|" + barWindow.screenWallpaperRevision + "|" + parts.join(",");
    }

    function scheduleContrastSample(force) {
        if (force) barWindow._pendingForceSample = true;
        lumaDebounce.restart();
    }

    function requestLumaSample(force) {
        if (!barWindow.smartContrastActive || !barWindow.visible) {
            Theme.barSmartState = {
                active: false,
                leftLight: false, leftScore: 0,
                centerLight: false, centerScore: 0,
                rightLight: false, rightScore: 0
            };
            return;
        }
        const sw = Math.max(120, Math.round(barWindow.screen ? barWindow.screen.width : (barWindow.width + Theme.barMargin * 2)));
        const sh = Math.max(120, Math.round(barWindow.screen ? barWindow.screen.height : 900));
        const regs = barWindow.collectBarRegions();
        if (regs.length === 0) return;

        const sig = barWindow.buildLayoutSig(regs);
        if (!force && sig === barWindow._lastLayoutSig) return;

        if (lumaProc.running) {
            barWindow._pendingForceSample = true;
            return;
        }
        barWindow._lastLayoutSig = sig;
        barWindow._pendingForceSample = false;

        const payload = {
            monitor: barWindow.screen ? String(barWindow.screen.name || "") : "",
            screenW: sw,
            screenH: sh,
            regions: regs
        };
        lumaProc.command = [
            "python3",
            Quickshell.shellPath("scripts/wallpaper_contrast.py"),
            "--spec", JSON.stringify(payload)
        ];
        lumaProc.running = true;
    }

    Process {
        id: lumaProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const res = JSON.parse(text);
                    if (res && res.ok && res.regions) {
                        const a = barWindow.effectiveBgAlpha;
                        const surfLuma = 0.2126 * Theme.surface.r + 0.7152 * Theme.surface.g + 0.0722 * Theme.surface.b;
                        const nextMap = {};
                        const keys = Object.keys(res.regions);
                        for (let i = 0; i < keys.length; i++) {
                            const k = keys[i];
                            const r = res.regions[k];
                            const raw = Number(r && r.score !== undefined ? r.score : 0.1);
                            const blended = raw * (1.0 - a) + surfLuma * a;
                            nextMap[k] = {
                                isLight: blended >= 0.48,
                                score: blended,
                                busy: !!(r && r.busy),
                                split: !!(r && r.split)
                            };
                        }
                        barWindow.moduleContrast = nextMap;

                        const l = nextMap.ws || nextMap.mpris || { isLight: !Theme.isDark, score: 0 };
                        const c = nextMap.clock || { isLight: !Theme.isDark, score: 0 };
                        const rt = nextMap.bat || nextMap.vol || nextMap.net || { isLight: !Theme.isDark, score: 0 };
                        Theme.barSmartState = {
                            active: true,
                            leftLight: !!l.isLight, leftScore: Math.round((l.score || 0) * 100),
                            centerLight: !!c.isLight, centerScore: Math.round((c.score || 0) * 100),
                            rightLight: !!rt.isLight, rightScore: Math.round((rt.score || 0) * 100)
                        };
                    }
                } catch (e) {}
                if (barWindow._pendingForceSample) {
                    lumaDebounce.restart();
                }
            }
        }
    }

    Timer {
        id: lumaDebounce
        interval: 140
        repeat: false
        onTriggered: barWindow.requestLumaSample(barWindow._pendingForceSample)
    }

    // Per-monitor independent awww wallpaper cache watcher (for multi-monitor setups)
    property string screenAwwwCachePath: ""
    property int screenWallpaperRevision: 0

    Process {
        id: barAwwwCacheFinder
        command: [
            "python3",
            Quickshell.shellPath("scripts/wallpaper_contrast.py"),
            "--cache-file",
            barWindow.screen ? String(barWindow.screen.name || "") : ""
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const p = String(text || "").trim();
                if (p.length > 0 && p !== barWindow.screenAwwwCachePath) {
                    barWindow.screenAwwwCachePath = p;
                }
            }
        }
    }

    FileView {
        id: barAwwwCacheFile
        path: barWindow.screenAwwwCachePath
        watchChanges: barWindow.screenAwwwCachePath.length > 0
        printErrors: false
        onFileChanged: {
            reload();
            barWindow.screenWallpaperRevision++;
            if (barWindow.smartContrastActive) barWindow.scheduleContrastSample(true);
        }
    }

    Connections {
        target: Theme
        function onWallpaperRevisionChanged() { if (barWindow.smartContrastActive) barWindow.scheduleContrastSample(true); }
        function onLastTextChanged() { if (barWindow.smartContrastActive) barWindow.scheduleContrastSample(true); }
        function onModeChanged() { if (barWindow.smartContrastActive) barWindow.scheduleContrastSample(true); }
    }

    onSmartContrastActiveChanged: scheduleContrastSample(true)
    onEffectiveBgAlphaChanged: if (smartContrastActive) scheduleContrastSample(true)
    onWidthChanged: if (smartContrastActive) scheduleContrastSample(true)
    onIsBottomChanged: if (smartContrastActive) scheduleContrastSample(true)

    Connections {
        target: Config
        function onBarLeftOrderChanged() { if (barWindow.smartContrastActive) barWindow.scheduleContrastSample(true); }
        function onBarRightOrderChanged() { if (barWindow.smartContrastActive) barWindow.scheduleContrastSample(true); }
    }

    Item {
        id: inputMaskItem
        anchors.top: barWindow.isBottom ? undefined : parent.top
        anchors.bottom: barWindow.isBottom ? parent.bottom : undefined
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
        if (barWindow.screen && String(barWindow.screen.name || "").length > 0) {
            barAwwwCacheFinder.running = true;
        }
        if (smartContrastActive) {
            scheduleContrastSample(true);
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
        anchors.top: barWindow.isBottom ? undefined : parent.top
        anchors.bottom: barWindow.isBottom ? parent.bottom : undefined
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
        y: (Config.autoHideBar && !barWindow.barShown) ? (barWindow.isBottom ? Theme.barHeight : -Theme.barHeight) : 0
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

        Item {
            id: leftModules
            anchors.left: parent.left
            anchors.leftMargin: 0
            anchors.verticalCenter: parent.verticalCenter
            height: Theme.barHeight
            readonly property var orderList: (Array.isArray(Config.barLeftOrder) && Config.barLeftOrder.length > 0)
                ? Config.barLeftOrder : ["ws", "layout", "mpris", "activity"]

            function itemWidth(k) {
                if (k === "ws") return wsMod.visible ? wsMod.width : 0;
                if (k === "layout") return layoutMod.visible ? layoutMod.width : 0;
                if (k === "mpris") return mprisMod.visible ? mprisMod.width : 0;
                if (k === "activity") return activityMod.visible ? (activityMod.width + 6) : 0;
                return 0;
            }
            function xFor(id) {
                let x = 0;
                for (let i = 0; i < orderList.length; i++) {
                    const k = String(orderList[i]);
                    if (k === id) return x + (id === "activity" && x > 0 ? 6 : 0);
                    x += itemWidth(k);
                }
                return x;
            }
            width: {
                let w = 0;
                for (let i = 0; i < orderList.length; i++) w += itemWidth(String(orderList[i]));
                return w;
            }
            onWidthChanged: if (barWindow.smartContrastActive) barWindow.scheduleContrastSample(false)

            Workspaces {
                id: wsMod
                x: leftModules.xFor("ws")
                anchors.verticalCenter: parent.verticalCenter
                parentBar: barWindow
                visible: Config.showWorkspaces
                fgColor: barWindow.modFg("ws")
                mutedColor: barWindow.modWsMuted("ws")
                hoverColor: barWindow.modHover("ws")
                textHalo: barWindow.modIsBusy("ws")
                haloColor: barWindow.modHalo("ws")
                useScrim: barWindow.modIsSplit("ws")
                scrimColor: barWindow.modScrimBg("ws")
                scrimBorder: barWindow.modScrimBorder("ws")
            }

            LayoutModule {
                id: layoutMod
                x: leftModules.xFor("layout")
                anchors.verticalCenter: parent.verticalCenter
                parentBar: barWindow
                fgColor: barWindow.modFg("layout")
                mutedColor: barWindow.modWsMuted("layout")
                hoverColor: barWindow.modHover("layout")
                useScrim: barWindow.modIsSplit("layout")
                scrimColor: barWindow.modScrimBg("layout")
                scrimBorder: barWindow.modScrimBorder("layout")
            }

            MprisModule {
                id: mprisMod
                x: leftModules.xFor("mpris")
                anchors.verticalCenter: parent.verticalCenter
                parentBar: barWindow
                visible: Config.showMpris
                fgColor: barWindow.modFg("mpris")
                mutedColor: barWindow.modMuted("mpris")
                hoverColor: barWindow.modHover("mpris")
                textHalo: barWindow.modIsBusy("mpris")
                haloColor: barWindow.modHalo("mpris")
                useScrim: barWindow.modIsSplit("mpris")
                scrimColor: barWindow.modScrimBg("mpris")
                scrimBorder: barWindow.modScrimBorder("mpris")
            }

            ActivityPillModule {
                id: activityMod
                x: leftModules.xFor("activity")
                anchors.verticalCenter: parent.verticalCenter
                parentBar: barWindow
                fgColor: barWindow.modFg("activity")
                hoverColor: barWindow.modHover("activity")
                textHalo: barWindow.modIsBusy("activity")
                haloColor: barWindow.modHalo("activity")
            }
        }

        ClockModule {
            id: clockMod
            anchors.centerIn: parent
            parentBar: barWindow
            visible: Config.showClock
            fgColor: barWindow.modFg("clock")
            hoverColor: barWindow.modHover("clock")
            textHalo: barWindow.modIsBusy("clock")
            haloColor: barWindow.modHalo("clock")
            useScrim: barWindow.modIsSplit("clock")
            scrimColor: barWindow.modScrimBg("clock")
            scrimBorder: barWindow.modScrimBorder("clock")
            onWidthChanged: if (barWindow.smartContrastActive) barWindow.scheduleContrastSample(false)
        }

        Item {
            id: rightModules
            anchors.right: parent.right
            anchors.rightMargin: 2
            anchors.verticalCenter: parent.verticalCenter
            height: Theme.barHeight
            readonly property var orderList: (Array.isArray(Config.barRightOrder) && Config.barRightOrder.length > 0)
                ? Config.barRightOrder : ["telemetry", "tray", "bt", "caffeine", "net", "vol", "bell", "bat"]

            function itemWidth(k) {
                if (k === "telemetry") return telemetryMod.visible ? telemetryMod.width : 0;
                if (k === "tray") return trayMod.visible ? trayMod.width : 0;
                if (k === "bt") return btMod.visible ? btMod.width : 0;
                if (k === "caffeine") return cafMod.visible ? cafMod.width : 0;
                if (k === "net") return netMod.visible ? netMod.width : 0;
                if (k === "vol") return volMod.visible ? volMod.width : 0;
                if (k === "bell") return bellMod.visible ? bellMod.width : 0;
                if (k === "bat") return batMod.visible ? batMod.width : 0;
                return 0;
            }
            function hasDividerBefore(k, idx) {
                if (idx <= 0) return false;
                if (k === "vol" && volMod.visible) return true;
                if (k === "bat" && batMod.visible) return true;
                return false;
            }
            function xFor(id) {
                let x = 0;
                for (let i = 0; i < orderList.length; i++) {
                    const k = String(orderList[i]);
                    const d = hasDividerBefore(k, i) ? 10 : 0;
                    if (k === id) return x + d;
                    x += d + itemWidth(k);
                }
                return x;
            }
            function divXBefore(id) {
                let x = 0;
                for (let i = 0; i < orderList.length; i++) {
                    const k = String(orderList[i]);
                    const d = hasDividerBefore(k, i) ? 10 : 0;
                    if (k === id) return x;
                    x += d + itemWidth(k);
                }
                return -100;
            }
            width: {
                let w = 0;
                for (let i = 0; i < orderList.length; i++) {
                    const k = String(orderList[i]);
                    w += (hasDividerBefore(k, i) ? 10 : 0) + itemWidth(k);
                }
                return w;
            }
            onWidthChanged: if (barWindow.smartContrastActive) barWindow.scheduleContrastSample(false)

            SystemTelemetryModule {
                id: telemetryMod
                x: rightModules.xFor("telemetry")
                anchors.verticalCenter: parent.verticalCenter
                parentBar: barWindow
                visible: Config.showSystemTelemetry
                fgColor: barWindow.modFg("telemetry")
                mutedColor: barWindow.modMuted("telemetry")
                hoverColor: barWindow.modHover("telemetry")
                textHalo: barWindow.modIsBusy("telemetry")
                haloColor: barWindow.modHalo("telemetry")
            }

            SystemTrayModule {
                id: trayMod
                x: rightModules.xFor("tray")
                anchors.verticalCenter: parent.verticalCenter
                parentBar: barWindow
                visible: Config.showTray
                fgColor: barWindow.modFg("tray")
                hoverColor: barWindow.modHover("tray")
            }

            BluetoothModule {
                id: btMod
                x: rightModules.xFor("bt")
                anchors.verticalCenter: parent.verticalCenter
                parentBar: barWindow
                visible: Config.showBluetooth
                fgColor: barWindow.modFg("bt")
                mutedColor: barWindow.modMuted("bt")
                hoverColor: barWindow.modHover("bt")
                textHalo: barWindow.modIsBusy("bt")
                haloColor: barWindow.modHalo("bt")
                useScrim: barWindow.modIsSplit("bt")
                scrimColor: barWindow.modScrimBg("bt")
                scrimBorder: barWindow.modScrimBorder("bt")
            }

            CaffeineModule {
                id: cafMod
                x: rightModules.xFor("caffeine")
                anchors.verticalCenter: parent.verticalCenter
                parentBar: barWindow
                visible: Config.showCaffeine
                fgColor: barWindow.modFg("caffeine")
                mutedColor: barWindow.modMuted("caffeine")
                hoverColor: barWindow.modHover("caffeine")
                textHalo: barWindow.modIsBusy("caffeine")
                haloColor: barWindow.modHalo("caffeine")
                useScrim: barWindow.modIsSplit("caffeine")
                scrimColor: barWindow.modScrimBg("caffeine")
                scrimBorder: barWindow.modScrimBorder("caffeine")
            }

            NetworkModule {
                id: netMod
                x: rightModules.xFor("net")
                anchors.verticalCenter: parent.verticalCenter
                parentBar: barWindow
                visible: Config.showNetwork
                fgColor: barWindow.modFg("net")
                mutedColor: barWindow.modMuted("net")
                hoverColor: barWindow.modHover("net")
                textHalo: barWindow.modIsBusy("net")
                haloColor: barWindow.modHalo("net")
                useScrim: barWindow.modIsSplit("net")
                scrimColor: barWindow.modScrimBg("net")
                scrimBorder: barWindow.modScrimBorder("net")
            }

            // Subtle separators placed dynamically before Volume and Battery when not first in cluster.
            Item {
                id: div1
                visible: rightModules.orderList.indexOf("vol") > 0 && volMod.visible
                x: rightModules.divXBefore("vol")
                anchors.verticalCenter: parent.verticalCenter
                width: visible ? 10 : 0
                height: Theme.barHeight
                Rectangle {
                    anchors.centerIn: parent
                    width: 1
                    height: 14
                    radius: Config.cornerRadius
                    color: barWindow.modDividerColor("div1")
                    Behavior on color { ColorAnimation { duration: 200 } }
                }
            }

            VolumeModule {
                id: volMod
                x: rightModules.xFor("vol")
                anchors.verticalCenter: parent.verticalCenter
                parentBar: barWindow
                fgColor: barWindow.modFg("vol")
                mutedColor: barWindow.modMuted("vol")
                hoverColor: barWindow.modHover("vol")
                textHalo: barWindow.modIsBusy("vol")
                haloColor: barWindow.modHalo("vol")
                useScrim: barWindow.modIsSplit("vol")
                scrimColor: barWindow.modScrimBg("vol")
                scrimBorder: barWindow.modScrimBorder("vol")
            }

            NotificationBellModule {
                id: bellMod
                x: rightModules.xFor("bell")
                anchors.verticalCenter: parent.verticalCenter
                parentBar: barWindow
                notifications: barWindow.notifications
                visible: Config.showNotificationsBell
                fgColor: barWindow.modFg("bell")
                mutedColor: barWindow.modMuted("bell")
                hoverColor: barWindow.modHover("bell")
                textHalo: barWindow.modIsBusy("bell")
                haloColor: barWindow.modHalo("bell")
                useScrim: barWindow.modIsSplit("bell")
                scrimColor: barWindow.modScrimBg("bell")
                scrimBorder: barWindow.modScrimBorder("bell")
            }

            Item {
                id: div2
                visible: rightModules.orderList.indexOf("bat") > 0 && Config.showBattery
                x: rightModules.divXBefore("bat")
                anchors.verticalCenter: parent.verticalCenter
                width: visible ? 10 : 0
                height: Theme.barHeight
                Rectangle {
                    anchors.centerIn: parent
                    width: 1
                    height: 14
                    radius: Config.cornerRadius
                    color: barWindow.modDividerColor("div2")
                    Behavior on color { ColorAnimation { duration: 200 } }
                }
            }

            BatteryModule {
                id: batMod
                x: rightModules.xFor("bat")
                anchors.verticalCenter: parent.verticalCenter
                parentBar: barWindow
                visible: Config.showBattery
                fgColor: barWindow.modFg("bat")
                hoverColor: barWindow.modHover("bat")
                textHalo: barWindow.modIsBusy("bat")
                haloColor: barWindow.modHalo("bat")
                useScrim: barWindow.modIsSplit("bat")
                scrimColor: barWindow.modScrimBg("bat")
                scrimBorder: barWindow.modScrimBorder("bat")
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
            anchors {
                top: !barWindow.isBottom
                bottom: barWindow.isBottom
                left: true
            }
            margins.top: barWindow.isBottom ? 0 : (barWindow.margins.top + barWindow.height + Theme.popupGapTop)
            margins.bottom: barWindow.isBottom ? (barWindow.margins.bottom + barWindow.height + Theme.popupGapTop) : 0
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
