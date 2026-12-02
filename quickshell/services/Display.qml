pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

// Single source of truth for Hyprland monitor topology, presets (extend/mirror/external/internal),
// scale/mode/transform controls, and optional external monitor brightness via ddcutil.
Singleton {
    id: root

    readonly property string savedLayoutPath: Quickshell.env("HOME") + "/.config/hypr/conf/dshell-monitors.lua"
    property var monitors: []          // Parsed from `hyprctl monitors all -j`
    property bool busy: false
    property bool ddcAvailable: false
    property var ddcMap: ({})          // monitorName -> { bus, percent }
    property string activePreset: ""   // "extend" | "mirror" | "external" | "internal" | ""
    property string activePlacement: "right" // "left" | "right" | "above" | "below"

    readonly property int count: monitors.length
    readonly property int enabledCount: {
        let n = 0;
        for (let i = 0; i < monitors.length; i++) if (!monitors[i].disabled) n++;
        return n;
    }

    readonly property var internalMonitor: {
        for (let i = 0; i < monitors.length; i++) {
            const name = String(monitors[i].name || "");
            if (name.indexOf("eDP") === 0 || name.indexOf("LVDS") === 0 || name.indexOf("DSI") === 0)
                return monitors[i];
        }
        return monitors.length > 0 ? monitors[0] : null;
    }

    readonly property var externalMonitor: {
        const intr = internalMonitor;
        for (let i = 0; i < monitors.length; i++) {
            if (!intr || monitors[i].name !== intr.name) return monitors[i];
        }
        return null;
    }

    readonly property string primarySummary: {
        if (monitors.length === 0) return "Displays";
        if (monitors.length > 1) {
            if (activePreset === "mirror") return "Mirroring (" + monitors.length + ")";
            if (activePreset === "external") return "External only";
            if (activePreset === "internal") return "Built-in only";
            return enabledCount + " displays";
        }
        const m = monitors[0];
        const sc = Number(m.scale || 1).toFixed(2).replace(/\.?0+$/, "");
        return m.width + "×" + m.height + " · " + sc + "×";
    }

    function isInternal(mon) {
        if (!mon) return false;
        const name = String(mon.name || "");
        return name.indexOf("eDP") === 0 || name.indexOf("LVDS") === 0 || name.indexOf("DSI") === 0;
    }

    function formatMode(m) {
        if (!m) return "";
        const hz = Math.round(Number(m.refreshRate || 60));
        return m.width + "×" + m.height + "@" + hz + "Hz";
    }

    function refresh() {
        if (!monProc.running) monProc.running = true;
    }

    function refreshDdc() {
        // Only probe ddcutil if external monitors exist and not already scanning
        if (!externalMonitor || ddcProbeProc.running) return;
        ddcProbeProc.running = true;
    }

    function detectPreset(list) {
        if (!Array.isArray(list) || list.length < 2) {
            root.activePreset = "";
            return;
        }
        const intr = root.internalMonitor;
        const ext = root.externalMonitor;
        if (!intr || !ext) {
            root.activePreset = "";
            return;
        }
        if (ext.mirrorOf && ext.mirrorOf !== "none") {
            root.activePreset = "mirror";
        } else if (intr.disabled && !ext.disabled) {
            root.activePreset = "external";
        } else if (!intr.disabled && ext.disabled) {
            root.activePreset = "internal";
        } else {
            root.activePreset = "extend";
            if (ext.x < intr.x) root.activePlacement = "left";
            else if (ext.y < intr.y) root.activePlacement = "above";
            else if (ext.y > intr.y) root.activePlacement = "below";
            else root.activePlacement = "right";
        }
    }

    function parseMonitors(raw) {
        try {
            const arr = JSON.parse(raw);
            if (!Array.isArray(arr)) return;
            const cleaned = [];
            for (let i = 0; i < arr.length; i++) {
                const m = arr[i];
                if (!m || !m.name) continue;
                const modes = Array.isArray(m.availableModes) ? m.availableModes : [];
                // Deduplicate and keep top crisp resolutions
                const uniqModes = [];
                const seen = ({});
                for (let j = 0; j < modes.length; j++) {
                    const s = String(modes[j]);
                    if (!seen[s]) {
                        seen[s] = true;
                        uniqModes.push(s);
                    }
                }
                cleaned.push({
                    id: m.id,
                    name: String(m.name),
                    description: String(m.description || m.model || m.name),
                    make: String(m.make || ""),
                    model: String(m.model || ""),
                    width: Number(m.width) || 1920,
                    height: Number(m.height) || 1080,
                    refreshRate: Number(m.refreshRate) || 60,
                    x: Number(m.x) || 0,
                    y: Number(m.y) || 0,
                    scale: Number(m.scale) || 1.0,
                    transform: Number(m.transform) || 0,
                    disabled: !!m.disabled,
                    focused: !!m.focused,
                    mirrorOf: String(m.mirrorOf || "none"),
                    vrr: typeof m.vrr === "number" ? m.vrr : (m.vrr ? 1 : 0),
                    availableModes: uniqModes
                });
            }
            root.monitors = cleaned;
            root.detectPreset(cleaned);
        } catch (e) {}
    }

    function escapeLua(s) {
        return String(s || "")
            .replace(/\\/g, "\\\\")
            .replace(/'/g, "\\'")
            .replace(/"/g, '\\"')
            .replace(/\r/g, "\\r")
            .replace(/\n/g, "\\n");
    }

    function runHyprEval(luaExpr) {
        if (!luaExpr || String(luaExpr).length === 0) return;
        root.busy = true;
        applyProc.command = ["hyprctl", "eval", String(luaExpr)];
        applyProc.running = true;
    }

    function applyMonitor(mon, opts) {
        if (!mon || !mon.name) return;
        const o = opts || ({});
        const name = escapeLua(mon.name);
        if (o.disabled === true) {
            if (root.enabledCount <= 1 && !mon.disabled) return; // Never disable last active display
            runHyprEval("hl.monitor({ output = '" + name + "', disabled = true })");
            return;
        }
        const mode = o.mode ? String(o.mode).replace(/Hz$/i, "")
                            : (mon.width + "x" + mon.height + "@" + Math.round(mon.refreshRate));
        const scale = o.scale !== undefined ? Number(o.scale) : Number(mon.scale || 1);
        const transform = o.transform !== undefined ? Number(o.transform) : Number(mon.transform || 0);
        const pos = o.position !== undefined
            ? String(o.position)
            : (mon.disabled ? "auto" : (Math.round(Number(mon.x) || 0) + "x" + Math.round(Number(mon.y) || 0)));
        const vrrPart = (o.vrr !== undefined && o.vrr !== null)
            ? (", vrr = " + Math.max(0, Math.min(2, Math.round(Number(o.vrr) || 0))))
            : "";
        const luaExpr = "hl.monitor({ output = '" + name + "', mode = '" + escapeLua(mode)
            + "', position = '" + escapeLua(pos) + "', scale = " + scale + ", transform = " + transform + vrrPart + " })";
        runHyprEval(luaExpr);
    }

    function setVrr(name, mode) {
        const m = Math.max(0, Math.min(2, Math.round(Number(mode) || 0)));
        const n = String(name || "").trim();
        if (n.length > 0) {
            for (let i = 0; i < root.monitors.length; i++) {
                if (root.monitors[i] && root.monitors[i].name === n) {
                    applyMonitor(root.monitors[i], { vrr: m });
                    return;
                }
            }
            runHyprEval("hl.monitor({ output = '" + escapeLua(n) + "', vrr = " + m + " })");
            return;
        }
        runHyprEval("hl.config({ misc = { vrr = " + m + " } })");
    }

    function setPreset(preset) {
        const intr = root.internalMonitor;
        const ext = root.externalMonitor;
        if (!intr || !ext) return;
        const iName = escapeLua(intr.name);
        const eName = escapeLua(ext.name);
        const iScale = intr.scale > 0 ? intr.scale : 1.2;
        const eScale = ext.scale > 0 ? ext.scale : 1.0;

        let lua = "";
        if (preset === "mirror") {
            lua =
                "hl.monitor({ output = '" + iName + "', mode = 'preferred', position = 'auto', scale = " + iScale + " }); " +
                "hl.monitor({ output = '" + eName + "', mode = 'preferred', position = 'auto', scale = " + eScale + ", mirror = '" + iName + "' })";
        } else if (preset === "external") {
            lua =
                "hl.monitor({ output = '" + eName + "', mode = 'preferred', position = 'auto', scale = " + eScale + " }); " +
                "hl.monitor({ output = '" + iName + "', disabled = true })";
        } else if (preset === "internal") {
            lua =
                "hl.monitor({ output = '" + iName + "', mode = 'preferred', position = 'auto', scale = " + iScale + " }); " +
                "hl.monitor({ output = '" + eName + "', disabled = true })";
        } else {
            // extend
            lua =
                "hl.monitor({ output = '" + iName + "', mode = 'preferred', position = 'auto', scale = " + iScale + " }); " +
                "hl.monitor({ output = '" + eName + "', mode = 'preferred', position = 'auto', scale = " + eScale + " })";
        }
        runHyprEval(lua);
    }

    function setRelativePlacement(side) {
        const intr = root.internalMonitor;
        const ext = root.externalMonitor;
        if (!intr || !ext) return;
        const iName = escapeLua(intr.name);
        const eName = escapeLua(ext.name);
        const iScale = intr.scale > 0 ? intr.scale : 1.2;
        const eScale = ext.scale > 0 ? ext.scale : 1.0;
        const iW = Math.round(intr.width / iScale);
        const iH = Math.round(intr.height / iScale);
        const eW = Math.round(ext.width / eScale);
        const eH = Math.round(ext.height / eScale);

        let iPos = "0x0";
        let ePos = iW + "x0";
        if (side === "left") {
            iPos = eW + "x0";
            ePos = "0x0";
        } else if (side === "above") {
            iPos = "0x" + eH;
            ePos = "0x0";
        } else if (side === "below") {
            iPos = "0x0";
            ePos = "0x" + iH;
        }
        root.activePlacement = side;
        const lua =
            "hl.monitor({ output = '" + iName + "', mode = 'preferred', position = '" + iPos + "', scale = " + iScale + " }); " +
            "hl.monitor({ output = '" + eName + "', mode = 'preferred', position = '" + ePos + "', scale = " + eScale + " })";
        runHyprEval(lua);
    }

    function saveLayout() {
        if (!Array.isArray(root.monitors) || root.monitors.length === 0) return;
        const lines = [
            "-- Auto-managed by Quickshell Display Manager (dshell).",
            "-- Saved monitor topology; conf/devices.lua is never modified."
        ];
        for (let i = 0; i < root.monitors.length; i++) {
            const m = root.monitors[i];
            const name = escapeLua(m.name);
            if (m.disabled) {
                lines.push("hl.monitor({ output = '" + name + "', disabled = true })");
            } else {
                const mode = m.width + "x" + m.height + "@" + Math.round(m.refreshRate);
                const pos = Math.round(m.x) + "x" + Math.round(m.y);
                const scale = Number(m.scale || 1).toFixed(2).replace(/\.?0+$/, "");
                let extra = "";
                if (m.transform) extra += ", transform = " + Number(m.transform);
                if (m.vrr) extra += ", vrr = " + (typeof m.vrr === "number" ? m.vrr : 1);
                if (m.mirrorOf && m.mirrorOf !== "none") extra += ", mirror = '" + escapeLua(m.mirrorOf) + "'";
                lines.push("hl.monitor({ output = '" + name + "', mode = '" + mode + "', position = '" + pos + "', scale = " + scale + extra + " })");
            }
        }
        savedLayoutFile.setText(lines.join("\n") + "\n");
        Notify.status("Monitor layout saved to conf/dshell-monitors.lua");
    }

    function resetSavedLayout() {
        savedLayoutFile.setText("-- Auto-managed by Quickshell Display Manager (dshell).\n-- No saved layout overrides.\n");
        Quickshell.execDetached(["hyprctl", "reload"]);
        refreshTimer.restart();
        Notify.status("Saved monitor layout cleared");
    }

    FileView {
        id: savedLayoutFile
        path: root.savedLayoutPath
        watchChanges: false
        printErrors: false
    }

    property var _ddcPending: ({})

    function _flushDdcQueue() {
        if (ddcSetProc.running) return;
        const keys = Object.keys(root._ddcPending || ({}));
        if (keys.length === 0) return;
        const bus = keys[0];
        const p = root._ddcPending[bus];
        const next = Object.assign({}, root._ddcPending);
        delete next[bus];
        root._ddcPending = next;
        ddcSetProc.command = ["ddcutil", "--bus", String(bus), "--noverify", "setvcp", "10", String(p)];
        ddcSetProc.running = true;
    }

    function setExternalBrightness(bus, percent) {
        const b = String(bus || "").trim();
        if (!b || !ddcAvailable) return;
        const p = Math.max(0, Math.min(100, Math.round(percent)));
        // Optimistically update local map
        const next = Object.assign({}, root.ddcMap);
        for (const k in next) {
            if (next[k] && String(next[k].bus) === b) {
                next[k] = { bus: next[k].bus, percent: p };
            }
        }
        root.ddcMap = next;
        const q = Object.assign({}, root._ddcPending || ({}));
        q[b] = p;
        root._ddcPending = q;
        ddcDebounceTimer.restart();
    }

    Timer {
        id: ddcDebounceTimer
        interval: 150
        repeat: false
        onTriggered: root._flushDdcQueue()
    }

    Process {
        id: ddcSetProc
        onExited: root._flushDdcQueue()
    }

    Timer {
        id: refreshTimer
        interval: 280
        repeat: false
        onTriggered: root.refresh()
    }

    Process {
        id: monProc
        command: ["hyprctl", "monitors", "all", "-j"]
        stdout: StdioCollector {
            onStreamFinished: root.parseMonitors(text)
        }
    }

    Process {
        id: applyProc
        onExited: {
            root.busy = false;
            refreshTimer.restart();
        }
    }

    // Optional external monitor DDC/CI brightness detection (runs only when external displays exist)
    Process {
        id: ddcProbeProc
        command: [
            "sh", "-c",
            "if ! command -v ddcutil >/dev/null 2>&1; then echo '__NO_DDC__'; exit 0; fi; " +
            "ddcutil detect --brief 2>/dev/null | awk '/I2C bus:/{bus=$NF; sub(\"/dev/i2c-\",\"\",bus)} /DRM connector:/{conn=$NF; sub(/^card[0-9]+-/,\"\",conn); if(bus!=\"\" && conn!=\"\") print conn \"|\" bus; bus=\"\"; conn=\"\"}' | while IFS='|' read -r conn bus; do " +
            "  val=$(ddcutil --bus \"$bus\" --brief getvcp 10 2>/dev/null | awk '{print $4}'); " +
            "  echo \"$conn|$bus|${val:-50}\"; " +
            "done"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const t = String(text || "").trim();
                if (t === "__NO_DDC__") {
                    root.ddcAvailable = false;
                    root.ddcMap = ({});
                    return;
                }
                root.ddcAvailable = true;
                const map = ({});
                const lines = t.split("\n");
                for (let i = 0; i < lines.length; i++) {
                    const parts = lines[i].split("|");
                    if (parts.length >= 3) {
                        const pct = parseInt(parts[2]);
                        map[parts[0].trim()] = {
                            bus: parts[1].trim(),
                            percent: isNaN(pct) ? 50 : Math.max(0, Math.min(100, pct))
                        };
                    }
                }
                root.ddcMap = map;
            }
        }
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            const name = event ? String(event.name || "") : "";
            if (name === "monitoradded" || name === "monitorremoved"
                    || name === "monitoraddedv2" || name === "monitorremovedv2"
                    || name === "configreloaded") {
                refreshTimer.restart();
            }
        }
    }

    Component.onCompleted: root.refresh()
}
