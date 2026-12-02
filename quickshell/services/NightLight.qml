pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import ".."

// Native blue-light filter: uses hyprsunset if installed, otherwise applies
// Hyprland's built-in GLSL screen_shader with zero external dependencies.
Singleton {
    id: root

    readonly property bool enabled: Config.nightLightEnabled
    readonly property string temp: Config.nightLightTemp

    function parseKelvin(t) {
        const m = String(t || "").trim().match(/^(\d{4})k?$/i);
        if (!m) return 3400;
        const n = parseInt(m[1], 10);
        if (isNaN(n)) return 3400;
        return Math.max(2000, Math.min(6500, n));
    }

    function escapeLua(s) {
        return String(s || "")
            .replace(/\\/g, "\\\\")
            .replace(/'/g, "\\'")
            .replace(/"/g, '\\"')
            .replace(/\r/g, "\\r")
            .replace(/\n/g, "\\n");
    }

    function shaderPathFor(t) {
        const k = parseKelvin(t);
        if (k >= 3800) return Quickshell.shellPath("scripts/nightlight-4200k.glsl");
        if (k <= 3000) return Quickshell.shellPath("scripts/nightlight-2700k.glsl");
        return Quickshell.shellPath("scripts/nightlight-3400k.glsl");
    }

    function apply() {
        const kelvin = String(root.parseKelvin(root.temp));
        const shader = root.shaderPathFor(root.temp);
        const clearShaderLua = "hl.config({ decoration = { screen_shader = '' } })";
        const setShaderLua = "hl.config({ decoration = { screen_shader = '" + escapeLua(shader) + "' } })";

        if (root.enabled) {
            const script =
                "if command -v hyprsunset >/dev/null 2>&1; then " +
                "  pkill -x hyprsunset 2>/dev/null || true; " +
                "  for i in 1 2 3 4 5 6; do pgrep -x hyprsunset >/dev/null 2>&1 || break; sleep 0.05; done; " +
                "  hyprctl eval \"$2\" >/dev/null 2>&1 || true; " +
                "  exec hyprsunset -t \"$1\" >/dev/null 2>&1; " +
                "else " +
                "  hyprctl eval \"$3\" >/dev/null 2>&1 || true; " +
                "fi";
            Quickshell.execDetached(["sh", "-c", script, "_", kelvin, clearShaderLua, setShaderLua]);
        } else {
            const script =
                "pkill -x hyprsunset 2>/dev/null || true; " +
                "hyprctl eval \"$1\" >/dev/null 2>&1 || true";
            Quickshell.execDetached(["sh", "-c", script, "_", clearShaderLua]);
        }
    }

    function toggle() {
        Config.set("nightLightEnabled", !Config.nightLightEnabled);
    }

    function setEnabled(on) {
        Config.set("nightLightEnabled", !!on);
    }

    function setTemp(t) {
        const m = String(t || "").trim().match(/^(\d{4})k?$/i);
        if (!m) return;
        const k = parseInt(m[1], 10);
        if (isNaN(k) || k < 2000 || k > 6500) return;
        Config.set("nightLightTemp", String(k) + "K");
    }

    Connections {
        target: Config
        function onNightLightEnabledChanged() { if (Config.isLoaded) root.apply(); }
        function onNightLightTempChanged() { if (Config.isLoaded && Config.nightLightEnabled) root.apply(); }
        function onIsLoadedChanged() { if (Config.isLoaded && Config.nightLightEnabled) root.apply(); }
    }
}
