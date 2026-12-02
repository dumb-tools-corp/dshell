pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "widgets/WidgetCatalog.js" as Catalog

// User preferences persisted to ~/.config/quickshell/settings.json.
Singleton {
    id: root

    readonly property string homeDir: Quickshell.env("HOME")
    readonly property string configDir: homeDir + "/.config/quickshell"
    readonly property string configPath: configDir + "/settings.json"
    property bool isLoaded: false
    property string _lastSavedJson: ""
    property double _selfSaveGuardUntil: 0
    property bool _dirEnsured: false
    property bool _startupResyncScheduled: false

    // Appearance
    property string fontFamily: "JetBrainsMono Nerd Font Propo"
    property real fontScale: 1.0
    property int cornerRadius: 0

    // Bar
    property int barHeight: 22
    property int barMargin: 0
    property string barPosition: "top" // "top" | "bottom"
    readonly property var barModuleCatalog: [
        { id: "ws",       label: "Workspaces",    shortLabel: "WS",     icon: "󰍺", legacyKey: "showWorkspaces",        repeatable: false },
        { id: "layout",   label: "Layout Mode",   shortLabel: "Layout", icon: "󰕰", legacyKey: "showLayout",            repeatable: false },
        { id: "mpris",    label: "Media",         shortLabel: "Media",  icon: "󰎈", legacyKey: "showMpris",             repeatable: false },
        { id: "activity", label: "Activity Pill", shortLabel: "Active", icon: "󰑊", legacyKey: "showActivityPill",      repeatable: false },
        { id: "clock",    label: "Clock",         shortLabel: "Clock",  icon: "󰥔", legacyKey: "showClock",             repeatable: false },
        { id: "tray",     label: "System Tray",   shortLabel: "Tray",   icon: "󰇄", legacyKey: "showTray",              repeatable: false },
        { id: "bt",       label: "Bluetooth",     shortLabel: "BT",     icon: "󰂯", legacyKey: "showBluetooth",         repeatable: false },
        { id: "caffeine", label: "Caffeine",      shortLabel: "Caf",    icon: "󰅶", legacyKey: "showCaffeine",          repeatable: false },
        { id: "net",      label: "Wi-Fi",         shortLabel: "Wi-Fi",  icon: "󰤨", legacyKey: "showNetwork",           repeatable: false },
        { id: "vol",      label: "Volume",        shortLabel: "Vol",    icon: "󰕾", legacyKey: "",                      repeatable: false },
        { id: "bell",     label: "Notifications", shortLabel: "Bell",   icon: "󰂚", legacyKey: "showNotificationsBell", repeatable: false },
        { id: "bat",      label: "Battery",       shortLabel: "Bat",    icon: "󰁹", legacyKey: "showBattery",           repeatable: false },
        { id: "sep",      label: "Separator",     shortLabel: "|",      icon: "|",  legacyKey: "",                      repeatable: true }
    ]
    readonly property var defaultBar: ({
        left:   ["ws", "layout", "mpris", "activity"],
        center: ["clock"],
        right:  ["tray", "bt", "caffeine", "net", "sep", "vol", "bell", "sep", "bat"]
    })
    readonly property var defaultBarLeftOrder: ["ws", "layout", "mpris", "activity"]
    readonly property var defaultBarRightOrder: ["tray", "bt", "caffeine", "net", "sep", "vol", "bell", "sep", "bat"]
    readonly property var allBarModules: ["ws", "layout", "mpris", "activity", "clock", "tray", "bt", "caffeine", "net", "vol", "bell", "bat", "sep"]
    property var bar: ({
        left:   ["ws", "layout", "mpris", "activity"],
        center: ["clock"],
        right:  ["tray", "bt", "caffeine", "net", "sep", "vol", "bell", "sep", "bat"]
    })
    property var barLeftOrder: ["ws", "layout", "mpris", "activity"]
    property var barRightOrder: ["tray", "bt", "caffeine", "net", "vol", "bell", "bat"]
    property bool autoHideBar: false
    property bool barTransparent: false
    property real barOpacity: 1.0
    property bool barSmartContrast: true
    property bool folderSmartContrast: true
    property bool showWorkspaces: true
    property bool showLayout: true
    property bool showMpris: true
    property bool showDictation: true
    property bool showCaffeine: true
    property bool showDsearch: true
    property bool showTray: true
    property bool trayCollapsible: false
    property var trayHiddenApps: []
    property bool showNetwork: true
    property bool showBluetooth: true
    property bool showBattery: true
    property bool showClock: true
    property bool showNotificationsBell: true
    property var mutedNotificationApps: []
    property bool showActivityPill: true
    property string clockFormat: "weekday"

    // Floating layout Windows 11-style Snap & Directional Split Tiling
    property bool floatSnapEnabled: true
    property bool floatSnapTopBar: true
    property bool floatSnapDirectional: true
    property bool floatSnapAssist: true
    property bool floatSnapUnsnapOnDrag: true
    property string floatSnapSideMode: "halves"    // "halves" | "thirds" | "columns"
    property string floatSnapTopAction: "layouts"  // "layouts" | "maximize" | "top_half"
    property int floatSnapEdgeThreshold: 24
    property int floatSnapGap: 8
    property int floatSnapAutoCommitMs: 1500

    // Auto Power Profile rules (BatteryMonitor)
    property bool autoPowerProfile: false
    property string acPowerProfile: "balanced"
    property string batteryPowerProfile: "power-saver"
    property int lowBatteryPowerSaverThreshold: 20

    // Launcher file search filters (synced alongside dsearch config)
    property var launcherExcludedExtensions: ["bak", "backup", "fos", "tmp", "part", "swp", "lock"]
    property var launcherAllowedExtensions: []
    property var customWindowRules: []

    // Desktop widgets (legacy coordinates kept for backwards compatibility)
    property bool desktopWidgetsEnabled: true
    property bool showDesktopWidgetsButton: true
    property bool desktopGridSnap: true
    property bool nativeOsdEnabled: true
    property bool autoPresetOnFocusMode: false
    property int stackAutoRotateSeconds: 0
    property int desktopClockX: 36
    property int desktopClockY: 84
    property int desktopSystemX: 36
    property int desktopSystemY: 232

    // Modular desktop widget configs, per-monitor maps, named presets & pinned folders
    property var desktopWidgets: ({})
    property var desktopWidgetsByMonitor: ({})
    property var desktopLayoutPresets: ({})
    property string activeLayoutPreset: ""
    property var desktopWidgetData: ({})
    property var desktopFolders: []
    property var desktopWidgetStacks: []
    property string desktopWeatherCity: ""
    property string desktopWeatherUnits: "c"
    property int desktopLayoutRevision: 0

    // Apps, Wallpaper, Capture & Auto Day/Night Cycle
    property string terminalCmd: "ghostty"
    property string wallpaperDir: homeDir + "/Pictures/Wallpapers"
    property string captureSaveDir: homeDir + "/Pictures/Screenshots"
    property string recordingSaveDir: homeDir + "/Videos/Recordings"
    property bool nightLightEnabled: false
    property string nightLightTemp: "3400K"
    property bool autoThemeSchedule: false
    property int dayThemeHour: 7
    property int nightThemeHour: 19
    property string dayWallpaper: ""
    property string nightWallpaper: ""
    property int wallpaperSlideshowMinutes: 0
    property bool wallpaperSlideshowPauseBattery: true
    property bool lockScreenPrivacy: false

    readonly property var persistedKeys: [
        "fontFamily", "fontScale", "cornerRadius",
        "barHeight", "barMargin", "barPosition", "bar", "barLeftOrder", "barRightOrder", "autoHideBar", "barTransparent", "barOpacity", "barSmartContrast", "folderSmartContrast",
        "showWorkspaces", "showLayout", "showMpris", "showDictation", "showCaffeine", "showDsearch", "showTray",
        "trayCollapsible", "trayHiddenApps",
        "showNetwork", "showBluetooth", "showBattery", "showClock", "showNotificationsBell", "mutedNotificationApps", "showActivityPill", "clockFormat",
        "floatSnapEnabled", "floatSnapTopBar", "floatSnapDirectional", "floatSnapAssist", "floatSnapUnsnapOnDrag", "floatSnapSideMode", "floatSnapTopAction", "floatSnapEdgeThreshold", "floatSnapGap", "floatSnapAutoCommitMs",
        "autoPowerProfile", "acPowerProfile", "batteryPowerProfile", "lowBatteryPowerSaverThreshold",
        "launcherExcludedExtensions", "launcherAllowedExtensions", "customWindowRules",
        "desktopWidgetsEnabled", "showDesktopWidgetsButton", "desktopGridSnap", "nativeOsdEnabled", "autoPresetOnFocusMode", "stackAutoRotateSeconds", "desktopClockX", "desktopClockY", "desktopSystemX", "desktopSystemY",
        "desktopWidgets", "desktopWidgetsByMonitor", "desktopLayoutPresets", "activeLayoutPreset",
        "desktopWidgetData", "desktopFolders", "desktopWidgetStacks", "desktopWeatherCity", "desktopWeatherUnits",
        "terminalCmd", "wallpaperDir", "captureSaveDir", "recordingSaveDir",
        "nightLightEnabled", "nightLightTemp",
        "autoThemeSchedule", "dayThemeHour", "nightThemeHour", "dayWallpaper", "nightWallpaper",
        "wallpaperSlideshowMinutes", "wallpaperSlideshowPauseBattery", "lockScreenPrivacy"
    ]

    function expandHome(p) {
        const s = String(p || "").trim();
        if (s === "~") return root.homeDir;
        if (s.startsWith("~/")) return root.homeDir + s.slice(1);
        return s;
    }

    function tildePath(p) {
        const s = String(p || "");
        if (s === root.homeDir) return "~";
        if (s.startsWith(root.homeDir + "/")) return "~" + s.slice(root.homeDir.length);
        return s;
    }

    function defaultWidgetConfig(id) {
        const meta = Catalog.byId(id);
        if (meta) {
            const x = id === "clock" ? root.desktopClockX : (id === "system" ? root.desktopSystemX : meta.x);
            const y = id === "clock" ? root.desktopClockY : (id === "system" ? root.desktopSystemY : meta.y);
            return {
                enabled: !!meta.defOn,
                x: x,
                y: y,
                width: meta.cw,
                height: meta.ch,
                compactWidth: meta.cw,
                compactHeight: meta.ch,
                expandedWidth: meta.ew,
                expandedHeight: meta.eh,
                expanded: false
            };
        }
        return {
            enabled: false,
            x: 350,
            y: 236,
            width: 280,
            height: 160,
            compactWidth: 280,
            compactHeight: 160,
            expandedWidth: 380,
            expandedHeight: 280,
            expanded: false
        };
    }

    function getWidgetData(id, fallback) {
        if (desktopWidgetData && typeof desktopWidgetData === "object" && desktopWidgetData.hasOwnProperty(id)) {
            return desktopWidgetData[id];
        }
        return fallback;
    }

    function setWidgetData(id, value) {
        const next = Object.assign({}, desktopWidgetData || {});
        if (value === undefined || value === null) {
            delete next[id];
        } else {
            next[id] = value;
        }
        root.desktopWidgetData = next;
        save();
    }

    function removeWidgetData(id) {
        setWidgetData(id, null);
    }

    function defaultDesktopFolders() {
        return [{
            id: "folder-desktop",
            label: "Desktop",
            path: root.homeDir + "/Desktop",
            icon: "󰟀",
            colorKey: "#4A90E2",
            enabled: true,
            x: 360,
            y: 236,
            width: 96,
            height: 102,
            expanded: false
        }];
    }

    function getWidgetConfig(id) {
        const base = defaultWidgetConfig(id);
        const saved = (desktopWidgets && typeof desktopWidgets === "object" && desktopWidgets[id])
            ? desktopWidgets[id]
            : {};
        return Object.assign({}, base, saved);
    }

    // Per-monitor widget lookup: uses screen-specific map when present, falling back to shared desktopWidgets.
    function getWidgetConfigForScreen(screenName, id) {
        const base = defaultWidgetConfig(id);
        const sName = String(screenName || "");
        const byMon = (desktopWidgetsByMonitor && typeof desktopWidgetsByMonitor === "object")
            ? desktopWidgetsByMonitor
            : {};
        const monMap = (sName.length > 0 && byMon[sName] && typeof byMon[sName] === "object")
            ? byMon[sName]
            : null;
        if (monMap && monMap[id]) {
            return Object.assign({}, base, monMap[id]);
        }
        // Fallback to global map (preserves existing single-monitor layouts seamlessly)
        const saved = (desktopWidgets && typeof desktopWidgets === "object" && desktopWidgets[id])
            ? desktopWidgets[id]
            : {};
        return Object.assign({}, base, saved);
    }

    function updateWidgetForScreen(screenName, id, patch) {
        const sName = String(screenName || "");
        if (!sName) {
            updateWidget(id, patch);
            return;
        }
        const cur = getWidgetConfigForScreen(sName, id);
        const merged = Object.assign({}, cur, patch || {});
        const entry = {
            enabled: !!merged.enabled,
            x: Math.round(Number(merged.x) || 0),
            y: Math.round(Number(merged.y) || 0),
            width: Math.round(Number(merged.width) || cur.compactWidth),
            height: Math.round(Number(merged.height) || cur.compactHeight),
            expanded: !!merged.expanded
        };
        const nextByMon = Object.assign({}, desktopWidgetsByMonitor || {});
        const prevMonMap = (nextByMon[sName] && typeof nextByMon[sName] === "object")
            ? Object.assign({}, nextByMon[sName])
            : Object.assign({}, desktopWidgets || {});
        prevMonMap[id] = entry;
        nextByMon[sName] = prevMonMap;
        root.desktopWidgetsByMonitor = nextByMon;

        // Also keep shared map in sync for primary/legacy consumers (widget picker, etc.)
        const nextGlobal = Object.assign({}, desktopWidgets || {});
        nextGlobal[id] = entry;
        if (id === "clock") {
            root.desktopClockX = entry.x;
            root.desktopClockY = entry.y;
        } else if (id === "system") {
            root.desktopSystemX = entry.x;
            root.desktopSystemY = entry.y;
        }
        root.desktopWidgets = nextGlobal;
        if (patch && patch.enabled === false) {
            pruneWidgetsFromStacks([id], true);
        }
        root.desktopLayoutRevision++;
        save();
    }

    // ---- Built-in & Custom Named Desktop Layout Presets ----
    readonly property var builtinPresets: ({
        "Dashboard": {
            widgets: {
                clock:    { enabled: true, x: 36,  y: 72,  width: 288, height: 136, expanded: false },
                system:   { enabled: true, x: 36,  y: 220, width: 288, height: 156, expanded: false },
                weather:  { enabled: true, x: 36,  y: 388, width: 288, height: 148, expanded: false },
                media:    { enabled: true, x: 336, y: 72,  width: 300, height: 136, expanded: false },
                todo:     { enabled: true, x: 336, y: 220, width: 300, height: 220, expanded: false }
            }
        },
        "Focus": {
            widgets: {
                clock:    { enabled: true, x: 36, y: 72,  width: 288, height: 136, expanded: false },
                pomodoro: { enabled: true, x: 36, y: 220, width: 288, height: 152, expanded: false },
                todo:     { enabled: true, x: 36, y: 384, width: 288, height: 210, expanded: false }
            }
        },
        "Minimal": {
            widgets: {
                clock:    { enabled: true, x: 36, y: 72, width: 288, height: 136, expanded: false }
            }
        }
    })

    function presetNames() {
        const names = ["Dashboard", "Focus", "Minimal"];
        const custom = (desktopLayoutPresets && typeof desktopLayoutPresets === "object") ? desktopLayoutPresets : {};
        const keys = Object.keys(custom).sort();
        for (let i = 0; i < keys.length; i++) {
            if (names.indexOf(keys[i]) === -1) names.push(keys[i]);
        }
        return names;
    }

    function saveLayoutPreset(name, screenName) {
        const clean = String(name || "").trim();
        if (!clean) return false;
        const snapshot = {};
        for (let i = 0; i < Catalog.WIDGETS.length; i++) {
            const id = Catalog.WIDGETS[i].id;
            const cfg = screenName ? getWidgetConfigForScreen(screenName, id) : getWidgetConfig(id);
            if (cfg.enabled) {
                snapshot[id] = {
                    enabled: true,
                    x: cfg.x, y: cfg.y, width: cfg.width, height: cfg.height, expanded: !!cfg.expanded
                };
            }
        }
        const nextPresets = Object.assign({}, desktopLayoutPresets || {});
        nextPresets[clean] = { widgets: snapshot, savedAt: Date.now() };
        root.desktopLayoutPresets = nextPresets;
        root.activeLayoutPreset = clean;
        root.desktopLayoutRevision++;
        save();
        return true;
    }

    function deleteLayoutPreset(name) {
        const clean = String(name || "").trim();
        if (!clean || builtinPresets[clean]) return false;
        const nextPresets = Object.assign({}, desktopLayoutPresets || {});
        delete nextPresets[clean];
        root.desktopLayoutPresets = nextPresets;
        if (root.activeLayoutPreset === clean) root.activeLayoutPreset = "";
        root.desktopLayoutRevision++;
        save();
        return true;
    }

    function applyLayoutPreset(name, screenName) {
        const clean = String(name || "").trim();
        const custom = (desktopLayoutPresets && typeof desktopLayoutPresets === "object") ? desktopLayoutPresets : {};
        const preset = custom[clean] || builtinPresets[clean];
        if (!preset || !preset.widgets) return false;

        const nextMap = {};
        for (let i = 0; i < Catalog.WIDGETS.length; i++) {
            const id = Catalog.WIDGETS[i].id;
            const def = defaultWidgetConfig(id);
            const target = preset.widgets[id];
            if (target && target.enabled) {
                nextMap[id] = {
                    enabled: true,
                    x: Math.round(Number(target.x) || def.x),
                    y: Math.round(Number(target.y) || def.y),
                    width: Math.round(Number(target.width) || def.compactWidth),
                    height: Math.round(Number(target.height) || def.compactHeight),
                    expanded: !!target.expanded
                };
            } else {
                nextMap[id] = {
                    enabled: false,
                    x: def.x, y: def.y, width: def.compactWidth, height: def.compactHeight, expanded: false
                };
            }
        }

        if (screenName && String(screenName).length > 0) {
            const nextByMon = Object.assign({}, desktopWidgetsByMonitor || {});
            nextByMon[String(screenName)] = nextMap;
            root.desktopWidgetsByMonitor = nextByMon;
        } else {
            root.desktopWidgetsByMonitor = {};
        }
        root.desktopWidgets = nextMap;
        root.desktopWidgetsEnabled = true;
        root.activeLayoutPreset = clean;
        root.desktopLayoutRevision++;
        save();
        return true;
    }

    function updateWidget(id, patch) {
        const next = Object.assign({}, desktopWidgets || {});
        const cur = getWidgetConfig(id);
        const merged = Object.assign({}, cur, patch || {});
        const entry = {
            enabled: !!merged.enabled,
            x: Math.round(Number(merged.x) || 0),
            y: Math.round(Number(merged.y) || 0),
            width: Math.round(Number(merged.width) || cur.compactWidth),
            height: Math.round(Number(merged.height) || cur.compactHeight),
            expanded: !!merged.expanded
        };
        next[id] = entry;
        // Propagate toggle/updates into any per-monitor maps too so widget picker toggles take immediate effect
        if (desktopWidgetsByMonitor && typeof desktopWidgetsByMonitor === "object") {
            const nextByMon = Object.assign({}, desktopWidgetsByMonitor);
            const mons = Object.keys(nextByMon);
            for (let i = 0; i < mons.length; i++) {
                const m = Object.assign({}, nextByMon[mons[i]] || {});
                m[id] = Object.assign({}, m[id] || entry, patch || {});
                nextByMon[mons[i]] = m;
            }
            root.desktopWidgetsByMonitor = nextByMon;
        }
        if (id === "clock") {
            root.desktopClockX = entry.x;
            root.desktopClockY = entry.y;
        } else if (id === "system") {
            root.desktopSystemX = entry.x;
            root.desktopSystemY = entry.y;
        }
        root.desktopWidgets = next;
        if (patch && patch.enabled === false) {
            pruneWidgetsFromStacks([id], true);
        }
        root.desktopLayoutRevision++;
        save();
    }

    function findFreeDesktopSpot(w, h, excludeId, screenName, preferredX, preferredY) {
        const bw = Math.max(96, Math.round(Number(w) || 260));
        const bh = Math.max(96, Math.round(Number(h) || 160));
        let screenW = 1600, screenH = 900;
        const screens = Quickshell.screens || [];
        let targetScreen = screens.length > 0 ? screens[0] : null;
        if (screenName && String(screenName).length > 0) {
            for (let s = 0; s < screens.length; s++) {
                if (screens[s] && screens[s].name === screenName) { targetScreen = screens[s]; break; }
            }
        }
        if (targetScreen && targetScreen.width > 300 && targetScreen.height > 200) {
            screenW = Math.round(targetScreen.width);
            screenH = Math.round(targetScreen.height);
        }

        const margin = 16;
        const topSafe = Math.max(40, Math.round((Number(root.barHeight) || 26) + (Number(root.barMargin) || 0) + 14));
        const minX = margin;
        const minY = topSafe;
        const maxX = Math.max(minX, screenW - margin - bw);
        const maxY = Math.max(minY, screenH - margin - bh);

        // Gather all currently occupied rectangles (enabled widgets + enabled desktop folders)
        const occupied = [];
        for (let i = 0; i < Catalog.WIDGETS.length; i++) {
            const wid = Catalog.WIDGETS[i].id;
            if (wid === excludeId) continue;
            const wc = screenName ? getWidgetConfigForScreen(screenName, wid) : getWidgetConfig(wid);
            if (wc && wc.enabled) {
                occupied.push({
                    x: Math.round(Number(wc.x) || 0),
                    y: Math.round(Number(wc.y) || 0),
                    w: Math.max(96, Math.round(Number(wc.width) || wc.compactWidth || 260)),
                    h: Math.max(80, Math.round(Number(wc.height) || wc.compactHeight || 150))
                });
            }
        }
        const folders = Array.isArray(root.desktopFolders) ? root.desktopFolders : [];
        for (let j = 0; j < folders.length; j++) {
            const f = folders[j];
            if (!f || !f.enabled || f.id === excludeId) continue;
            occupied.push({
                x: Math.round(Number(f.x) || 0),
                y: Math.round(Number(f.y) || 0),
                w: Math.max(96, Math.round(Number(f.width) || 96)),
                h: Math.max(102, Math.round(Number(f.height) || 102))
            });
        }

        function overlapArea(cx, cy, pad) {
            let total = 0;
            for (let k = 0; k < occupied.length; k++) {
                const o = occupied[k];
                const ox1 = o.x - pad, oy1 = o.y - pad;
                const ox2 = o.x + o.w + pad, oy2 = o.y + o.h + pad;
                const ix = Math.max(0, Math.min(cx + bw, ox2) - Math.max(cx, ox1));
                const iy = Math.max(0, Math.min(cy + bh, oy2) - Math.max(cy, oy1));
                total += ix * iy;
            }
            return total;
        }

        // 1. Keep preferred coordinates if they fit on screen and don't overlap anything
        if (typeof preferredX === "number" && !isNaN(preferredX) && typeof preferredY === "number" && !isNaN(preferredY)) {
            const px = Math.max(minX, Math.min(maxX, Math.round(preferredX)));
            const py = Math.max(minY, Math.min(maxY, Math.round(preferredY)));
            if (overlapArea(px, py, 12) === 0) return { x: px, y: py };
        }

        // 2. Scan clean grid positions (16px step) for the first completely free space with 12px breathing room
        const step = 16;
        for (const pad of [12, 4]) {
            for (let cy = minY; cy <= maxY; cy += step) {
                for (let cx = minX; cx <= maxX; cx += step) {
                    if (overlapArea(cx, cy, pad) === 0) {
                        return { x: Math.round(cx), y: Math.round(cy) };
                    }
                }
            }
        }

        // 3. Fallback when screen is completely full: pick spot with minimum overlap
        let bestX = minX, bestY = minY, bestArea = 1e18;
        for (let cy = minY; cy <= maxY; cy += 24) {
            for (let cx = minX; cx <= maxX; cx += 24) {
                const a = overlapArea(cx, cy, 0);
                if (a < bestArea) {
                    bestArea = a;
                    bestX = cx;
                    bestY = cy;
                }
            }
        }
        return { x: Math.round(bestX), y: Math.round(bestY) };
    }

    function toggleWidget(id) {
        const cur = getWidgetConfig(id);
        const nextEnabled = !cur.enabled;
        if (nextEnabled) {
            if (!root.desktopWidgetsEnabled) root.desktopWidgetsEnabled = true;
            const spot = findFreeDesktopSpot(cur.width || cur.compactWidth, cur.height || cur.compactHeight, id, "", cur.x, cur.y);
            updateWidget(id, { enabled: true, x: spot.x, y: spot.y });
        } else {
            updateWidget(id, { enabled: false });
        }
    }

    function findFolderIndexByPath(rawPath) {
        const target = expandHome(rawPath).replace(/\/+$/, "") || "/";
        const list = Array.isArray(desktopFolders) ? desktopFolders : [];
        for (let i = 0; i < list.length; i++) {
            const p = expandHome(list[i].path).replace(/\/+$/, "") || "/";
            if (p === target) return i;
        }
        return -1;
    }

    function addDesktopFolder(rawPath, customLabel, customIcon, customColorKey, targetX, targetY, isFile) {
        const normalized = expandHome(rawPath).replace(/\/+$/, "") || "/";
        const list = Array.isArray(desktopFolders) ? desktopFolders.slice() : [];
        const hasPos = (typeof targetX === "number" && !isNaN(targetX) && typeof targetY === "number" && !isNaN(targetY));
        const existingIdx = findFolderIndexByPath(normalized);
        if (existingIdx >= 0) {
            const patch = { enabled: true };
            if (hasPos) {
                patch.x = Math.round(targetX);
                patch.y = Math.round(targetY);
            }
            if (isFile !== undefined && isFile !== null) patch.isFile = !!isFile;
            if (customLabel && String(customLabel).trim().length > 0) patch.label = String(customLabel).trim();
            if (customIcon && String(customIcon).length > 0) patch.icon = String(customIcon);
            if (customColorKey && String(customColorKey).length > 0) patch.colorKey = String(customColorKey);
            list[existingIdx] = Object.assign({}, list[existingIdx], patch);
            root.desktopFolders = list;
            root.desktopLayoutRevision++;
            save();
            return list[existingIdx].id;
        }
        const parts = normalized.split("/").filter(s => s.length > 0);
        const fallbackLabel = parts.length > 0 ? parts[parts.length - 1] : "Root";
        const id = (isFile ? "file-" : "folder-") + Date.now() + "-" + Math.floor(Math.random() * 1000);
        const col = list.length % 4;
        const row = Math.floor(list.length / 4);
        // Pick a smart default icon & color for common directory names or file extensions if none supplied
        let autoIcon = isFile ? "󰈔" : "󰉋";
        let autoColor = "#4A90E2";
        const low = fallbackLabel.toLowerCase();
        if (isFile) {
            const dot = low.lastIndexOf(".");
            const ext = dot >= 0 ? low.slice(dot + 1) : "";
            if (["png", "jpg", "jpeg", "webp", "gif", "svg", "avif"].indexOf(ext) !== -1) { autoIcon = "󰋩"; autoColor = "#A855F7"; }
            else if (["mp4", "mkv", "webm", "mov", "avi"].indexOf(ext) !== -1) { autoIcon = "󰕧"; autoColor = "#E67E22"; }
            else if (["mp3", "flac", "wav", "ogg", "m4a"].indexOf(ext) !== -1) { autoIcon = "󰝚"; autoColor = "#EC4899"; }
            else if (ext === "pdf") { autoIcon = "󰈦"; autoColor = "#E05A5A"; }
            else if (["zip", "tar", "gz", "xz", "7z", "rar", "zst"].indexOf(ext) !== -1) { autoIcon = "󰗄"; autoColor = "#F59E0B"; }
            else if (["py", "js", "ts", "qml", "lua", "rs", "go", "c", "cpp", "h", "sh", "json", "toml", "yaml", "yml", "md", "txt"].indexOf(ext) !== -1) { autoIcon = "󰈮"; autoColor = "#3B82F6"; }
            else if (["doc", "docx", "odt", "rtf", "csv", "xlsx", "pptx"].indexOf(ext) !== -1) { autoIcon = "󰈙"; autoColor = "#2563EB"; }
            else { autoIcon = "󰈔"; autoColor = "#64748B"; }
        } else {
            if (low === "desktop") autoIcon = "󰟀";
            else if (low === "documents" || low === "docs") autoIcon = "󰈙";
            else if (low === "downloads") autoIcon = "󰉍";
            else if (low === "pictures" || low === "photos" || low === "wallpapers") autoIcon = "󰉏";
            else if (low === "projects" || low === "code" || low === "dev" || low === "src") autoIcon = "󰅩";
            else if (low === "music" || low === "audio") autoIcon = "󰌳";
            else if (low === "videos" || low === "recordings") autoIcon = "󰕧";
            else if (low === "books") autoIcon = "󰂺";
            else if (low === "games") autoIcon = "󰊗";
            else if (low === ".config" || low === "config") autoIcon = "󰒓";
        }

        const freeSpot = hasPos ? { x: Math.round(targetX), y: Math.round(targetY) } : findFreeDesktopSpot(96, 102, id, "", 360 + col * 108, 236 + row * 112);

        list.push({
            id: id,
            label: (customLabel && String(customLabel).trim().length > 0) ? String(customLabel).trim() : fallbackLabel,
            path: normalized,
            icon: (customIcon && String(customIcon).length > 0) ? String(customIcon) : autoIcon,
            colorKey: (customColorKey && String(customColorKey).length > 0) ? String(customColorKey) : autoColor,
            isFile: !!isFile,
            enabled: true,
            x: freeSpot.x,
            y: freeSpot.y,
            width: 96,
            height: 102,
            expanded: false
        });
        root.desktopFolders = list;
        root.desktopLayoutRevision++;
        save();
        return id;
    }

    function updateDesktopFolder(id, patch) {
        const list = Array.isArray(desktopFolders) ? desktopFolders.slice() : [];
        for (let i = 0; i < list.length; i++) {
            if (list[i].id === id) {
                const merged = Object.assign({}, list[i], patch || {});
                merged.x = Math.round(Number(merged.x) || 0);
                merged.y = Math.round(Number(merged.y) || 0);
                merged.width = Math.round(Number(merged.width) || 96);
                merged.height = Math.round(Number(merged.height) || 102);
                merged.icon = String(merged.icon || "󰉋");
                merged.colorKey = String(merged.colorKey || "#4A90E2");
                merged.enabled = !!merged.enabled;
                merged.expanded = !!merged.expanded;
                list[i] = merged;
                root.desktopFolders = list;
                root.desktopLayoutRevision++;
                save();
                return;
            }
        }
    }

    function removeDesktopFolder(id) {
        const list = (Array.isArray(desktopFolders) ? desktopFolders : []).filter(f => f.id !== id);
        root.desktopFolders = list;
        root.desktopLayoutRevision++;
        save();
    }

    // Atomic batch commit for multi-selected widgets & folders (single revision bump & save,
    // prevents Repeater delegate rebuilds or onCfgChanged from clobbering sibling items mid-loop).
    function batchUpdateDesktopItems(screenName, widgetPatches, folderPatches) {
        const sName = String(screenName || "");
        let changed = false;

        if (Array.isArray(widgetPatches) && widgetPatches.length > 0) {
            const nextGlobal = Object.assign({}, desktopWidgets || {});
            const nextByMon = Object.assign({}, desktopWidgetsByMonitor || {});
            const monMap = sName.length > 0
                ? ((nextByMon[sName] && typeof nextByMon[sName] === "object")
                    ? Object.assign({}, nextByMon[sName])
                    : Object.assign({}, desktopWidgets || {}))
                : null;

            for (let i = 0; i < widgetPatches.length; i++) {
                const wp = widgetPatches[i];
                if (!wp || !wp.id) continue;
                const id = String(wp.id);
                const cur = sName.length > 0 ? getWidgetConfigForScreen(sName, id) : getWidgetConfig(id);
                const merged = Object.assign({}, cur, wp.patch || {});
                const entry = {
                    enabled: !!merged.enabled,
                    x: Math.round(Number(merged.x) || 0),
                    y: Math.round(Number(merged.y) || 0),
                    width: Math.round(Number(merged.width) || cur.compactWidth),
                    height: Math.round(Number(merged.height) || cur.compactHeight),
                    expanded: !!merged.expanded
                };
                nextGlobal[id] = entry;
                if (monMap) monMap[id] = entry;
                if (id === "clock") {
                    root.desktopClockX = entry.x;
                    root.desktopClockY = entry.y;
                } else if (id === "system") {
                    root.desktopSystemX = entry.x;
                    root.desktopSystemY = entry.y;
                }
                changed = true;
            }
            if (monMap) {
                nextByMon[sName] = monMap;
                root.desktopWidgetsByMonitor = nextByMon;
            }
            root.desktopWidgets = nextGlobal;
        }

        if (Array.isArray(folderPatches) && folderPatches.length > 0) {
            const list = Array.isArray(desktopFolders) ? desktopFolders.slice() : [];
            const patchById = {};
            for (let i = 0; i < folderPatches.length; i++) {
                const fp = folderPatches[i];
                if (fp && fp.id) patchById[String(fp.id)] = fp.patch || {};
            }
            for (let j = 0; j < list.length; j++) {
                const patch = patchById[String(list[j].id)];
                if (!patch) continue;
                const merged = Object.assign({}, list[j], patch);
                merged.x = Math.round(Number(merged.x) || 0);
                merged.y = Math.round(Number(merged.y) || 0);
                merged.width = Math.round(Number(merged.width) || 96);
                merged.height = Math.round(Number(merged.height) || 102);
                merged.icon = String(merged.icon || "󰉋");
                merged.colorKey = String(merged.colorKey || "#4A90E2");
                merged.enabled = !!merged.enabled;
                merged.expanded = !!merged.expanded;
                list[j] = merged;
                changed = true;
            }
            if (changed) root.desktopFolders = list;
        }

        if (changed) {
            root.desktopLayoutRevision++;
            save();
        }
    }

    // Atomic batch removal of selected widgets (hidden) and folder references (unpinned; never deletes disk dirs).
    function batchRemoveDesktopItems(screenName, widgetIds, folderIds) {
        const sName = String(screenName || "");
        let changed = false;

        if (Array.isArray(widgetIds) && widgetIds.length > 0) {
            const nextGlobal = Object.assign({}, desktopWidgets || {});
            const nextByMon = Object.assign({}, desktopWidgetsByMonitor || {});
            const monMap = sName.length > 0
                ? ((nextByMon[sName] && typeof nextByMon[sName] === "object")
                    ? Object.assign({}, nextByMon[sName])
                    : Object.assign({}, desktopWidgets || {}))
                : null;

            for (let i = 0; i < widgetIds.length; i++) {
                const id = String(widgetIds[i] || "");
                if (!id) continue;
                const cur = sName.length > 0 ? getWidgetConfigForScreen(sName, id) : getWidgetConfig(id);
                const entry = {
                    enabled: false,
                    x: Math.round(Number(cur.x) || 0),
                    y: Math.round(Number(cur.y) || 0),
                    width: Math.round(Number(cur.width) || cur.compactWidth),
                    height: Math.round(Number(cur.height) || cur.compactHeight),
                    expanded: !!cur.expanded
                };
                nextGlobal[id] = entry;
                if (monMap) monMap[id] = entry;
                changed = true;
            }
            if (monMap) {
                nextByMon[sName] = monMap;
                root.desktopWidgetsByMonitor = nextByMon;
            }
            root.desktopWidgets = nextGlobal;
        }

        if (Array.isArray(folderIds) && folderIds.length > 0) {
            const removeSet = {};
            for (let i = 0; i < folderIds.length; i++) {
                const fid = String(folderIds[i] || "");
                if (fid) removeSet[fid] = true;
            }
            const prev = Array.isArray(desktopFolders) ? desktopFolders : [];
            const kept = prev.filter(f => !removeSet[String(f.id)]);
            if (kept.length !== prev.length) {
                root.desktopFolders = kept;
                changed = true;
            }
        }

        if (changed) {
            if (Array.isArray(widgetIds) && widgetIds.length > 0) {
                pruneWidgetsFromStacks(widgetIds, true);
            }
            root.desktopLayoutRevision++;
            save();
        }
    }

    // ---- Stackable Desktop Widgets ----
    function findStackForWidget(widgetId) {
        const wid = String(widgetId || "");
        if (!wid) return null;
        const stacks = Array.isArray(desktopWidgetStacks) ? desktopWidgetStacks : [];
        for (let i = 0; i < stacks.length; i++) {
            const st = stacks[i];
            if (!st || !Array.isArray(st.members)) continue;
            const mIdx = st.members.indexOf(wid);
            if (mIdx >= 0) {
                return { stack: st, index: i, memberIndex: mIdx };
            }
        }
        return null;
    }

    function pruneWidgetsFromStacks(widgetIds, silent) {
        if (!Array.isArray(widgetIds) || widgetIds.length === 0) return false;
        const removeSet = {};
        for (let i = 0; i < widgetIds.length; i++) removeSet[String(widgetIds[i])] = true;
        const prev = Array.isArray(desktopWidgetStacks) ? desktopWidgetStacks : [];
        const next = [];
        let changed = false;
        for (let i = 0; i < prev.length; i++) {
            const st = prev[i];
            if (!st || !Array.isArray(st.members)) continue;
            const kept = st.members.filter(m => !removeSet[String(m)]);
            if (kept.length !== st.members.length) changed = true;
            if (kept.length >= 2) {
                const active = Math.max(0, Math.min(kept.length - 1, Number(st.activeIndex) || 0));
                next.push({ id: String(st.id || ("stack-" + i)), members: kept, activeIndex: active });
            } else if (st.members.length >= 2) {
                changed = true;
            }
        }
        if (changed) {
            root.desktopWidgetStacks = next;
            if (!silent) {
                root.desktopLayoutRevision++;
                save();
            }
        }
        return changed;
    }

    // Combines 2+ widgets (or merges existing stacks) into a single stack aligned to anchorId's geometry.
    function stackWidgets(screenName, widgetIds, anchorId) {
        const sName = String(screenName || "");
        const rawIds = Array.isArray(widgetIds) ? widgetIds.map(String).filter(s => s.length > 0) : [];
        if (rawIds.length < 2) return "";

        const prevStacks = Array.isArray(desktopWidgetStacks) ? desktopWidgetStacks : [];
        const anchor = (anchorId && rawIds.indexOf(String(anchorId)) >= 0) ? String(anchorId) : rawIds[0];

        // Collect all unique members, expanding any existing stacks that contain any of rawIds.
        const mergedMembers = [];
        function addMember(id) {
            if (id && mergedMembers.indexOf(id) < 0) mergedMembers.push(id);
        }

        // Preserve anchor's existing stack order first if anchor is already stacked
        const anchorStackInfo = findStackForWidget(anchor);
        if (anchorStackInfo) {
            for (let i = 0; i < anchorStackInfo.stack.members.length; i++) {
                addMember(String(anchorStackInfo.stack.members[i]));
            }
        } else {
            addMember(anchor);
        }

        for (let i = 0; i < rawIds.length; i++) {
            const wid = rawIds[i];
            const info = findStackForWidget(wid);
            if (info) {
                for (let j = 0; j < info.stack.members.length; j++) addMember(String(info.stack.members[j]));
            } else {
                addMember(wid);
            }
        }
        if (mergedMembers.length < 2) return "";

        // Remove merged members from any old stacks
        const memberSet = {};
        for (let i = 0; i < mergedMembers.length; i++) memberSet[mergedMembers[i]] = true;
        const nextStacks = [];
        for (let i = 0; i < prevStacks.length; i++) {
            const st = prevStacks[i];
            if (!st || !Array.isArray(st.members)) continue;
            const kept = st.members.filter(m => !memberSet[String(m)]);
            if (kept.length >= 2) {
                nextStacks.push({
                    id: String(st.id || ("stack-" + i)),
                    members: kept,
                    activeIndex: Math.max(0, Math.min(kept.length - 1, Number(st.activeIndex) || 0))
                });
            }
        }

        const newId = anchorStackInfo ? String(anchorStackInfo.stack.id) : ("stack-" + Date.now());
        const startActive = anchorStackInfo
            ? Math.max(0, Math.min(mergedMembers.length - 1, Number(anchorStackInfo.stack.activeIndex) || 0))
            : 0;
        nextStacks.push({ id: newId, members: mergedMembers, activeIndex: startActive });
        root.desktopWidgetStacks = nextStacks;

        // Align all members to anchor's exact geometry & ensure enabled
        const anchorCfg = sName.length > 0 ? getWidgetConfigForScreen(sName, anchor) : getWidgetConfig(anchor);
        const wPatches = [];
        for (let i = 0; i < mergedMembers.length; i++) {
            wPatches.push({
                id: mergedMembers[i],
                patch: {
                    enabled: true,
                    x: Math.round(Number(anchorCfg.x) || 36),
                    y: Math.round(Number(anchorCfg.y) || 84),
                    width: Math.max(215, Math.round(Number(anchorCfg.width) || 215)),
                    height: Math.max(112, Math.round(Number(anchorCfg.height) || 112)),
                    expanded: !!anchorCfg.expanded
                }
            });
        }
        batchUpdateDesktopItems(sName, wPatches, []);
        return newId;
    }

    function setStackActiveIndex(stackId, nextIndex) {
        const sid = String(stackId || "");
        const prev = Array.isArray(desktopWidgetStacks) ? desktopWidgetStacks : [];
        let changed = false;
        const next = prev.map(st => {
            if (!st || String(st.id) !== sid || !Array.isArray(st.members) || st.members.length === 0) return st;
            const n = st.members.length;
            const idx = ((Math.round(Number(nextIndex) || 0) % n) + n) % n;
            if (idx === Number(st.activeIndex)) return st;
            changed = true;
            return { id: st.id, members: st.members.slice(), activeIndex: idx };
        });
        if (changed) {
            root.desktopWidgetStacks = next;
            save();
        }
    }

    function shuffleStack(stackId, delta) {
        const sid = String(stackId || "");
        const prev = Array.isArray(desktopWidgetStacks) ? desktopWidgetStacks : [];
        for (let i = 0; i < prev.length; i++) {
            if (prev[i] && String(prev[i].id) === sid && Array.isArray(prev[i].members) && prev[i].members.length > 1) {
                const cur = Number(prev[i].activeIndex) || 0;
                setStackActiveIndex(sid, cur + (Number(delta) || 1));
                return;
            }
        }
    }

    function unstackWidget(screenName, widgetId) {
        const wid = String(widgetId || "");
        const sName = String(screenName || "");
        const info = findStackForWidget(wid);
        if (!info) return false;
        const curCfg = sName.length > 0 ? getWidgetConfigForScreen(sName, wid) : getWidgetConfig(wid);
        pruneWidgetsFromStacks([wid], true);
        // Nudge popped-out widget cleanly to the right (or left if near screen edge)
        const w = Math.max(215, Math.round(Number(curCfg.width) || 215));
        const nx = Math.round(Number(curCfg.x) || 36) + w + 14;
        batchUpdateDesktopItems(sName, [{
            id: wid,
            patch: { x: nx, y: Math.round(Number(curCfg.y) || 84) }
        }], []);
        return true;
    }

    function updateStackGeometry(screenName, widgetId, gx, gy, gw, gh, gExpanded) {
        const info = findStackForWidget(widgetId);
        if (!info) {
            updateWidgetForScreen(screenName, widgetId, {
                x: gx, y: gy, width: gw, height: gh, expanded: gExpanded
            });
            return;
        }
        const patches = [];
        for (let i = 0; i < info.stack.members.length; i++) {
            patches.push({
                id: String(info.stack.members[i]),
                patch: { x: gx, y: gy, width: gw, height: gh, expanded: !!gExpanded }
            });
        }
        batchUpdateDesktopItems(screenName, patches, []);
    }

    function unstackAll(screenName) {
        const sName = String(screenName || "");
        const prev = Array.isArray(desktopWidgetStacks) ? desktopWidgetStacks : [];
        if (prev.length === 0) return false;
        const patches = [];
        for (let i = 0; i < prev.length; i++) {
            const st = prev[i];
            if (!st || !Array.isArray(st.members)) continue;
            for (let m = 1; m < st.members.length; m++) {
                const wid = String(st.members[m]);
                const c = sName.length > 0 ? getWidgetConfigForScreen(sName, wid) : getWidgetConfig(wid);
                patches.push({
                    id: wid,
                    patch: { x: Math.round(Number(c.x) || 36) + m * (Math.max(215, Number(c.width) || 215) + 12) }
                });
            }
        }
        root.desktopWidgetStacks = [];
        if (patches.length > 0) {
            batchUpdateDesktopItems(sName, patches, []);
        } else {
            root.desktopLayoutRevision++;
            save();
        }
        return true;
    }

    function equalizeAllStacks(screenName) {
        const sName = String(screenName || "");
        const prev = Array.isArray(desktopWidgetStacks) ? desktopWidgetStacks : [];
        if (prev.length === 0) return false;
        const patches = [];
        for (let i = 0; i < prev.length; i++) {
            const st = prev[i];
            if (!st || !Array.isArray(st.members) || st.members.length < 2) continue;
            const activeIdx = Math.max(0, Math.min(st.members.length - 1, Number(st.activeIndex) || 0));
            const anchor = String(st.members[activeIdx]);
            const c = sName.length > 0 ? getWidgetConfigForScreen(sName, anchor) : getWidgetConfig(anchor);
            const w = Math.max(215, Math.round(Number(c.width) || 215));
            const h = Math.max(112, Math.round(Number(c.height) || 112));
            for (let m = 0; m < st.members.length; m++) {
                patches.push({
                    id: String(st.members[m]),
                    patch: { x: Math.round(Number(c.x) || 36), y: Math.round(Number(c.y) || 84), width: w, height: h, expanded: !!c.expanded }
                });
            }
        }
        if (patches.length > 0) batchUpdateDesktopItems(sName, patches, []);
        return patches.length > 0;
    }

    function captureDesktopSnapshot() {
        return JSON.parse(JSON.stringify({
            widgets: root.desktopWidgets || ({}),
            byMon: root.desktopWidgetsByMonitor || ({}),
            folders: Array.isArray(root.desktopFolders) ? root.desktopFolders : [],
            stacks: Array.isArray(root.desktopWidgetStacks) ? root.desktopWidgetStacks : []
        }));
    }

    function restoreDesktopSnapshot(snap) {
        if (!snap || typeof snap !== "object") return false;
        root.desktopWidgets = snap.widgets || ({});
        root.desktopWidgetsByMonitor = snap.byMon || ({});
        root.desktopFolders = Array.isArray(snap.folders) ? snap.folders : [];
        root.desktopWidgetStacks = Array.isArray(snap.stacks) ? snap.stacks : [];
        root.desktopLayoutRevision++;
        save();
        return true;
    }

    function resetDesktopLayout() {
        root.desktopClockX = 36;
        root.desktopClockY = 84;
        root.desktopSystemX = 36;
        root.desktopSystemY = 232;
        const next = {};
        for (let i = 0; i < Catalog.WIDGETS.length; i++) {
            const id = Catalog.WIDGETS[i].id;
            const prev = getWidgetConfig(id);
            const def = defaultWidgetConfig(id);
            if (prev.enabled || def.enabled) {
                next[id] = {
                    enabled: prev.enabled,
                    x: def.x,
                    y: def.y,
                    width: def.compactWidth,
                    height: def.compactHeight,
                    expanded: false
                };
            }
        }
        root.desktopWidgets = next;
        root.desktopWidgetsByMonitor = {};
        root.activeLayoutPreset = "";
        const list = (Array.isArray(desktopFolders) && desktopFolders.length > 0)
            ? desktopFolders.slice()
            : defaultDesktopFolders();
        for (let i = 0; i < list.length; i++) {
            const col = i % 4;
            const row = Math.floor(i / 4);
            list[i] = Object.assign({}, list[i], {
                x: 360 + col * 108,
                y: 236 + row * 112,
                width: 96,
                height: 102,
                icon: String(list[i].icon || "󰉋"),
                colorKey: String(list[i].colorKey || "primary"),
                expanded: false
            });
        }
        root.desktopFolders = list;
        root.desktopLayoutRevision++;
        save();
    }

    function ensureDesktopDefaults(hadFoldersKey) {
        if (!hadFoldersKey || !Array.isArray(root.desktopFolders)) {
            root.desktopFolders = defaultDesktopFolders();
        }
        if (!root.desktopWidgets || typeof root.desktopWidgets !== "object") {
            root.desktopWidgets = {};
        }
        root.desktopLayoutRevision++;
    }

    function save() {
        if (isLoaded) saveTimer.restart();
    }

    function flushNow() {
        if (!isLoaded) return;
        saveTimer.stop();
        if (!root._dirEnsured) {
            root._dirEnsured = true;
            Quickshell.execDetached(["mkdir", "-p", root.configDir]);
        }
        const out = {};
        for (let i = 0; i < root.persistedKeys.length; i++) {
            const k = root.persistedKeys[i];
            out[k] = root[k];
        }
        const txt = JSON.stringify(out, null, 2);
        root._lastSavedJson = txt;
        root._selfSaveGuardUntil = Date.now() + 500;
        configFile.setText(txt);
    }

    Component.onDestruction: {
        if (saveTimer.running) root.flushNow();
    }

    function syncFloatingSnapToHypr() {
        const safeSide = String(root.floatSnapSideMode || "halves").replace(/[^a-z0-9_]/g, "");
        const safeTop = String(root.floatSnapTopAction || "layouts").replace(/[^a-z0-9_]/g, "");
        const edge = Math.max(8, Math.min(80, Math.round(Number(root.floatSnapEdgeThreshold) || 24)));
        const gap = Math.max(0, Math.min(32, Math.round(Number(root.floatSnapGap) || 8)));
        const autoMs = Math.max(0, Math.min(6000, Math.round(Number(root.floatSnapAutoCommitMs) || 0)));
        const lua = "if hypr_floating_layout and hypr_floating_layout.configure_snap then hypr_floating_layout.configure_snap({"
            + "enabled=" + (root.floatSnapEnabled ? "true" : "false")
            + ",top_bar=" + (root.floatSnapTopBar ? "true" : "false")
            + ",directional=" + (root.floatSnapDirectional ? "true" : "false")
            + ",assist=" + (root.floatSnapAssist ? "true" : "false")
            + ",unsnap_on_drag=" + (root.floatSnapUnsnapOnDrag ? "true" : "false")
            + ",side_mode='" + safeSide + "'"
            + ",top_action='" + safeTop + "'"
            + ",edge_threshold=" + edge
            + ",gap=" + gap
            + ",auto_commit_ms=" + autoMs
            + "}) end";
        Quickshell.execDetached(["hyprctl", "eval", lua]);
    }

    function resyncFloatingAfterStartup() {
        Quickshell.execDetached([
            "hyprctl", "eval",
            "if hypr_floating_layout and hypr_floating_layout.resync_after_shell_restart then hypr_floating_layout.resync_after_shell_restart() end"
        ]);
        syncFloatingSnapToHypr();
    }

    function set(key, value) {
        if (root[key] === value) return;
        root[key] = value;
        save();
        if (String(key || "").indexOf("floatSnap") === 0) {
            syncFloatingSnapToHypr();
        }
    }

    function isTrayAppHidden(appKey) {
        const k = String(appKey || "").trim().toLowerCase();
        if (!k || !Array.isArray(root.trayHiddenApps)) return false;
        for (let i = 0; i < root.trayHiddenApps.length; i++) {
            if (String(root.trayHiddenApps[i] || "").trim().toLowerCase() === k) return true;
        }
        return false;
    }

    function hideTrayApp(appKey) {
        const k = String(appKey || "").trim();
        if (!k || isTrayAppHidden(k)) return;
        const next = Array.isArray(root.trayHiddenApps) ? root.trayHiddenApps.slice() : [];
        next.push(k);
        root.trayHiddenApps = next;
        save();
    }

    function unhideTrayApp(appKey) {
        const k = String(appKey || "").trim().toLowerCase();
        if (!k || !Array.isArray(root.trayHiddenApps)) return;
        root.trayHiddenApps = root.trayHiddenApps.filter(x => String(x || "").trim().toLowerCase() !== k);
        save();
    }

    function isNotificationAppMuted(appName) {
        const k = String(appName || "").trim().toLowerCase();
        if (!k || !Array.isArray(root.mutedNotificationApps)) return false;
        for (let i = 0; i < root.mutedNotificationApps.length; i++) {
            if (String(root.mutedNotificationApps[i] || "").trim().toLowerCase() === k) return true;
        }
        return false;
    }

    function toggleMutedNotificationApp(appName) {
        const k = String(appName || "").trim();
        if (!k) return;
        const low = k.toLowerCase();
        const cur = Array.isArray(root.mutedNotificationApps) ? root.mutedNotificationApps.slice() : [];
        const filtered = cur.filter(x => String(x || "").trim().toLowerCase() !== low);
        if (filtered.length === cur.length) filtered.push(k);
        root.mutedNotificationApps = filtered;
        save();
    }

    function barMeta(id) {
        const k = String(id || "");
        for (let i = 0; i < root.barModuleCatalog.length; i++) {
            if (root.barModuleCatalog[i].id === k) return root.barModuleCatalog[i];
        }
        return { id: k, label: k, shortLabel: k, icon: "󰒓", legacyKey: "" };
    }

    function _applyBarState(leftArr, centerArr, rightArr, shouldSave) {
        const allowed = {};
        for (let i = 0; i < root.allBarModules.length; i++) allowed[root.allBarModules[i]] = true;

        const seen = {};
        function clean(src) {
            const out = [];
            if (!Array.isArray(src)) return out;
            for (let i = 0; i < src.length; i++) {
                const k = String(src[i] || "");
                if (!allowed[k]) continue;
                if (k === "sep") {
                    out.push(k);
                } else if (!seen[k]) {
                    seen[k] = true;
                    out.push(k);
                }
            }
            return out;
        }

        const nextLeft = clean(leftArr);
        const nextCenter = clean(centerArr);
        const nextRight = clean(rightArr);

        root.bar = { left: nextLeft, center: nextCenter, right: nextRight };
        root.barLeftOrder = nextLeft.slice();
        root.barRightOrder = nextRight.slice();

        // Keep legacy show* booleans in sync so self-gating modules (LayoutModule, ActivityPillModule, etc.) stay consistent.
        for (let i = 0; i < root.barModuleCatalog.length; i++) {
            const m = root.barModuleCatalog[i];
            if (m.legacyKey && m.legacyKey.length > 0) {
                const active = !!seen[m.id];
                if (root[m.legacyKey] !== active) root[m.legacyKey] = active;
            }
        }
        if (shouldSave) save();
    }

    function normalizeBarState(hadBarKey) {
        if (hadBarKey && root.bar && typeof root.bar === "object") {
            _applyBarState(
                Array.isArray(root.bar.left) ? root.bar.left : [],
                Array.isArray(root.bar.center) ? root.bar.center : [],
                Array.isArray(root.bar.right) ? root.bar.right : [],
                false
            );
            return;
        }

        // Backward-compatible migration from legacy barLeftOrder / barRightOrder / show* slot flags.
        function legacyEnabled(id) {
            const m = barMeta(id);
            if (!m.legacyKey || m.legacyKey.length === 0) return true;
            return !!root[m.legacyKey];
        }

        const rawLeft = Array.isArray(root.barLeftOrder) ? root.barLeftOrder : root.defaultBar.left;
        const rawRight = Array.isArray(root.barRightOrder) ? root.barRightOrder : root.defaultBar.right;
        const migLeft = [];
        const migCenter = [];
        const migRight = [];
        const seen = {};

        for (let i = 0; i < rawLeft.length; i++) {
            const k = String(rawLeft[i] || "");
            if (root.allBarModules.indexOf(k) >= 0 && (k === "sep" || !seen[k]) && legacyEnabled(k)) {
                if (k !== "sep") seen[k] = true;
                migLeft.push(k);
            }
        }
        for (let i = 0; i < rawRight.length; i++) {
            const k = String(rawRight[i] || "");
            if (root.allBarModules.indexOf(k) >= 0 && (k === "sep" || !seen[k]) && legacyEnabled(k)) {
                if (k !== "sep") seen[k] = true;
                migRight.push(k);
            }
        }
        if (!seen["clock"] && legacyEnabled("clock")) {
            seen["clock"] = true;
            migCenter.push("clock");
        }
        _applyBarState(migLeft, migCenter, migRight, false);
    }

    function barZoneOf(id) {
        const k = String(id || "");
        const b = root.bar || root.defaultBar;
        if (Array.isArray(b.left) && b.left.indexOf(k) >= 0) return "left";
        if (Array.isArray(b.center) && b.center.indexOf(k) >= 0) return "center";
        if (Array.isArray(b.right) && b.right.indexOf(k) >= 0) return "right";
        return "";
    }

    function barAvailableModules() {
        const out = [];
        for (let i = 0; i < root.barModuleCatalog.length; i++) {
            const m = root.barModuleCatalog[i];
            if (m.repeatable) continue;
            if (barZoneOf(m.id) === "") out.push(m);
        }
        return out;
    }

    function barInsertAt(zone, id, targetIndex) {
        const k = String(id || "");
        if (root.allBarModules.indexOf(k) < 0) return;
        const z = (zone === "left" || zone === "center" || zone === "right") ? zone : "right";
        const b = root.bar || root.defaultBar;
        let left = (Array.isArray(b.left) ? b.left : []).slice();
        let center = (Array.isArray(b.center) ? b.center : []).slice();
        let right = (Array.isArray(b.right) ? b.right : []).slice();

        let idx = Number(targetIndex);
        const targetArrBefore = (z === "left") ? left : (z === "center" ? center : right);
        if (isNaN(idx) || idx < 0) idx = targetArrBefore.length;

        if (k !== "sep") {
            const oldIdxInTarget = targetArrBefore.indexOf(k);
            left = left.filter(x => x !== k);
            center = center.filter(x => x !== k);
            right = right.filter(x => x !== k);
            if (oldIdxInTarget >= 0 && oldIdxInTarget < idx) idx--;
        }

        const dst = (z === "left") ? left : (z === "center" ? center : right);
        const clamped = Math.max(0, Math.min(dst.length, Math.round(idx)));
        dst.splice(clamped, 0, k);
        _applyBarState(left, center, right, true);
    }

    function barReorderInZone(zone, fromIdx, toIdx) {
        const z = (zone === "left" || zone === "center" || zone === "right") ? zone : "right";
        const b = root.bar || root.defaultBar;
        const left = (Array.isArray(b.left) ? b.left : []).slice();
        const center = (Array.isArray(b.center) ? b.center : []).slice();
        const right = (Array.isArray(b.right) ? b.right : []).slice();
        const arr = (z === "left") ? left : (z === "center" ? center : right);

        const from = Math.round(Number(fromIdx));
        let to = Math.round(Number(toIdx));
        if (isNaN(from) || isNaN(to) || from < 0 || from >= arr.length) return;
        if (to < 0) to = 0;
        if (to > arr.length) to = arr.length;
        if (from === to || from + 1 === to) return;

        const item = arr.splice(from, 1)[0];
        if (from < to) to--;
        const clamped = Math.max(0, Math.min(arr.length, to));
        arr.splice(clamped, 0, item);
        _applyBarState(left, center, right, true);
    }

    function barRemoveAt(zone, idx) {
        const z = (zone === "left" || zone === "center" || zone === "right") ? zone : "right";
        const b = root.bar || root.defaultBar;
        const left = (Array.isArray(b.left) ? b.left : []).slice();
        const center = (Array.isArray(b.center) ? b.center : []).slice();
        const right = (Array.isArray(b.right) ? b.right : []).slice();
        const arr = (z === "left") ? left : (z === "center" ? center : right);
        const i = Math.round(Number(idx));
        if (isNaN(i) || i < 0 || i >= arr.length) return;
        arr.splice(i, 1);
        _applyBarState(left, center, right, true);
    }

    function barAddModule(id, targetZone) {
        barInsertAt(targetZone, id, -1);
    }

    function barRemoveModule(id) {
        const k = String(id || "");
        const b = root.bar || root.defaultBar;
        const left = (Array.isArray(b.left) ? b.left : []).filter(x => x !== k);
        const center = (Array.isArray(b.center) ? b.center : []).filter(x => x !== k);
        const right = (Array.isArray(b.right) ? b.right : []).filter(x => x !== k);
        _applyBarState(left, center, right, true);
    }

    function barJumpModule(id, targetZone) {
        barAddModule(id, targetZone);
    }

    function barCanMoveLeft(id) {
        const k = String(id || "");
        const b = root.bar || root.defaultBar;
        const left = Array.isArray(b.left) ? b.left : [];
        const center = Array.isArray(b.center) ? b.center : [];
        const right = Array.isArray(b.right) ? b.right : [];
        if (right.indexOf(k) >= 0) return true;
        if (center.indexOf(k) >= 0) return true;
        return left.indexOf(k) > 0;
    }

    function barCanMoveRight(id) {
        const k = String(id || "");
        const b = root.bar || root.defaultBar;
        const left = Array.isArray(b.left) ? b.left : [];
        const center = Array.isArray(b.center) ? b.center : [];
        const right = Array.isArray(b.right) ? b.right : [];
        if (left.indexOf(k) >= 0) return true;
        if (center.indexOf(k) >= 0) return true;
        const rIdx = right.indexOf(k);
        return rIdx >= 0 && rIdx < right.length - 1;
    }

    function barMoveModule(id, dir) {
        const k = String(id || "");
        const b = root.bar || root.defaultBar;
        const left = (Array.isArray(b.left) ? b.left : []).slice();
        const center = (Array.isArray(b.center) ? b.center : []).slice();
        const right = (Array.isArray(b.right) ? b.right : []).slice();

        const li = left.indexOf(k);
        const ci = center.indexOf(k);
        const ri = right.indexOf(k);

        if (dir < 0) {
            if (li > 0) {
                left[li] = left[li - 1]; left[li - 1] = k;
            } else if (ci > 0) {
                center[ci] = center[ci - 1]; center[ci - 1] = k;
            } else if (ci === 0) {
                center.splice(0, 1);
                left.push(k);
            } else if (ri > 0) {
                right[ri] = right[ri - 1]; right[ri - 1] = k;
            } else if (ri === 0) {
                right.splice(0, 1);
                center.push(k);
            } else {
                return;
            }
        } else if (dir > 0) {
            if (li >= 0 && li < left.length - 1) {
                left[li] = left[li + 1]; left[li + 1] = k;
            } else if (li >= 0 && li === left.length - 1) {
                left.splice(li, 1);
                center.unshift(k);
            } else if (ci >= 0 && ci < center.length - 1) {
                center[ci] = center[ci + 1]; center[ci + 1] = k;
            } else if (ci >= 0 && ci === center.length - 1) {
                center.splice(ci, 1);
                right.unshift(k);
            } else if (ri >= 0 && ri < right.length - 1) {
                right[ri] = right[ri + 1]; right[ri + 1] = k;
            } else {
                return;
            }
        } else {
            return;
        }
        _applyBarState(left, center, right, true);
    }

    function resetBarLayout() {
        _applyBarState(
            root.defaultBar.left.slice(),
            root.defaultBar.center.slice(),
            root.defaultBar.right.slice(),
            true
        );
    }

    function loadFromJson(raw) {
        const txt = String(raw || "");
        if (root.isLoaded && root._lastSavedJson.length > 0 && txt === root._lastSavedJson) {
            return;
        }
        let hadFoldersKey = false;
        let hadBarKey = false;
        try {
            if (txt.trim().length > 0) {
                const parsed = JSON.parse(txt);
                for (let i = 0; i < persistedKeys.length; i++) {
                    const k = persistedKeys[i];
                    if (parsed.hasOwnProperty(k)) {
                        root[k] = parsed[k];
                        if (k === "desktopFolders") hadFoldersKey = true;
                        if (k === "bar") hadBarKey = true;
                    }
                }
            }
        } catch (e) {
            console.warn("Config: failed to parse settings.json:", e);
        }
        normalizeBarState(hadBarKey);
        ensureDesktopDefaults(hadFoldersKey);
        root._lastSavedJson = txt;
        root._dirEnsured = true;
        isLoaded = true;
        if (!hadBarKey) save();
        if (!root._startupResyncScheduled) {
            root._startupResyncScheduled = true;
            startupFloatingResyncTimer.restart();
        } else {
            syncFloatingSnapToHypr();
        }
    }

    Timer {
        id: saveTimer
        interval: 300
        repeat: false
        onTriggered: root.flushNow()
    }

    Timer {
        id: startupFloatingResyncTimer
        interval: 350
        repeat: false
        onTriggered: root.resyncFloatingAfterStartup()
    }

    FileView {
        id: configFile
        path: root.configPath
        watchChanges: true
        onFileChanged: {
            if (Date.now() < root._selfSaveGuardUntil) return;
            reload();
        }
        onLoaded: root.loadFromJson(text())
        onLoadFailed: {
            root.normalizeBarState(false);
            root.ensureDesktopDefaults(false);
            root.isLoaded = true;
            if (!root._startupResyncScheduled) {
                root._startupResyncScheduled = true;
                startupFloatingResyncTimer.restart();
            } else {
                root.syncFloatingSnapToHypr();
            }
        }
    }
}
