pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Bluetooth
import ".."

// Single source of truth for Bluetooth adapter power, paired vs. nearby devices,
// pairing/trusting/forgetting, and connected Bluetooth headset audio profiles (A2DP / HFP).
Singleton {
    id: root

    property bool enabling: false
    property string busyAddress: ""
    property var _actionQueue: []
    property string _activeActionNotice: ""

    // Connected Bluetooth audio card profiles (populated via `pactl -f json list cards`)
    property string audioCardName: ""
    property var audioProfiles: []     // [{ name, label, active }]

    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property bool enabled: !!adapter && adapter.enabled
    readonly property bool discovering: !!adapter && adapter.discovering

    // All known devices (connected first, then paired, then alphabetical).
    readonly property var devices: {
        const src = (adapter && adapter.devices) ? adapter.devices.values : null;
        if (!src) return [];
        const out = [];
        for (let i = 0; i < src.length; i++) {
            if (src[i]) out.push(src[i]);
        }
        out.sort((a, b) => {
            if (a.connected !== b.connected) return a.connected ? -1 : 1;
            if (a.paired !== b.paired) return a.paired ? -1 : 1;
            return String(a.name || a.address).localeCompare(String(b.name || b.address));
        });
        return out;
    }

    readonly property var pairedDevices: {
        const out = [];
        for (let i = 0; i < devices.length; i++) {
            if (devices[i] && (devices[i].paired || devices[i].connected)) out.push(devices[i]);
        }
        return out;
    }

    readonly property var nearbyDevices: {
        const out = [];
        for (let i = 0; i < devices.length; i++) {
            const d = devices[i];
            if (d && !d.paired && !d.connected) out.push(d);
        }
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

    function _runNextBtAction() {
        if (btActionProc.running || root._actionQueue.length === 0) return;
        const q = root._actionQueue.slice();
        const next = q.shift();
        root._actionQueue = q;
        root.busyAddress = next.addr;
        root._activeActionNotice = next.notice || "";
        btActionProc.command = next.command;
        btActionProc.running = true;
    }

    function _enqueueBtAction(addr, command, notice) {
        if (btActionProc.running && root.busyAddress === addr) return;
        for (let i = 0; i < root._actionQueue.length; i++) {
            if (root._actionQueue[i].addr === addr) return;
        }
        const q = root._actionQueue.slice();
        q.push({ addr: addr, command: command, notice: notice || "" });
        root._actionQueue = q;
        root._runNextBtAction();
    }

    function pairDevice(dev) {
        if (!dev || !dev.address) return;
        const addr = String(dev.address);
        root._enqueueBtAction(addr, [
            "sh", "-c",
            "ADDR=\"$1\"; bluetoothctl trust \"$ADDR\" >/dev/null 2>&1 || true; " +
            "bluetoothctl pair \"$ADDR\" >/dev/null 2>&1 || true; " +
            "bluetoothctl connect \"$ADDR\" >/dev/null 2>&1 || true",
            "sh", addr
        ], "");
    }

    function forgetDevice(dev) {
        if (!dev || !dev.address) return;
        const addr = String(dev.address);
        const label = String(dev.name || addr);
        root._enqueueBtAction(addr, [
            "sh", "-c",
            "ADDR=\"$1\"; bluetoothctl disconnect \"$ADDR\" >/dev/null 2>&1 || true; " +
            "bluetoothctl untrust \"$ADDR\" >/dev/null 2>&1 || true; " +
            "bluetoothctl remove \"$ADDR\" >/dev/null 2>&1 || true",
            "sh", addr
        ], "Removed " + label);
    }

    function friendlyProfileLabel(name, desc) {
        const n = String(name || "").toLowerCase();
        const d = String(desc || "");
        if (n.indexOf("a2dp-sink") === 0) {
            if (n.indexOf("ldac") >= 0) return "Hi-Fi (LDAC)";
            if (n.indexOf("aptx") >= 0) return "Hi-Fi (aptX)";
            if (n.indexOf("aac") >= 0) return "Hi-Fi (AAC)";
            if (n.indexOf("sbc_xq") >= 0) return "Hi-Fi (SBC-XQ)";
            return "Hi-Fi Audio (A2DP)";
        }
        if (n.indexOf("headset-head-unit") === 0 || n.indexOf("handsfree") >= 0) {
            return "Headset + Mic (HFP)";
        }
        return d.length > 0 ? d : name;
    }

    function refreshAudioProfiles() {
        if (!hasConnectedDevice) {
            root.audioCardName = "";
            root.audioProfiles = [];
            return;
        }
        if (!cardProc.running) cardProc.running = true;
    }

    function setAudioProfile(profileName) {
        if (!root.audioCardName || !profileName) return;
        Quickshell.execDetached(["pactl", "set-card-profile", root.audioCardName, String(profileName)]);
        profileRefreshDelay.restart();
    }

    onConnectedDeviceChanged: profileRefreshDelay.restart()

    Timer {
        id: profileRefreshDelay
        interval: 600
        repeat: false
        onTriggered: root.refreshAudioProfiles()
    }

    Process {
        id: btActionProc
        onExited: (exitCode) => {
            const notice = root._activeActionNotice;
            root._activeActionNotice = "";
            if (notice.length > 0 && exitCode === 0) {
                Notify.status(notice);
            }
            root.busyAddress = "";
            profileRefreshDelay.restart();
            root._runNextBtAction();
        }
    }

    Process {
        id: cardProc
        command: ["sh", "-c", "pactl -f json list cards 2>/dev/null || echo '[]'"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const cards = JSON.parse(String(text || "[]"));
                    if (!Array.isArray(cards)) return;
                    let matched = null;
                    const devAddr = root.connectedDevice && root.connectedDevice.address
                                    ? String(root.connectedDevice.address).replace(/:/g, "_").toUpperCase()
                                    : "";
                    for (let i = 0; i < cards.length; i++) {
                        const c = cards[i];
                        const cname = String(c.name || "");
                        if (cname.indexOf("bluez_card.") !== 0) continue;
                        if (!devAddr || cname.toUpperCase().indexOf(devAddr) >= 0) {
                            matched = c;
                            break;
                        }
                        if (!matched) matched = c;
                    }
                    if (!matched) {
                        root.audioCardName = "";
                        root.audioProfiles = [];
                        return;
                    }
                    const activeProf = String(matched.active_profile || "");
                    const profObj = matched.profiles || ({});
                    const out = [];
                    const seenLabels = ({});
                    for (const k in profObj) {
                        if (k === "off") continue;
                        const p = profObj[k];
                        if (!p || p.available === false) continue;
                        const lbl = root.friendlyProfileLabel(k, p.description);
                        if (seenLabels[lbl] && k !== activeProf) continue;
                        seenLabels[lbl] = true;
                        out.push({ name: k, label: lbl, active: k === activeProf });
                    }
                    root.audioCardName = String(matched.name || "");
                    root.audioProfiles = out.slice(0, 4);
                } catch (e) {
                    root.audioCardName = "";
                    root.audioProfiles = [];
                }
            }
        }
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
                unblockProc.running = true;
            }
        }
    }

    function buildTerminalCommand(shellCmd) {
        const term = String(Config.terminalCmd || "ghostty").trim() || "ghostty";
        const base = term.split("/").pop().toLowerCase();
        if (base === "ghostty" || base === "kitty" || base === "alacritty" || base === "foot") {
            return [term, "--class", "floating", "-e", "sh", "-lc", shellCmd];
        }
        return [term, "-e", "sh", "-lc", shellCmd];
    }

    Process {
        id: unblockProc
        command: root.buildTerminalCommand("sudo rfkill unblock bluetooth && bluetoothctl power on")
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
        if (!adapter) {
            root.enable();
            return;
        }
        if (adapter.enabled) root.disable();
        else root.enable();
    }
}
