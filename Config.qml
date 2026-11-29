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
    property bool showWorkspaces: true
    property bool showMpris: true
    property bool showDictation: true
    property bool showCaffeine: true
    property bool showDsearch: true
    property bool showTray: true
    property bool showNetwork: true
    property bool showBluetooth: true
    property bool showBattery: true
    property bool showClock: true
    property string clockFormat: "weekday"

    // Desktop widgets (legacy coordinates kept for backwards compatibility)
    property bool desktopWidgetsEnabled: true
    property bool showDesktopWidgetsButton: true
    property int desktopClockX: 36
    property int desktopClockY: 84
    property int desktopSystemX: 36
    property int desktopSystemY: 232

    // Modular desktop widget configs & pinned folders
    property var desktopWidgets: ({})
    property var desktopWidgetData: ({})
    property var desktopFolders: []
    property string desktopWeatherCity: ""
    property string desktopWeatherUnits: "c"
    property int desktopLayoutRevision: 0

    // Apps & Wallpaper
    property string terminalCmd: "ghostty"
    property string wallpaperDir: homeDir + "/Pictures/Wallpapers"

    readonly property var persistedKeys: [
        "fontFamily", "fontScale", "cornerRadius",
        "barHeight", "barMargin", "autoHideBar",
        "showWorkspaces", "showMpris", "showDictation", "showCaffeine", "showDsearch", "showTray",
        "showNetwork", "showBluetooth", "showBattery", "showClock", "clockFormat",
        "desktopWidgetsEnabled", "showDesktopWidgetsButton", "desktopClockX", "desktopClockY", "desktopSystemX", "desktopSystemY",
        "desktopWidgets", "desktopWidgetData", "desktopFolders", "desktopWeatherCity", "desktopWeatherUnits",
        "terminalCmd", "wallpaperDir"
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
            colorKey: "primary",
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

    function updateWidget(id, patch) {
        const next = Object.assign({}, desktopWidgets || {});
        const cur = getWidgetConfig(id);
        const merged = Object.assign({}, cur, patch || {});
        next[id] = {
            enabled: !!merged.enabled,
            x: Math.round(Number(merged.x) || 0),
            y: Math.round(Number(merged.y) || 0),
            width: Math.round(Number(merged.width) || cur.compactWidth),
            height: Math.round(Number(merged.height) || cur.compactHeight),
            expanded: !!merged.expanded
        };
        if (id === "clock") {
            root.desktopClockX = next[id].x;
            root.desktopClockY = next[id].y;
        } else if (id === "system") {
            root.desktopSystemX = next[id].x;
            root.desktopSystemY = next[id].y;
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

    function addDesktopFolder(rawPath, customLabel, customIcon, customColorKey) {
        const normalized = expandHome(rawPath).replace(/\/+$/, "") || "/";
        const list = Array.isArray(desktopFolders) ? desktopFolders.slice() : [];
        const existingIdx = findFolderIndexByPath(normalized);
        if (existingIdx >= 0) {
            list[existingIdx] = Object.assign({}, list[existingIdx], { enabled: true });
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
        list.push({
            id: id,
            label: (customLabel && String(customLabel).trim().length > 0) ? String(customLabel).trim() : fallbackLabel,
            path: normalized,
            icon: (customIcon && String(customIcon).length > 0) ? String(customIcon) : "󰉋",
            colorKey: (customColorKey && String(customColorKey).length > 0) ? String(customColorKey) : "primary",
            enabled: true,
            x: 360 + col * 108,
            y: 236 + row * 112,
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
                merged.colorKey = String(merged.colorKey || "primary");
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

    function set(key, value) {
        if (root[key] === value) return;
        root[key] = value;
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
        onTriggered: {
            Quickshell.execDetached(["mkdir", "-p", root.configDir]);
            const out = {};
            for (let i = 0; i < root.persistedKeys.length; i++) {
                const k = root.persistedKeys[i];
                out[k] = root[k];
            }
            configFile.setText(JSON.stringify(out, null, 2));
        }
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
