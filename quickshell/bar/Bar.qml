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

    property var loadedModules: ({})
    property int loadedModulesRevision: 0

    function registerModule(id, item) {
        if (!id || !item) return;
        const next = Object.assign({}, barWindow.loadedModules || {});
        next[id] = item;
        barWindow.loadedModules = next;
        barWindow.loadedModulesRevision++;
        if (barWindow.smartContrastActive) barWindow.scheduleContrastSample(false);
    }

    function unregisterModule(id, item) {
        const cur = barWindow.loadedModules || {};
        if (cur[id] !== item) return;
        const next = Object.assign({}, cur);
        delete next[id];
        barWindow.loadedModules = next;
        barWindow.loadedModulesRevision++;
        if (barWindow.smartContrastActive) barWindow.scheduleContrastSample(false);
    }

    function moduleItem(id) {
        const _rev = barWindow.loadedModulesRevision;
        const m = barWindow.loadedModules;
        return (m && m[id]) ? m[id] : null;
    }

    function collectBarRegions() {
        const mods = barWindow.loadedModules || {};
        const keys = Object.keys(mods);
        const sh = Math.max(120, Math.round(barWindow.screen ? barWindow.screen.height : 900));
        const regs = [];
        for (let i = 0; i < keys.length; i++) {
            const k = keys[i];
            const it = mods[k];
            if (!it || !it.visible || it.width <= 0 || it.height <= 0) continue;
            const p = it.mapToItem(barContent, 0, 0);
            const ry = barWindow.isBottom
                ? Math.max(0, Math.round(sh - Theme.barMargin - barWindow.height + p.y))
                : Math.max(0, Math.round(Theme.barMargin + p.y));
            regs.push({
                id: k,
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
        function onBarChanged() { if (barWindow.smartContrastActive) barWindow.scheduleContrastSample(true); }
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
        onTriggered: {
            barWindow._closingPopup = "";
            Qt.callLater(gc);
        }
    }

    onActivePopupChanged: {
        if (activePopup !== "") hideTooltip(null);
        const prev = _prevActivePopup;
        _prevActivePopup = activePopup;
        if (prev !== "" && prev !== activePopup) {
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

        // Dynamic module component registry for Repeater + Loader zone rendering
        function moduleComponent(id) {
            if (id === "ws") return compWs;
            if (id === "layout") return compLayout;
            if (id === "mpris") return compMpris;
            if (id === "activity") return compActivity;
            if (id === "clock") return compClock;
            if (id === "tray") return compTray;
            if (id === "bt") return compBt;
            if (id === "caffeine") return compCaffeine;
            if (id === "net") return compNet;
            if (id === "vol") return compVol;
            if (id === "bell") return compBell;
            if (id === "bat") return compBat;
            if (id === "sep") return compSep;
            return null;
        }

        Component {
            id: compWs
            Workspaces {
                parentBar: barWindow
                visible: true
                fgColor: barWindow.modFg("ws")
                mutedColor: barWindow.modWsMuted("ws")
                hoverColor: barWindow.modHover("ws")
                textHalo: barWindow.modIsBusy("ws")
                haloColor: barWindow.modHalo("ws")
                useScrim: barWindow.modIsSplit("ws")
                scrimColor: barWindow.modScrimBg("ws")
                scrimBorder: barWindow.modScrimBorder("ws")
            }
        }
        Component {
            id: compLayout
            LayoutModule {
                parentBar: barWindow
                fgColor: barWindow.modFg("layout")
                mutedColor: barWindow.modWsMuted("layout")
                hoverColor: barWindow.modHover("layout")
                useScrim: barWindow.modIsSplit("layout")
                scrimColor: barWindow.modScrimBg("layout")
                scrimBorder: barWindow.modScrimBorder("layout")
            }
        }
        Component {
            id: compMpris
            MprisModule {
                parentBar: barWindow
                fgColor: barWindow.modFg("mpris")
                mutedColor: barWindow.modMuted("mpris")
                hoverColor: barWindow.modHover("mpris")
                textHalo: barWindow.modIsBusy("mpris")
                haloColor: barWindow.modHalo("mpris")
                useScrim: barWindow.modIsSplit("mpris")
                scrimColor: barWindow.modScrimBg("mpris")
                scrimBorder: barWindow.modScrimBorder("mpris")
            }
        }
        Component {
            id: compActivity
            ActivityPillModule {
                parentBar: barWindow
                fgColor: barWindow.modFg("activity")
                hoverColor: barWindow.modHover("activity")
                textHalo: barWindow.modIsBusy("activity")
                haloColor: barWindow.modHalo("activity")
            }
        }
        Component {
            id: compClock
            ClockModule {
                parentBar: barWindow
                visible: true
                fgColor: barWindow.modFg("clock")
                hoverColor: barWindow.modHover("clock")
                textHalo: barWindow.modIsBusy("clock")
                haloColor: barWindow.modHalo("clock")
                useScrim: barWindow.modIsSplit("clock")
                scrimColor: barWindow.modScrimBg("clock")
                scrimBorder: barWindow.modScrimBorder("clock")
                onWidthChanged: if (barWindow.smartContrastActive) barWindow.scheduleContrastSample(false)
            }
        }
        Component {
            id: compTray
            SystemTrayModule {
                parentBar: barWindow
                fgColor: barWindow.modFg("tray")
                hoverColor: barWindow.modHover("tray")
            }
        }
        Component {
            id: compBt
            BluetoothModule {
                parentBar: barWindow
                visible: true
                fgColor: barWindow.modFg("bt")
                mutedColor: barWindow.modMuted("bt")
                hoverColor: barWindow.modHover("bt")
                textHalo: barWindow.modIsBusy("bt")
                haloColor: barWindow.modHalo("bt")
                useScrim: barWindow.modIsSplit("bt")
                scrimColor: barWindow.modScrimBg("bt")
                scrimBorder: barWindow.modScrimBorder("bt")
            }
        }
        Component {
            id: compCaffeine
            CaffeineModule {
                parentBar: barWindow
                visible: true
                fgColor: barWindow.modFg("caffeine")
                mutedColor: barWindow.modMuted("caffeine")
                hoverColor: barWindow.modHover("caffeine")
                textHalo: barWindow.modIsBusy("caffeine")
                haloColor: barWindow.modHalo("caffeine")
                useScrim: barWindow.modIsSplit("caffeine")
                scrimColor: barWindow.modScrimBg("caffeine")
                scrimBorder: barWindow.modScrimBorder("caffeine")
            }
        }
        Component {
            id: compNet
            NetworkModule {
                parentBar: barWindow
                visible: true
                fgColor: barWindow.modFg("net")
                mutedColor: barWindow.modMuted("net")
                hoverColor: barWindow.modHover("net")
                textHalo: barWindow.modIsBusy("net")
                haloColor: barWindow.modHalo("net")
                useScrim: barWindow.modIsSplit("net")
                scrimColor: barWindow.modScrimBg("net")
                scrimBorder: barWindow.modScrimBorder("net")
            }
        }
        Component {
            id: compVol
            VolumeModule {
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
        }
        Component {
            id: compBell
            NotificationBellModule {
                parentBar: barWindow
                notifications: barWindow.notifications
                visible: true
                fgColor: barWindow.modFg("bell")
                mutedColor: barWindow.modMuted("bell")
                hoverColor: barWindow.modHover("bell")
                textHalo: barWindow.modIsBusy("bell")
                haloColor: barWindow.modHalo("bell")
                useScrim: barWindow.modIsSplit("bell")
                scrimColor: barWindow.modScrimBg("bell")
                scrimBorder: barWindow.modScrimBorder("bell")
            }
        }
        Component {
            id: compBat
            BatteryModule {
                parentBar: barWindow
                visible: true
                fgColor: barWindow.modFg("bat")
                hoverColor: barWindow.modHover("bat")
                textHalo: barWindow.modIsBusy("bat")
                haloColor: barWindow.modHalo("bat")
                useScrim: barWindow.modIsSplit("bat")
                scrimColor: barWindow.modScrimBg("bat")
                scrimBorder: barWindow.modScrimBorder("bat")
            }
        }
        Component {
            id: compSep
            Item {
                property string contrastKey: "sep"
                width: 10
                height: Theme.barHeight
                Rectangle {
                    anchors.centerIn: parent
                    width: 1
                    height: 14
                    radius: Config.cornerRadius
                    color: barWindow.modDividerColor(parent.contrastKey)
                    Behavior on color { ColorAnimation { duration: 200 } }
                }
            }
        }

        // Reusable zone slot delegate: Repeater -> Row -> optional gap + Loader
        Component {
            id: zoneSlotDelegate
            Row {
                id: slotWrap
                required property string modelData
                required property int index
                readonly property string regId: modelData === "sep"
                    ? ("sep_" + (parent && parent.objectName ? parent.objectName : "z") + "_" + index)
                    : modelData
                readonly property bool modVisible: modLoader.item ? (modLoader.item.visible && modLoader.item.width > 0) : false
                readonly property bool showGap: index > 0 && modVisible && modelData === "activity"
                height: Theme.barHeight

                Item {
                    visible: slotWrap.showGap
                    width: visible ? 6 : 0
                    height: Theme.barHeight
                }

                Loader {
                    id: modLoader
                    anchors.verticalCenter: parent.verticalCenter
                    property var _registeredItem: null
                    property string _registeredKey: ""
                    sourceComponent: barContent.moduleComponent(slotWrap.modelData)
                    onLoaded: {
                        if (slotWrap.modelData === "sep" && item && item.hasOwnProperty("contrastKey")) {
                            item.contrastKey = slotWrap.regId;
                        }
                        _registeredItem = item;
                        _registeredKey = slotWrap.regId;
                        barWindow.registerModule(slotWrap.regId, item);
                    }
                    Component.onDestruction: {
                        if (_registeredItem && _registeredKey) {
                            barWindow.unregisterModule(_registeredKey, _registeredItem);
                            _registeredItem = null;
                            _registeredKey = "";
                        }
                    }
                }
            }
        }

        // Left Zone (clipped before centerZone so long MPRIS titles never overlap center)
        Item {
            id: leftZoneClip
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: centerZone.width > 0
                ? Math.max(0, Math.floor(centerZone.x - 8))
                : Math.max(0, Math.floor(barContent.width - rightZone.width - 10))
            clip: true

            Row {
                id: leftZone
                objectName: "left"
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                height: Theme.barHeight
                onWidthChanged: if (barWindow.smartContrastActive) barWindow.scheduleContrastSample(false)

                Repeater {
                    model: (Config.bar && Array.isArray(Config.bar.left)) ? Config.bar.left : []
                    delegate: zoneSlotDelegate
                }
            }
        }

        // Center Zone
        Row {
            id: centerZone
            objectName: "center"
            anchors.centerIn: parent
            height: Theme.barHeight
            onWidthChanged: if (barWindow.smartContrastActive) barWindow.scheduleContrastSample(false)

            Repeater {
                model: (Config.bar && Array.isArray(Config.bar.center)) ? Config.bar.center : []
                delegate: zoneSlotDelegate
            }
        }

        // Right Zone (clipped after centerZone so right modules never overlap center)
        Item {
            id: rightZoneClip
            anchors.right: parent.right
            anchors.rightMargin: 2
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: centerZone.width > 0
                ? Math.max(0, Math.floor(barContent.width - 2 - (centerZone.x + centerZone.width) - 8))
                : Math.max(0, Math.floor(barContent.width - 2))
            clip: true

            Row {
                id: rightZone
                objectName: "right"
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                height: Theme.barHeight
                onWidthChanged: if (barWindow.smartContrastActive) barWindow.scheduleContrastSample(false)

                Repeater {
                    model: (Config.bar && Array.isArray(Config.bar.right)) ? Config.bar.right : []
                    delegate: zoneSlotDelegate
                }
            }
        }

        // Visually and spatially invisible 2px extreme right-edge corner trigger
        // (sits strictly inside rightZone's 2px rightMargin so it never overlaps the rightmost bar module).
        Item {
            id: settingsCornerHotspot
            anchors.top: parent.top
            anchors.right: parent.right
            width: 2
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
            anchorItem: barWindow.moduleItem("net")
            open: barWindow.activePopup === "wifi"
        }
    }

    LazyLoader {
        activeAsync: barWindow.activePopup === "volume" || barWindow._closingPopup === "volume"
        VolumePopup {
            parentBar: barWindow
            anchorItem: barWindow.moduleItem("vol")
            open: barWindow.activePopup === "volume"
        }
    }

    LazyLoader {
        activeAsync: barWindow.activePopup === "bluetooth" || barWindow._closingPopup === "bluetooth"
        BluetoothPopup {
            parentBar: barWindow
            anchorItem: barWindow.moduleItem("bt")
            open: barWindow.activePopup === "bluetooth"
        }
    }

    LazyLoader {
        activeAsync: barWindow.activePopup === "battery" || barWindow._closingPopup === "battery"
        BatteryPopup {
            parentBar: barWindow
            anchorItem: barWindow.moduleItem("bat")
            open: barWindow.activePopup === "battery"
        }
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
            anchorItem: barWindow.moduleItem("clock")
            open: barWindow.activePopup === "calendar"
        }
    }

    LazyLoader {
        activeAsync: barWindow.activePopup === "clockformat" || barWindow._closingPopup === "clockformat"
        ClockFormatPopup {
            parentBar: barWindow
            anchorItem: barWindow.moduleItem("clock")
            open: barWindow.activePopup === "clockformat"
        }
    }

    LazyLoader {
        activeAsync: barWindow.activePopup === "mpris" || barWindow._closingPopup === "mpris"
        MprisPopup {
            parentBar: barWindow
            anchorItem: barWindow.moduleItem("mpris")
            player: barWindow.moduleItem("mpris") ? barWindow.moduleItem("mpris").activePlayer : null
            open: barWindow.activePopup === "mpris"
        }
    }

    LazyLoader {
        activeAsync: barWindow.activePopup === "settings" || barWindow._closingPopup === "settings"
        SettingsPopup {
            parentBar: barWindow
            anchorItem: settingsCornerHotspot
            open: barWindow.activePopup === "settings"
        }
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
            margins.bottom: barWindow.isBottom ? (barWindow.margins.bottom + barWindow.height + Theme.popupGapBottom) : 0
            margins.left: {
                if (!barWindow.tooltipAnchor) return Theme.popupGapLeft;
                const p = barWindow.tooltipAnchor.mapToItem(null, 0, 0);
                const screenW = barWindow.width + barWindow.margins.left + barWindow.margins.right;
                const desired = p.x + barWindow.margins.left + barWindow.tooltipAnchor.width / 2 - implicitWidth / 2;
                return Math.round(Math.max(Theme.popupGapLeft, Math.min(screenW - implicitWidth - Theme.popupGapRight, desired)));
            }
            readonly property int contentW: Math.min(280, Math.ceil(tipMeasure.implicitWidth))
            implicitWidth: contentW + 20
            implicitHeight: Math.ceil(tipText.implicitHeight) + 14
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-tooltip"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            mask: Region {}

            // Unwrapped text probe breaks the width <-> implicitWidth binding loop on wrapped tipText.
            Text {
                id: tipMeasure
                visible: false
                text: barWindow.tooltipText
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
            }

            Rectangle {
                anchors.fill: parent
                radius: Theme.popupRadius
                color: Theme.alpha(Theme.surface, 0.96)
                border.width: Theme.popupBorderWidth
                border.color: Theme.popupBorderColor

                Text {
                    id: tipText
                    anchors.centerIn: parent
                    width: tooltipWin.contentW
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
