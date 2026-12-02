pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

// omaSettings-inspired live Hyprland & shell configuration engine:
// - Reads live Hyprland options via `hyprctl getoption`
// - Applies edits instantly via `hyprctl eval "hl.config(...)"`
// - Persists ONLY modified overrides safely to ~/.config/hypr/conf/dshell-overrides.lua
//   (never overwrites hand-edited decorations.lua / devices.lua / keymaps.lua)
// - Tracks session changes with per-change Undo and Undo All.
Singleton {
    id: root

    readonly property string overridesPath: Quickshell.env("HOME") + "/.config/hypr/conf/dshell-overrides.lua"
    readonly property string windowRulesPath: Quickshell.env("HOME") + "/.config/hypr/conf/dshell-windowrules.lua"

    property bool loaded: false
    property bool _overridesLoaded: false
    property bool _stale: true
    property bool _active: false
    property var overrides: ({})       // "section.key" -> value (written to dshell-overrides.lua)
    property var history: []           // [{ id, label, domain, path, oldVal, newVal }]
    property int _nextHistoryId: 1

    // ---- Live Hyprland state ----
    property int gapsIn: 5
    property int gapsOut: 11
    property int borderSize: 2
    property string layout: "dwindle"
    property int rounding: 0
    property real activeOpacity: 0.92
    property real inactiveOpacity: 0.95
    property bool dimInactive: true
    property real dimStrength: 0.05
    property bool blurEnabled: true
    property int blurSize: 8
    property int blurPasses: 1
    property bool animationsEnabled: true

    // ---- Input & Devices ----
    property string kbLayout: "us"
    property int followMouse: 1
    property real sensitivity: 0.0
    property int repeatRate: 25
    property int repeatDelay: 600
    property bool naturalScroll: true
    property bool tapToClick: true

    function markActive(active) {
        root._active = !!active;
        if (root._active && (root._stale || !root.loaded)) {
            root.refreshAll();
        }
    }

    function refreshAll() {
        root._stale = false;
        if (!readProc.running) readProc.running = true;
    }

    function refresh() {
        root.refreshAll();
    }

    function recordChange(label, domain, path, oldVal, newVal) {
        if (String(oldVal) === String(newVal)) return;
        const list = root.history.slice();
        // Coalesce rapid repeated edits to the same setting while preserving the original baseline oldVal
        for (let i = 0; i < list.length; i++) {
            if (list[i].domain === domain && list[i].path === path) {
                const origOld = list[i].oldVal;
                list.splice(i, 1);
                if (String(origOld) === String(newVal)) {
                    root.history = list;
                    return;
                }
                list.unshift({
                    id: root._nextHistoryId++,
                    label: label,
                    domain: domain,
                    path: path,
                    oldVal: origOld,
                    newVal: newVal
                });
                root.history = list.slice(0, 40);
                return;
            }
        }
        list.unshift({
            id: root._nextHistoryId++,
            label: label,
            domain: domain,
            path: path,
            oldVal: oldVal,
            newVal: newVal
        });
        root.history = list.slice(0, 40);
    }

    function luaLiteral(v) {
        if (typeof v === "boolean") return v ? "true" : "false";
        if (typeof v === "number") return String(Math.round(v * 1000) / 1000);
        return "'" + String(v || "")
            .replace(/\\/g, "\\\\")
            .replace(/'/g, "\\'")
            .replace(/"/g, '\\"')
            .replace(/\r/g, "\\r")
            .replace(/\n/g, "\\n") + "'";
    }

    function parseLuaValue(raw) {
        const s = String(raw || "").trim();
        if (s === "true") return true;
        if (s === "false") return false;
        if (/^-?\d+(\.\d+)?$/.test(s)) return Number(s);
        if ((s.startsWith("'") && s.endsWith("'")) || (s.startsWith('"') && s.endsWith('"'))) {
            const inner = s.slice(1, -1);
            return inner.replace(/\\(.)/g, function (_, ch) {
                if (ch === "n") return "\n";
                if (ch === "r") return "\r";
                if (ch === "t") return "\t";
                return ch;
            });
        }
        return s;
    }

    function parseOverridesLua(raw) {
        const parsed = ({});
        const lines = String(raw || "").split(/\r?\n/);
        const stack = [];
        for (let i = 0; i < lines.length; i++) {
            const line = lines[i].trim();
            if (!line || line.indexOf("--") === 0) continue;
            if (line.indexOf("hl.config(") === 0 || line === "})" || line === ")") continue;
            const openMatch = line.match(/^([a-zA-Z0-9_]+)\s*=\s*\{\s*$/);
            if (openMatch) {
                stack.push(openMatch[1]);
                continue;
            }
            if (/^\}\s*,?\s*$/.test(line)) {
                if (stack.length > 0) stack.pop();
                continue;
            }
            const kvMatch = line.match(/^([a-zA-Z0-9_]+)\s*=\s*(.+?)\s*,?\s*$/);
            if (kvMatch && stack.length >= 1) {
                const fullKey = stack.concat([kvMatch[1]]).join(".");
                parsed[fullKey] = parseLuaValue(kvMatch[2]);
            }
        }
        return parsed;
    }

    function buildLuaConfigExpr(path, val) {
        // Supports 2-level ("general.gaps_out") and 3-level ("decoration.blur.size", "input.touchpad.natural_scroll")
        const parts = String(path).split(".");
        if (parts.length === 2) {
            return "hl.config({ " + parts[0] + " = { " + parts[1] + " = " + luaLiteral(val) + " } })";
        }
        if (parts.length === 3) {
            return "hl.config({ " + parts[0] + " = { " + parts[1] + " = { " + parts[2] + " = " + luaLiteral(val) + " } } })";
        }
        return "";
    }

    function buildKeywordFallback(path, val) {
        const kwPath = String(path).replace(/\./g, ":").replace("tap_to_click", "tap-to-click");
        const vStr = typeof val === "boolean" ? (val ? "true" : "false") : String(val);
        return kwPath + " " + vStr;
    }

    function writeOverridesFile() {
        const tree = ({});
        const keys = Object.keys(root.overrides || ({}));
        for (let i = 0; i < keys.length; i++) {
            const p = keys[i];
            const val = root.overrides[p];
            const parts = p.split(".");
            if (parts.length === 2) {
                if (!tree[parts[0]]) tree[parts[0]] = ({});
                tree[parts[0]][parts[1]] = val;
            } else if (parts.length === 3) {
                if (!tree[parts[0]]) tree[parts[0]] = ({});
                if (!tree[parts[0]][parts[1]] || typeof tree[parts[0]][parts[1]] !== "object") {
                    tree[parts[0]][parts[1]] = ({});
                }
                tree[parts[0]][parts[1]][parts[2]] = val;
            }
        }

        const lines = [
            "-- Auto-managed by Quickshell System Settings (dshell).",
            "-- Safe overrides layer: your hand-edited conf/*.lua files are untouched.",
            "hl.config({"
        ];
        const secs = Object.keys(tree).sort();
        for (let i = 0; i < secs.length; i++) {
            const s = secs[i];
            lines.push("\t" + s + " = {");
            const sub = tree[s];
            const skeys = Object.keys(sub).sort();
            for (let j = 0; j < skeys.length; j++) {
                const k = skeys[j];
                const v = sub[k];
                if (v !== null && typeof v === "object") {
                    lines.push("\t\t" + k + " = {");
                    const nkeys = Object.keys(v).sort();
                    for (let m = 0; m < nkeys.length; m++) {
                        lines.push("\t\t\t" + nkeys[m] + " = " + luaLiteral(v[nkeys[m]]) + ",");
                    }
                    lines.push("\t\t},");
                } else {
                    lines.push("\t\t" + k + " = " + luaLiteral(v) + ",");
                }
            }
            lines.push("\t},");
        }
        lines.push("})");
        overridesFile.setText(lines.join("\n") + "\n");
    }

    function applyLocalProp(path, val) {
        if (path === "general.gaps_in") root.gapsIn = Number(val);
        else if (path === "general.gaps_out") root.gapsOut = Number(val);
        else if (path === "general.border_size") root.borderSize = Number(val);
        else if (path === "general.layout") root.layout = String(val);
        else if (path === "decoration.rounding") root.rounding = Number(val);
        else if (path === "decoration.active_opacity") root.activeOpacity = Number(val);
        else if (path === "decoration.inactive_opacity") root.inactiveOpacity = Number(val);
        else if (path === "decoration.dim_inactive") root.dimInactive = !!val;
        else if (path === "decoration.dim_strength") root.dimStrength = Number(val);
        else if (path === "decoration.blur.enabled") root.blurEnabled = !!val;
        else if (path === "decoration.blur.size") root.blurSize = Number(val);
        else if (path === "decoration.blur.passes") root.blurPasses = Number(val);
        else if (path === "animations.enabled") root.animationsEnabled = !!val;
        else if (path === "input.kb_layout") root.kbLayout = String(val);
        else if (path === "input.follow_mouse") root.followMouse = Number(val);
        else if (path === "input.sensitivity") root.sensitivity = Number(val);
        else if (path === "input.repeat_rate") root.repeatRate = Number(val);
        else if (path === "input.repeat_delay") root.repeatDelay = Number(val);
        else if (path === "input.touchpad.natural_scroll") root.naturalScroll = !!val;
        else if (path === "input.touchpad.tap_to_click") root.tapToClick = !!val;
    }

    function currentHyprValue(path) {
        if (path === "general.gaps_in") return root.gapsIn;
        if (path === "general.gaps_out") return root.gapsOut;
        if (path === "general.border_size") return root.borderSize;
        if (path === "general.layout") return root.layout;
        if (path === "decoration.rounding") return root.rounding;
        if (path === "decoration.active_opacity") return root.activeOpacity;
        if (path === "decoration.inactive_opacity") return root.inactiveOpacity;
        if (path === "decoration.dim_inactive") return root.dimInactive;
        if (path === "decoration.dim_strength") return root.dimStrength;
        if (path === "decoration.blur.enabled") return root.blurEnabled;
        if (path === "decoration.blur.size") return root.blurSize;
        if (path === "decoration.blur.passes") return root.blurPasses;
        if (path === "animations.enabled") return root.animationsEnabled;
        if (path === "input.kb_layout") return root.kbLayout;
        if (path === "input.follow_mouse") return root.followMouse;
        if (path === "input.sensitivity") return root.sensitivity;
        if (path === "input.repeat_rate") return root.repeatRate;
        if (path === "input.repeat_delay") return root.repeatDelay;
        if (path === "input.touchpad.natural_scroll") return root.naturalScroll;
        if (path === "input.touchpad.tap_to_click") return root.tapToClick;
        return null;
    }

    function setHypr(path, val, label, skipHistory) {
        const oldVal = currentHyprValue(path);
        applyLocalProp(path, val);
        const next = Object.assign({}, root.overrides || ({}));
        next[path] = val;
        root.overrides = next;
        writeOverridesFile();

        const extraLua = (path === "general.layout") ? "; if hypr_floating_layout then hypr_floating_layout.sync_all() end" : "";
        const luaExpr = buildLuaConfigExpr(path, val) + extraLua;
        if (luaExpr.length > 0) {
            Quickshell.execDetached(["hyprctl", "eval", luaExpr]);
        }

        if (path === "general.gaps_out" || path === "general.border_size") {
            gapSyncTimer.restart();
        }
        if (!skipHistory) {
            recordChange(label || path, "hypr", path, oldVal, val);
        }
    }

    function setConfig(key, val, label, skipHistory) {
        const oldVal = Config[key];
        Config.set(key, val);
        if (!skipHistory) {
            recordChange(label || key, "config", key, oldVal, val);
        }
    }

    function undoOne(id) {
        const list = root.history.slice();
        for (let i = 0; i < list.length; i++) {
            const item = list[i];
            if (item.id === id) {
                list.splice(i, 1);
                root.history = list;
                if (item.domain === "hypr") {
                    setHypr(item.path, item.oldVal, item.label, true);
                } else if (item.domain === "config") {
                    setConfig(item.path, item.oldVal, item.label, true);
                }
                return;
            }
        }
    }

    function undoAll() {
        const list = root.history.slice();
        root.history = [];
        for (let i = 0; i < list.length; i++) {
            const item = list[i];
            if (item.domain === "hypr") {
                setHypr(item.path, item.oldVal, item.label, true);
            } else if (item.domain === "config") {
                setConfig(item.path, item.oldVal, item.label, true);
            }
        }
        Notify.status("Reverted all session changes");
    }

    function resetHyprOverrides() {
        root.overrides = ({});
        root.history = root.history.filter(x => x.domain !== "hypr");
        overridesFile.setText("-- Auto-managed by Quickshell System Settings (dshell).\n-- No active overrides.\n");
        Quickshell.execDetached(["hyprctl", "reload"]);
        reloadRefreshTimer.restart();
        Notify.status("Hyprland overrides cleared & reloaded");
    }

    Timer {
        id: gapSyncTimer
        interval: 120
        repeat: false
        onTriggered: Theme.refreshWindowGaps()
    }

    Timer {
        id: reloadRefreshTimer
        interval: 350
        repeat: false
        onTriggered: {
            root.refresh();
            Theme.refreshWindowGaps();
        }
    }

    function escapeLuaRegex(s) {
        return String(s || "").replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
    }

    function writeWindowRulesFile() {
        const rules = Array.isArray(Config.customWindowRules) ? Config.customWindowRules : [];
        const lines = [
            "-- Auto-managed by Quickshell System Settings (dshell).",
            "-- Custom per-app Hyprland window rules (hand-edited conf/windowrules.lua is untouched)."
        ];
        for (let i = 0; i < rules.length; i++) {
            const r = rules[i];
            if (!r || r.enabled === false) continue;
            const cls = String(r.matchClass || "").trim();
            const tit = String(r.matchTitle || "").trim();
            if (!cls && !tit) continue;
            const safeName = String(r.id || ("dshell-rule-" + (i + 1))).replace(/[^a-zA-Z0-9_-]/g, "-");
            lines.push("");
            lines.push("hl.window_rule({");
            lines.push("\tname = " + luaLiteral(safeName) + ",");
            lines.push("\tmatch = {");
            if (cls.length > 0) {
                const expr = (cls.charAt(0) === "^" || cls.indexOf(".*") !== -1) ? cls : ("^(" + escapeLuaRegex(cls) + ")$");
                lines.push("\t\tclass = " + luaLiteral(expr) + ",");
            }
            if (tit.length > 0) {
                const tExpr = (tit.charAt(0) === "^" || tit.indexOf(".*") !== -1) ? tit : (".*" + escapeLuaRegex(tit) + ".*");
                lines.push("\t\ttitle = " + luaLiteral(tExpr) + ",");
            }
            lines.push("\t},");
            if (r.floating) lines.push("\tfloat = true,");
            if (r.center) lines.push("\tcenter = true,");
            if (r.pin) lines.push("\tpin = true,");
            if (r.noBlur) lines.push("\tno_blur = true,");
            const ws = Number(r.workspace) || 0;
            if (ws >= 1 && ws <= 10) lines.push("\tworkspace = " + luaLiteral(String(ws)) + ",");
            const op = Number(r.opacity);
            if (!isNaN(op) && op >= 0.4 && op < 0.995) {
                const opStr = op.toFixed(2) + " " + Math.max(0.35, op - 0.05).toFixed(2);
                lines.push("\topacity = " + luaLiteral(opStr) + ",");
            }
            const rw = Math.round(Number(r.width) || 0);
            const rh = Math.round(Number(r.height) || 0);
            if (rw >= 120 && rh >= 120) {
                lines.push("\tsize = { " + rw + ", " + rh + " },");
            }
            lines.push("})");
        }
        windowRulesFile.setText(lines.join("\n") + "\n");
        Quickshell.execDetached(["hyprctl", "reload", "config-only"]);
    }

    function addWindowRule(rule) {
        const list = (Array.isArray(Config.customWindowRules) ? Config.customWindowRules : []).slice();
        const entry = Object.assign({
            id: "dshell-rule-" + Date.now(),
            enabled: true,
            matchClass: "",
            matchTitle: "",
            floating: false,
            center: false,
            pin: false,
            noBlur: false,
            workspace: 0,
            opacity: 1.0,
            width: 0,
            height: 0
        }, rule || ({}));
        list.unshift(entry);
        Config.set("customWindowRules", list);
        writeWindowRulesFile();
        Notify.status("Window rule added: " + (entry.matchClass || entry.matchTitle));
    }

    function toggleWindowRule(ruleId) {
        const list = (Array.isArray(Config.customWindowRules) ? Config.customWindowRules : []).slice();
        for (let i = 0; i < list.length; i++) {
            if (list[i] && list[i].id === ruleId) {
                list[i] = Object.assign({}, list[i], { enabled: list[i].enabled === false });
                break;
            }
        }
        Config.set("customWindowRules", list);
        writeWindowRulesFile();
    }

    function removeWindowRule(ruleId) {
        const list = (Array.isArray(Config.customWindowRules) ? Config.customWindowRules : []).filter(r => r && r.id !== ruleId);
        Config.set("customWindowRules", list);
        writeWindowRulesFile();
        Notify.status("Window rule removed");
    }

    FileView {
        id: overridesFile
        path: root.overridesPath
        watchChanges: false
        printErrors: false
        onLoaded: {
            const disk = root.parseOverridesLua(text());
            root.overrides = Object.assign({}, disk, root.overrides || ({}));
            root._overridesLoaded = true;
        }
        onLoadFailed: {
            root._overridesLoaded = true;
        }
    }

    FileView {
        id: windowRulesFile
        path: root.windowRulesPath
        watchChanges: false
        printErrors: false
    }

    Process {
        id: readProc
        command: [
            "python3", "-c",
            "import json, subprocess\n" +
            "opts = [\n" +
            "  'general:gaps_in','general:gaps_out','general:border_size','general:layout',\n" +
            "  'decoration:rounding','decoration:active_opacity','decoration:inactive_opacity',\n" +
            "  'decoration:dim_inactive','decoration:dim_strength',\n" +
            "  'decoration:blur:enabled','decoration:blur:size','decoration:blur:passes',\n" +
            "  'animations:enabled',\n" +
            "  'input:kb_layout','input:follow_mouse','input:sensitivity','input:repeat_rate','input:repeat_delay',\n" +
            "  'input:touchpad:natural_scroll','input:touchpad:tap-to-click'\n" +
            "]\n" +
            "out = {}\n" +
            "for o in opts:\n" +
            "  try:\n" +
            "    raw = subprocess.check_output(['hyprctl','getoption',o,'-j'], stderr=subprocess.DEVNULL, text=True)\n" +
            "    d = json.loads(raw)\n" +
            "    if 'css' in d: out[o] = int(str(d['css']).replace(',', ' ').split()[0])\n" +
            "    elif 'custom' in d: out[o] = int(str(d['custom']).replace(',', ' ').split()[0])\n" +
            "    elif 'float' in d: out[o] = float(d['float'])\n" +
            "    elif 'int' in d: out[o] = int(d['int'])\n" +
            "    elif 'str' in d: out[o] = str(d['str'])\n" +
            "  except Exception: pass\n" +
            "print(json.dumps(out))\n"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(String(text || "{}"));
                    if (d["general:gaps_in"] !== undefined) root.gapsIn = Number(d["general:gaps_in"]);
                    if (d["general:gaps_out"] !== undefined) root.gapsOut = Number(d["general:gaps_out"]);
                    if (d["general:border_size"] !== undefined) root.borderSize = Number(d["general:border_size"]);
                    if (d["general:layout"] !== undefined) root.layout = String(d["general:layout"]);
                    if (d["decoration:rounding"] !== undefined) root.rounding = Number(d["decoration:rounding"]);
                    if (d["decoration:active_opacity"] !== undefined) root.activeOpacity = Number(d["decoration:active_opacity"]);
                    if (d["decoration:inactive_opacity"] !== undefined) root.inactiveOpacity = Number(d["decoration:inactive_opacity"]);
                    if (d["decoration:dim_inactive"] !== undefined) root.dimInactive = !!d["decoration:dim_inactive"];
                    if (d["decoration:dim_strength"] !== undefined) root.dimStrength = Number(d["decoration:dim_strength"]);
                    if (d["decoration:blur:enabled"] !== undefined) root.blurEnabled = !!d["decoration:blur:enabled"];
                    if (d["decoration:blur:size"] !== undefined) root.blurSize = Number(d["decoration:blur:size"]);
                    if (d["decoration:blur:passes"] !== undefined) root.blurPasses = Number(d["decoration:blur:passes"]);
                    if (d["animations:enabled"] !== undefined) root.animationsEnabled = !!d["animations:enabled"];
                    if (d["input:kb_layout"] !== undefined) root.kbLayout = String(d["input:kb_layout"]);
                    if (d["input:follow_mouse"] !== undefined) root.followMouse = Number(d["input:follow_mouse"]);
                    if (d["input:sensitivity"] !== undefined) root.sensitivity = Number(d["input:sensitivity"]);
                    if (d["input:repeat_rate"] !== undefined) root.repeatRate = Number(d["input:repeat_rate"]);
                    if (d["input:repeat_delay"] !== undefined) root.repeatDelay = Number(d["input:repeat_delay"]);
                    if (d["input:touchpad:natural_scroll"] !== undefined) root.naturalScroll = !!d["input:touchpad:natural_scroll"];
                    if (d["input:touchpad:tap-to-click"] !== undefined) root.tapToClick = !!d["input:touchpad:tap-to-click"];
                    root.loaded = true;
                } catch (e) {}
            }
        }
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event && String(event.name || "") === "configreloaded") {
                root._stale = true;
                if (root._active) {
                    root.refreshAll();
                }
            }
        }
    }
}
