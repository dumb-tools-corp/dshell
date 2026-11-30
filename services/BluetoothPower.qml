pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Bluetooth
import ".."

// Bluetooth may be software- or hard-blocked by rfkill.  When enabling it,
// run the privileged unblock in a terminal so sudo can prompt interactively.
Singleton {
    id: root

    property bool enabling: false

    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property bool enabled: !!adapter && adapter.enabled
    readonly property bool discovering: !!adapter && adapter.discovering

    // Connected devices first, then alphabetical.
    readonly property var devices: {
        const src = (adapter && adapter.devices) ? adapter.devices.values : null;
        if (!src) return [];
        const out = [];
        for (let i = 0; i < src.length; i++) {
            if (src[i]) out.push(src[i]);
        }
        out.sort((a, b) => {
            if (a.connected !== b.connected) return a.connected ? -1 : 1;
            return String(a.name || a.address).localeCompare(String(b.name || b.address));
        });
        return out;
    }

    readonly property var connectedDevice: {
        for (let i = 0; i < devices.length; i++) {
            if (devices[i] && devices[i].connected) return devices[i];
        }
        return null;
    }

    readonly property bool hasConnectedDevice: connectedDevice !== null

    readonly property string icon: {
        if (!enabled) return "󰂲";
        if (hasConnectedDevice) return "󰂱";
        return "";
    }

    readonly property string subtitle: {
        if (enabling) return "Enabling…";
        if (!enabled) return "Off";
        if (connectedDevice) return connectedDevice.name || "Connected";
        return "On";
    }

    function setDiscovering(on) {
        if (adapter) adapter.discovering = !!on;
    }

    function toggleDiscovery() {
        if (adapter) adapter.discovering = !adapter.discovering;
    }

    Process {
        id: nativeEnableProc
        command: ["sh", "-c", "rfkill unblock bluetooth 2>/dev/null || true; bluetoothctl power on 2>/dev/null"]
        onStarted: root.enabling = true
        onExited: (code) => {
            const adapter = Bluetooth.defaultAdapter;
            if (adapter && !adapter.enabled) adapter.enabled = true;
            root.enabling = false;
            nativeCheckTimer.restart();
        }
    }

    Timer {
        id: nativeCheckTimer
        interval: 600
        repeat: false
        onTriggered: {
            const adapter = Bluetooth.defaultAdapter;
            if (adapter && adapter.enabled) {
                root.showStatus("Bluetooth enabled");
            } else {
                // Only fall back to privileged unblock if native enable failed
                unblockProc.running = true;
            }
        }
    }

    Process {
        id: unblockProc
        command: [Config.terminalCmd || "ghostty", "--class", "floating", "-e", "sh", "-lc",
                  "sudo rfkill unblock all && bluetoothctl power on"]
        onStarted: root.enabling = true
        onExited: {
            root.enabling = false;
            refreshTimer.restart();
        }
    }

    Timer {
        id: refreshTimer
        interval: 650
        repeat: false
        onTriggered: {
            const adapter = Bluetooth.defaultAdapter;
            if (adapter && !adapter.enabled) {
                console.warn("BluetoothPower: adapter is still off; check sudo/rfkill and bluetooth.service.");
                root.showStatus("Bluetooth could not be enabled");
            } else if (adapter && adapter.enabled) {
                root.showStatus("Bluetooth enabled");
            }
        }
    }

    function showStatus(message) {
        Notify.status(message);
    }

    function enable() {
        if (root.enabling || nativeEnableProc.running || unblockProc.running) return;
        const adapter = Bluetooth.defaultAdapter;
        if (adapter) adapter.enabled = true;
        nativeEnableProc.running = true;
    }

    function disable() {
        const adapter = Bluetooth.defaultAdapter;
        if (adapter && adapter.enabled) adapter.enabled = false;
        root.showStatus("Bluetooth disabled");
    }

    function toggle() {
        const adapter = Bluetooth.defaultAdapter;
        if (!adapter) return;
        if (adapter.enabled) root.disable();
        else root.enable();
    }
}
