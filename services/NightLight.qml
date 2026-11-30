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

    function shaderPathFor(t) {
        if (t === "4200K") return Quickshell.shellPath("scripts/nightlight-4200k.glsl");
        if (t === "2700K") return Quickshell.shellPath("scripts/nightlight-2700k.glsl");
        return Quickshell.shellPath("scripts/nightlight-3400k.glsl");
    }

    function apply() {
        const shader = root.shaderPathFor(root.temp);
        const kelvin = root.temp === "4200K" ? "4200" : (root.temp === "2700K" ? "2700" : "3400");
        if (root.enabled) {
            const cmd =
                "if command -v hyprsunset >/dev/null 2>&1; then " +
                "  pkill -x hyprsunset 2>/dev/null || true; " +
                "  hyprctl eval \"hl.config({ decoration = { screen_shader = '' } })\" >/dev/null 2>&1 || true; " +
                "  nohup hyprsunset -t " + kelvin + " >/dev/null 2>&1 & " +
                "else " +
                "  hyprctl eval \"hl.config({ decoration = { screen_shader = '" + shader + "' } })\" >/dev/null 2>&1 || true; " +
                "fi";
            Quickshell.execDetached(["sh", "-c", cmd]);
        } else {
            const cmd =
                "pkill -x hyprsunset 2>/dev/null || true; " +
                "hyprctl eval \"hl.config({ decoration = { screen_shader = '' } })\" >/dev/null 2>&1 || true";
            Quickshell.execDetached(["sh", "-c", cmd]);
        }
    }

    function toggle() {
        Config.set("nightLightEnabled", !Config.nightLightEnabled);
    }

    function setEnabled(on) {
        Config.set("nightLightEnabled", !!on);
    }

    function setTemp(t) {
        if (t !== "4200K" && t !== "3400K" && t !== "2700K") return;
        Config.set("nightLightTemp", t);
    }

    Connections {
        target: Config
        function onNightLightEnabledChanged() { if (Config.isLoaded) root.apply(); }
        function onNightLightTempChanged() { if (Config.isLoaded && Config.nightLightEnabled) root.apply(); }
        function onIsLoadedChanged() { if (Config.isLoaded && Config.nightLightEnabled) root.apply(); }
    }
}
