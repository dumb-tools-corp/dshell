pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.UPower
import Quickshell.Io
import ".."

// Single source of truth for the battery bar module, popup, monitor, and desktop widget.
Singleton {
    id: root

    // First real battery (UPowerDeviceType 2 = Battery); fall back to the composite display device.
    readonly property var dev: {
        const list = UPower.devices ? UPower.devices.values : null;
        if (list) {
            for (let i = 0; i < list.length; i++) {
                const b = list[i];
                if (b && b.type === 2 && b.isPresent) return b;
            }
        }
        const dd = UPower.displayDevice;
        return (dd && dd.isPresent) ? dd : null;
    }

    readonly property bool hasBattery: dev !== null

    // UPowerDevice.percentage is documented as energy / energyCapacity, i.e. a 0..1 ratio.
    // Derive percentage from energy/capacity and fall back to normalised raw value.
    readonly property real percent: {
        if (!dev) return 0;
        let p;
        if (dev.energyCapacity > 0 && dev.energy > 0) {
            p = dev.energy / dev.energyCapacity * 100;
        } else {
            p = dev.percentage;
            if (p <= 1.0) p = p * 100;
        }
        return Math.max(0, Math.min(100, p));
    }
    readonly property int percentage: Math.round(percent)

    // UPowerDeviceState: 1 charging, 2 discharging, 3 empty, 4 fully charged, 5 pending charge, 6 pending discharge
    readonly property int state: dev ? dev.state : 0
    readonly property bool charging: state === 1
    readonly property bool full: state === 4
    readonly property bool plugged: hasBattery && (state === 1 || state === 4 || state === 5 || !UPower.onBattery)

    // Hardware & history telemetry (populated by scripts/battery_history.py)
    property real energyFullWh: dev && dev.energyCapacity > 0 ? dev.energyCapacity : 0.0
    property real energyDesignWh: 0.0
    property int healthPercent: 100
    property int cycleCount: 0
    property real sysfsWatts: 0.0
    property var historyBars: []
    property int screenOnSeconds: 0
    property int usedPercent: 0
    property bool detailsLoaded: false

    // Charge-limit (80% saver) + one-shot top-up state
    property bool healthModeSupported: false
    property bool healthModeEnabled: false
    property bool healthModeWritable: false
    property bool limitBusy: false
    property int chargeLimitPercent: 80
    property bool topUpOnce: false
    property bool _pendingRestoreAfterUnlock: false

    // Centralized power-profiles-daemon state (shared across BatteryPanel, SettingsPopup, BatteryWidget)
    property string powerProfile: "balanced"
    property bool powerProfileLoaded: false
    property string _queuedPowerProfile: ""

    readonly property string powerProfileLabel: {
        if (powerProfile === "performance") return "Performance";
        if (powerProfile === "power-saver") return "Power Saver";
        return "Balanced";
    }

    readonly property string powerProfileGlyph: {
        if (powerProfile === "performance") return "󰓅";
        if (powerProfile === "power-saver") return "󰌪";
        return "󰾅";
    }

    function refreshPowerProfile() {
        if (!getProfileProc.running) getProfileProc.running = true;
    }

    function setPowerProfile(profile) {
        const p = String(profile || "").trim();
        if (!p) return;
        root.powerProfile = p;
        root.powerProfileLoaded = true;
        if (setProfileProc.running) {
            root._queuedPowerProfile = p;
            return;
        }
        root._queuedPowerProfile = "";
        setProfileProc.command = ["powerprofilesctl", "set", p];
        setProfileProc.running = true;
    }

    // Live power rate in watts (prefer UPower live reading, fallback to sysfs)
    readonly property real powerWatts: {
        const up = dev ? Math.abs(dev.changeRate) : 0.0;
        return up > 0.05 ? up : sysfsWatts;
    }

    readonly property bool chargeLimitedActive: plugged && !charging && healthModeEnabled && !topUpOnce && percentage >= 78 && percentage <= 83

    readonly property var chargingIcons: ["󰢜", "󰂆", "󰂇", "󰂈", "󰢝", "󰂉", "󰢞", "󰂊", "󰂋", "󰂅"]
    readonly property var dischargingIcons: ["󰁺", "󰁻", "󰁼", "󰁽", "󰁾", "󰁿", "󰂀", "󰂁", "󰂂", "󰁹"]

    // Same plug glyph as the Waybar battery module when on AC
    readonly property string plugIcon: ""

    readonly property string icon: {
        if (!hasBattery) return "󰚥";
        const idx = Math.max(0, Math.min(9, Math.round(percent / 10) - 1));
        if (plugged) return plugIcon;
        return dischargingIcons[idx];
    }

    readonly property string popupIcon: {
        if (!hasBattery) return "󰚥";
        const idx = Math.max(0, Math.min(9, Math.round(percent / 10) - 1));
        if (charging) return chargingIcons[idx];
        if (plugged) return "󰂄";
        return dischargingIcons[idx];
    }

    readonly property color color: {
        if (!hasBattery || plugged) return Theme.foreground;
        if (percent <= 20) return Theme.error;
        if (percent <= 40) return Theme.warning;
        return Theme.foreground;
    }

    readonly property color barColor: {
        if (charging) return Theme.primary;
        if (plugged) return Theme.success;
        if (percent <= 20) return Theme.error;
        if (percent <= 40) return Theme.warning;
        return Theme.primary;
    }

    readonly property string statusText: {
        if (!hasBattery) return "No battery";
        if (charging) return "Charging";
        if (full) return "Fully charged";
        if (chargeLimitedActive) return "Charge limited (80%)";
        if (plugged) return "Plugged in";
        return "On battery";
    }

    readonly property string statusSubtitle: {
        if (!hasBattery) return "AC POWER";
        if (topUpOnce && charging) return "TOPPING UP TO 100%";
        if (charging && powerWatts >= 25.0) return "PUMPING POWER";
        if (charging) return "CHARGING";
        if (full) return "FULLY CHARGED";
        if (chargeLimitedActive) return "LIMITED TO " + chargeLimitPercent + "%";
        if (plugged) return "ON AC POWER";
        if (percent <= 15) return "LOW BATTERY";
        return "ON BATTERY";
    }

    function formatDuration(seconds) {
        if (!seconds || seconds <= 0) return "0m";
        const hrs = Math.floor(seconds / 3600);
        const mins = Math.floor((seconds % 3600) / 60);
        if (hrs > 0 && mins > 0) return hrs + "h " + mins + "m";
        if (hrs > 0) return hrs + "h";
        return mins + "m";
    }

    function refreshDetails() {
        if (!detailsProc.running) detailsProc.running = true;
    }

    property string _pendingLimitAction: ""
    property bool _prevTopUpOnce: false

    function _persistTopUpOnce(v) {
        root.topUpOnce = !!v;
        RuntimeState.set("battery_top_up_once", root.topUpOnce ? true : null, true);
    }

    function _syncTopUpFromRuntime() {
        if (!RuntimeState.isLoaded) return;
        const saved = !!RuntimeState.get("battery_top_up_once", false);
        if (saved && root.healthModeEnabled) {
            // Hardware limit is already back on; clear stale top-up flag
            root._persistTopUpOnce(false);
        } else {
            root.topUpOnce = saved;
        }
    }

    function setHealthMode(enabled) {
        if (!healthModeSupported || limitBusy) return;
        const target = !!enabled;
        root._prevTopUpOnce = root.topUpOnce;
        // Mutually exclusive: enabling or disabling 80% limit always clears one-shot top-up
        if (root.topUpOnce) root._persistTopUpOnce(false);
        root._pendingRestoreAfterUnlock = false;
        root.limitBusy = true;
        root._pendingLimitAction = target ? "on" : "off";
        limitProc.command = ["/bin/bash", Quickshell.shellPath("scripts/battery_limit.sh"), target ? "on" : "off"];
        limitProc.running = true;
    }

    function setTopUpOnce(enabled) {
        if (!healthModeSupported || limitBusy) return;
        const target = !!enabled;
        root._prevTopUpOnce = root.topUpOnce;
        root._pendingRestoreAfterUnlock = false;
        if (target) {
            // Mutually exclusive: disable 80% hardware limit and enable one-shot 100% top-up
            root._persistTopUpOnce(true);
            root.healthModeEnabled = false;
            root.limitBusy = true;
            root._pendingLimitAction = "topup-on";
            limitProc.command = ["/bin/bash", Quickshell.shellPath("scripts/battery_limit.sh"), "off"];
            limitProc.running = true;
        } else {
            // Cancel one-shot top-up and restore the 80% hardware limit
            root._persistTopUpOnce(false);
            root.limitBusy = true;
            root._pendingLimitAction = "topup-off";
            limitProc.command = ["/bin/bash", Quickshell.shellPath("scripts/battery_limit.sh"), "on"];
            limitProc.running = true;
        }
    }

    function completeTopUpOnce() {
        if (!root.topUpOnce) return;
        if (ShellState.screenLocked && !root.healthModeWritable) {
            // Avoid spawning an unreachable pkexec prompt behind LockScreen; defer until unlock
            root._pendingRestoreAfterUnlock = true;
            return;
        }
        root._pendingRestoreAfterUnlock = false;
        root._prevTopUpOnce = true;
        root._persistTopUpOnce(false);
        if (root.healthModeSupported && !root.limitBusy) {
            root.limitBusy = true;
            root._pendingLimitAction = "topup-done";
            limitProc.command = ["/bin/bash", Quickshell.shellPath("scripts/battery_limit.sh"), "on"];
            limitProc.running = true;
        }
    }

    Process {
        id: detailsProc
        command: ["python3", Quickshell.shellPath("scripts/battery_history.py")]
        stdout: StdioCollector {
            onStreamFinished: {
                const raw = text.trim();
                if (!raw) return;
                try {
                    const data = JSON.parse(raw);
                    if (data.sysfs) {
                        if (data.sysfs.energyFullWh > 0) root.energyFullWh = data.sysfs.energyFullWh;
                        if (data.sysfs.energyDesignWh > 0) root.energyDesignWh = data.sysfs.energyDesignWh;
                        if (data.sysfs.healthPercent > 0) root.healthPercent = data.sysfs.healthPercent;
                        root.cycleCount = data.sysfs.cycleCount || 0;
                        root.sysfsWatts = data.sysfs.powerWatts || 0.0;
                    }
                    if (data.limit) {
                        root.healthModeSupported = !!data.limit.supported;
                        root.healthModeEnabled = !!data.limit.enabled;
                        root.healthModeWritable = !!data.limit.writable;
                        if (data.limit.limit > 0) root.chargeLimitPercent = data.limit.limit;
                        if (root.healthModeEnabled && root.topUpOnce) {
                            root._persistTopUpOnce(false);
                        }
                    }
                    if (Array.isArray(data.history)) root.historyBars = data.history;
                    root.screenOnSeconds = data.screenOnSeconds || 0;
                    root.usedPercent = data.usedPercent || 0;
                    root.detailsLoaded = true;
                } catch (e) {
                    console.warn("Battery: failed to parse battery_history.py output:", e);
                }
            }
        }
    }

    Process {
        id: limitProc
        stdout: StdioCollector {
            onStreamFinished: {
                const v = text.trim();
                if (v === "1") root.healthModeEnabled = true;
                else if (v === "0") root.healthModeEnabled = false;
            }
        }
        onExited: (exitCode) => {
            root.limitBusy = false;
            const act = root._pendingLimitAction;
            root._pendingLimitAction = "";
            if (exitCode !== 0) {
                root._persistTopUpOnce(root._prevTopUpOnce);
                Notify.status("Battery charge limit change cancelled");
            } else {
                if (act === "on") Notify.status("Battery charge limit set to 80%");
                else if (act === "off") Notify.status("Battery charge limit disabled (100%)");
                else if (act === "topup-on") Notify.status("Topping up to 100% once");
                else if (act === "topup-off") Notify.status("80% charge limit restored");
                else if (act === "topup-done") Notify.status("Top-up complete — 80% limit restored");
            }
            root.refreshDetails();
        }
    }

    Process {
        id: getProfileProc
        command: ["powerprofilesctl", "get"]
        stdout: StdioCollector {
            onStreamFinished: {
                const p = text.trim();
                if (p.length > 0) {
                    root.powerProfile = p;
                    root.powerProfileLoaded = true;
                }
            }
        }
    }

    Process {
        id: setProfileProc
        onExited: {
            if (root._queuedPowerProfile.length > 0) {
                const next = root._queuedPowerProfile;
                root._queuedPowerProfile = "";
                setProfileProc.command = ["powerprofilesctl", "set", next];
                setProfileProc.running = true;
                return;
            }
            root.refreshPowerProfile();
            if (!Config.nativeOsdEnabled) {
                Notify.status("Power profile: " + root.powerProfileLabel);
            }
        }
    }

    Connections {
        target: RuntimeState
        function onIsLoadedChanged() { root._syncTopUpFromRuntime(); }
    }

    Connections {
        target: ShellState
        function onScreenLockedChanged() {
            if (!ShellState.screenLocked && root._pendingRestoreAfterUnlock && root.topUpOnce) {
                root.completeTopUpOnce();
            }
        }
    }

    Timer {
        interval: 120000
        repeat: true
        running: root.hasBattery && !ShellState.screenLocked
        onTriggered: root.refreshDetails()
    }

    Component.onCompleted: {
        root._syncTopUpFromRuntime();
        root.refreshPowerProfile();
        if (root.hasBattery) root.refreshDetails();
    }
}
