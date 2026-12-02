pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

Singleton {
    id: root

    readonly property string fontFamily: Config.fontFamily
    readonly property int fontSize: Math.max(10, Math.round(13 * Config.fontScale))
    readonly property int fontSizeSmall: Math.max(9, Math.round(11 * Config.fontScale))
    readonly property int fontSizeLarge: Math.max(12, Math.round(15 * Config.fontScale))
    readonly property int barHeight: Config.barHeight
    // Bar and popup geometry is driven by the user's persisted settings.
    readonly property int barRadius: Config.cornerRadius
    readonly property int barMargin: Config.barMargin
    // Fixed width of every icon module on the right (like Waybar)
    readonly property int moduleWidth: 31
    readonly property int moduleRadius: 0
    readonly property int popupRadius: Config.cornerRadius
    readonly property color popupBorderColor: isDark ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(0, 0, 0, 0.14)
    readonly property int popupBorderWidth: 1
    // Synced with Hyprland general:gaps_out & general:border_size so popups
    // align cleanly with tiled windows without breaking their outer border.
    property int windowGapTop: 11
    property int windowGapRight: 11
    property int windowGapBottom: 11
    property int windowGapLeft: 11
    property int windowBorderSize: 1
    readonly property int popupGapTop: windowGapTop + windowBorderSize
    readonly property int popupGapRight: windowGapRight + windowBorderSize
    readonly property int popupGapBottom: windowGapBottom + windowBorderSize
    readonly property int popupGapLeft: windowGapLeft + windowBorderSize

    // Theme mode tracked from ~/.config/theme/state/mode (symlinked at ~/.config/hypr/theme-mode).
    readonly property string dthemeBin: Quickshell.env("HOME") + "/.local/bin/dtheme"
    readonly property string themeModePath: Quickshell.env("HOME") + "/.config/theme/state/mode"
    property string mode: "dark"
    property string inspiration: "vercel-black"
    readonly property bool isDark: mode !== "light"

    // Live smart-contrast telemetry updated by Bar when transparent mode is active
    property var barSmartState: ({
        active: false,
        leftLight: false, leftScore: 0.0,
        centerLight: false, centerScore: 0.0,
        rightLight: false, rightScore: 0.0
    })

    // Event-driven wallpaper change tracker (watched via awww cache + dtheme palette reload,
    // zero polling so bar modules & desktop folder labels update ONCE per wallpaper change).
    property string awwwCachePath: ""
    property string activeWallpaperPath: ""
    property int wallpaperRevision: 0

    function notifyWallpaperChanged() {
        root.wallpaperRevision += 1;
    }

    // Defaults mirror palette.json so there is no flash of another theme at startup.
    property color background: "#050505"
    property color foreground: "#ededed"
    property color cursor: "#4688df"
    property color surface: "#0a0a0a"
    property color on_surface: "#fafafa"
    property color surface_variant: "#141414"
    property color on_surface_variant: "#a1a1aa"
    property color primary: "#4688df"
    property color on_primary: "#fafafa"
    property color secondary: "#df8957"
    property color outline: "#52525b"
    property color outline_variant: "#262626"
    property color error: "#c91c51"
    property color on_error: "#fafafa"
    property color warning: "#f09434"
    property color on_warning: "#050505"
    property color success: "#15c988"
    property color on_success: "#050505"
    property color color0: "#0a0a0a"
    property color color1: "#c91c51"
    property color color2: "#15c988"
    property color color3: "#f09434"
    property color color4: "#4688df"
    property color color5: "#df8957"
    property color color6: "#52bad1"
    property color color7: "#a1a1aa"
    property color color8: "#52525b"
    property color color9: "#bf2443"
    property color color10: "#15c988"
    property color color11: "#f09434"
    property color color12: "#4688df"
    property color color13: "#df8957"
    property color color14: "#52bad1"
    property color color15: "#fafafa"

    function alpha(c, a) {
        return Qt.rgba(c.r, c.g, c.b, a);
    }

    function toggleMode() {
        Quickshell.execDetached([root.dthemeBin, "toggle"]);
    }

    function setMode(nextMode) {
        const m = String(nextMode || "").trim().toLowerCase();
        if (m !== "dark" && m !== "light") return;
        Quickshell.execDetached([root.dthemeBin, m]);
    }

    function setPreset(name) {
        const p = String(name || "").trim();
        if (p.length === 0) return;
        Quickshell.execDetached([root.dthemeBin, "preset", "set", p]);
    }

    function setStrength(key, value) {
        const k = String(key || "").trim();
        if (k.length === 0) return;
        Quickshell.execDetached([root.dthemeBin, "strength", "set", k, String(value)]);
    }

    function reapply() {
        Quickshell.execDetached([root.dthemeBin, "apply"]);
    }

    function applyWallpaper(path, outputName) {
        const p = String(path || "").trim();
        if (p.length === 0) return;
        const out = String(outputName || "").trim();
        const isSingle = out.length > 0 && out.toLowerCase() !== "all";
        const primaryName = Quickshell.screens.length > 0 ? String(Quickshell.screens[0].name || "") : "";
        const updatePalette = !isSingle || out === primaryName;
        const script =
            "wp=\"$1\"; dt=\"$2\"; out=\"$3\"; run_dt=\"$4\"; " +
            "if ! pgrep -x awww-daemon >/dev/null 2>&1; then (awww-daemon >/dev/null 2>&1 &); sleep 0.25; fi; " +
            "if [ -n \"$out\" ]; then " +
            "  awww img -o \"$out\" \"$wp\" --transition-type grow --transition-pos 0.5,0.5 --transition-fps 60 --transition-duration 1.2 >/dev/null 2>&1; " +
            "else " +
            "  awww img \"$wp\" --transition-type grow --transition-pos 0.5,0.5 --transition-fps 60 --transition-duration 1.2 >/dev/null 2>&1; " +
            "fi; " +
            "if [ \"$run_dt\" = \"1\" ] && [ -x \"$dt\" ]; then \"$dt\" apply \"$wp\" >/dev/null 2>&1; fi";
        Quickshell.execDetached(["sh", "-c", script, "_", p, root.dthemeBin, isSingle ? out : "", updatePalette ? "1" : "0"]);
        if (updatePalette) root.activeWallpaperPath = p;
        root.notifyWallpaperChanged();
        wpPostApplyTimer.restart();
    }

    readonly property var defaultOnColors: ({
        on_error: "#fafafa",
        on_warning: "#050505",
        on_success: "#050505"
    })

    readonly property var paletteKeys: [
        "background", "foreground", "cursor", "surface", "on_surface",
        "surface_variant", "on_surface_variant", "primary", "on_primary",
        "secondary", "outline", "outline_variant",
        "error", "on_error", "warning", "on_warning", "success", "on_success",
        "color0", "color1", "color2", "color3", "color4", "color5", "color6", "color7",
        "color8", "color9", "color10", "color11", "color12", "color13", "color14", "color15"
    ]

    property string lastText: ""

    function loadPalette(txt) {
        if (!txt || txt === root.lastText) return;
        try {
            const p = JSON.parse(txt);
            if (typeof p.inspiration === "string" && p.inspiration.length > 0) {
                root.inspiration = p.inspiration;
            }
            for (const k of root.paletteKeys) {
                if (typeof p[k] === "string" && p[k].trim().length > 0) {
                    root[k] = p[k].trim();
                } else if (root.defaultOnColors.hasOwnProperty(k)) {
                    root[k] = root.defaultOnColors[k];
                }
            }
            root.lastText = txt;
        } catch (e) {
            console.warn("Theme: could not parse palette.json:", e);
        }
    }

    FileView {
        id: paletteFile
        path: Quickshell.shellPath("palette.json")
        watchChanges: true
        printErrors: false   // palette.json is generated; the built-in colours cover a fresh install
        onFileChanged: reload()
        onLoaded: root.loadPalette(text())
    }

    FileView {
        id: modeFile
        path: root.themeModePath
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            const m = String(text() || "").trim().toLowerCase();
            if (m === "dark" || m === "light") root.mode = m;
        }
    }

    function applyWindowMetrics(raw) {
        const parts = String(raw || "").split("===SEP===");
        const gapsRaw = (parts[0] || "").trim();
        const borderRaw = (parts[1] || "").trim();
        try {
            const obj = JSON.parse(gapsRaw || "{}");
            const spec = typeof obj.css === "string" ? obj.css
                       : (typeof obj.custom === "string" ? obj.custom : "");
            let vals = [];
            if (spec.length > 0) {
                vals = spec.trim().split(/[\s,]+/).map(Number).filter(n => !isNaN(n) && n >= 0);
            } else if (typeof obj.int === "number" && obj.int >= 0) {
                vals = [obj.int];
            }
            if (vals.length === 1) {
                root.windowGapTop = vals[0];
                root.windowGapRight = vals[0];
                root.windowGapBottom = vals[0];
                root.windowGapLeft = vals[0];
            } else if (vals.length === 2) {
                root.windowGapTop = vals[0];
                root.windowGapBottom = vals[0];
                root.windowGapRight = vals[1];
                root.windowGapLeft = vals[1];
            } else if (vals.length === 3) {
                root.windowGapTop = vals[0];
                root.windowGapRight = vals[1];
                root.windowGapLeft = vals[1];
                root.windowGapBottom = vals[2];
            } else if (vals.length >= 4) {
                root.windowGapTop = vals[0];
                root.windowGapRight = vals[1];
                root.windowGapBottom = vals[2];
                root.windowGapLeft = vals[3];
            }
        } catch (e) {}
        try {
            const bObj = JSON.parse(borderRaw || "{}");
            if (typeof bObj.int === "number" && bObj.int >= 0) {
                root.windowBorderSize = Math.round(bObj.int);
            }
        } catch (e) {}
    }

    function refreshWindowGaps() {
        if (!gapsProc.running) gapsProc.running = true;
    }

    Process {
        id: gapsProc
        command: [
            "sh", "-c",
            "hyprctl getoption general:gaps_out -j 2>/dev/null || echo '{}'; " +
            "echo '===SEP==='; " +
            "hyprctl getoption general:border_size -j 2>/dev/null || echo '{}'"
        ]
        stdout: StdioCollector {
            onStreamFinished: root.applyWindowMetrics(text)
        }
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event && String(event.name || "") === "configreloaded") {
                root.refreshWindowGaps();
            }
        }
    }

    Timer {
        id: wpPostApplyTimer
        interval: 450
        repeat: false
        onTriggered: {
            if (awwwCacheFile.path.length > 0) awwwCacheFile.reload();
            root.notifyWallpaperChanged();
        }
    }

    Process {
        id: awwwCacheFinder
        command: [
            "python3",
            Quickshell.shellPath("scripts/wallpaper_contrast.py"),
            "--cache-file",
            (Quickshell.screens.length > 0 ? String(Quickshell.screens[0].name || "") : "")
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const p = String(text || "").trim();
                if (p.length > 0 && p !== root.awwwCachePath) {
                    root.awwwCachePath = p;
                }
            }
        }
    }

    FileView {
        id: awwwCacheFile
        path: root.awwwCachePath
        watchChanges: root.awwwCachePath.length > 0
        printErrors: false
        onFileChanged: {
            reload();
            root.notifyWallpaperChanged();
        }
        onLoaded: {
            const raw = String(text() || "");
            const m = raw.match(/\/[^\x00-\x1f\x7f]+/);
            if (m && m[0] && m[0] !== root.activeWallpaperPath) {
                root.activeWallpaperPath = m[0].trim();
                root.notifyWallpaperChanged();
            }
        }
    }

    Component.onCompleted: {
        root.refreshWindowGaps();
        awwwCacheFinder.running = true;
    }

    // dtheme requests an immediate refresh after writing palette.json.
    // Hyprland keybinds can also toggle or set theme mode/preset directly through Quickshell.
    IpcHandler {
        target: "theme"
        function reload(): void {
            paletteFile.reload();
            modeFile.reload();
            if (awwwCacheFile.path.length > 0) awwwCacheFile.reload();
            else if (!awwwCacheFinder.running) awwwCacheFinder.running = true;
            root.refreshWindowGaps();
            root.notifyWallpaperChanged();
        }
        function toggle(): void { root.toggleMode(); }
        function setMode(mode: string): void { root.setMode(mode); }
        function setPreset(name: string): void { root.setPreset(name); }
        function setStrength(key: string, value: string): void { root.setStrength(key, value); }
        function apply(path: string): void { root.applyWallpaper(path, ""); }
        function applyOn(path: string, output: string): void { root.applyWallpaper(path, output); }
        function reapply(): void { root.reapply(); }
    }
}
