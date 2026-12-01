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

    // Appearance
    property string fontFamily: "JetBrainsMono Nerd Font Propo"
    property real fontScale: 1.0
    property int cornerRadius: 0

    // Bar
    property int barHeight: 22
    property int barMargin: 0
    property bool autoHideBar: false
    property bool barTransparent: false
    property real barOpacity: 1.0
    property bool barSmartContrast: true
    property bool showWorkspaces: true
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
    property bool showSystemTelemetry: false
    property string clockFormat: "weekday"

    // Auto Power Profile rules (BatteryMonitor)
    property bool autoPowerProfile: false
    property string acPowerProfile: "balanced"
    property string batteryPowerProfile: "power-saver"
    property int lowBatteryPowerSaverThreshold: 20

    // Launcher file search filters (synced alongside dsearch config)
    property var launcherExcludedExtensions: ["bak", "backup", "fos", "tmp", "part", "swp", "lock"]
    property var launcherAllowedExtensions: []

    // Desktop widgets (legacy coordinates kept for backwards compatibility)
    property bool desktopWidgetsEnabled: true
    property bool showDesktopWidgetsButton: true
    property bool desktopGridSnap: true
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

    readonly property var persistedKeys: [
        "fontFamily", "fontScale", "cornerRadius",
        "barHeight", "barMargin", "autoHideBar", "barTransparent", "barOpacity", "barSmartContrast",
        "showWorkspaces", "showMpris", "showDictation", "showCaffeine", "showDsearch", "showTray",
        "trayCollapsible", "trayHiddenApps",
        "showNetwork", "showBluetooth", "showBattery", "showClock", "showNotificationsBell", "mutedNotificationApps", "showActivityPill", "showSystemTelemetry", "clockFormat",
        "autoPowerProfile", "acPowerProfile", "batteryPowerProfile", "lowBatteryPowerSaverThreshold",
        "launcherExcludedExtensions", "launcherAllowedExtensions",
        "desktopWidgetsEnabled", "showDesktopWidgetsButton", "desktopGridSnap", "desktopClockX", "desktopClockY", "desktopSystemX", "desktopSystemY",
        "desktopWidgets", "desktopWidgetsByMonitor", "desktopLayoutPresets", "activeLayoutPreset",
        "desktopWidgetData", "desktopFolders", "desktopWeatherCity", "desktopWeatherUnits",
        "terminalCmd", "wallpaperDir", "captureSaveDir", "recordingSaveDir",
        "nightLightEnabled", "nightLightTemp",
        "autoThemeSchedule", "dayThemeHour", "nightThemeHour", "dayWallpaper", "nightWallpaper"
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
        next[id] = value;
        root.desktopWidgetData = next;
        save();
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
        root.desktopLayoutRevision++;
        save();
    }

    function toggleWidget(id) {
        const cur = getWidgetConfig(id);
        updateWidget(id, { enabled: !cur.enabled });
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

    function addDesktopFolder(rawPath, customLabel, customIcon, customColorKey, targetX, targetY) {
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
        const id = "folder-" + Date.now() + "-" + Math.floor(Math.random() * 1000);
        const col = list.length % 4;
        const row = Math.floor(list.length / 4);
        // Pick a smart default icon for common directory names if none supplied
        let autoIcon = "󰉋";
        const low = fallbackLabel.toLowerCase();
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

        list.push({
            id: id,
            label: (customLabel && String(customLabel).trim().length > 0) ? String(customLabel).trim() : fallbackLabel,
            path: normalized,
            icon: (customIcon && String(customIcon).length > 0) ? String(customIcon) : autoIcon,
            colorKey: (customColorKey && String(customColorKey).length > 0) ? String(customColorKey) : "#4A90E2",
            enabled: true,
            x: hasPos ? Math.round(targetX) : (360 + col * 108),
            y: hasPos ? Math.round(targetY) : (236 + row * 112),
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
        Quickshell.execDetached(["mkdir", "-p", root.configDir]);
        const out = {};
        for (let i = 0; i < root.persistedKeys.length; i++) {
            const k = root.persistedKeys[i];
            out[k] = root[k];
        }
        configFile.setText(JSON.stringify(out, null, 2));
    }

    Component.onDestruction: {
        if (saveTimer.running) root.flushNow();
    }

    function set(key, value) {
        if (root[key] === value) return;
        root[key] = value;
        save();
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

    function loadFromJson(raw) {
        let hadFoldersKey = false;
        try {
            if (raw && raw.trim().length > 0) {
                const parsed = JSON.parse(raw);
                for (let i = 0; i < persistedKeys.length; i++) {
                    const k = persistedKeys[i];
                    if (parsed.hasOwnProperty(k)) {
                        root[k] = parsed[k];
                        if (k === "desktopFolders") hadFoldersKey = true;
                    }
                }
            }
        } catch (e) {
            console.warn("Config: failed to parse settings.json:", e);
        }
        ensureDesktopDefaults(hadFoldersKey);
        isLoaded = true;
    }

    Timer {
        id: saveTimer
        interval: 300
        repeat: false
        onTriggered: root.flushNow()
    }

    FileView {
        id: configFile
        path: root.configPath
        watchChanges: true
        onFileChanged: reload()
        onLoaded: root.loadFromJson(text())
        onLoadFailed: {
            root.ensureDesktopDefaults(false);
            root.isLoaded = true;
        }
    }
}
