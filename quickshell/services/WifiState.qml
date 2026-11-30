pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Networking

// Single source of truth for Wi-Fi hardware state, sorted network list, and security helpers.
// Shared across NetworkModule, WifiPanel (WifiPopup + SettingsPopup), SettingsPopup, and LockScreen.
Singleton {
    id: root

    readonly property var wifiDev: {
        const list = Networking.devices ? Networking.devices.values : null;
        if (!list) return null;
        for (let i = 0; i < list.length; i++) {
            const d = list[i];
            if (d && d.scannerEnabled !== undefined) return d;
        }
        return null;
    }

    // Connected first, then saved, then strongest signal. Hidden (nameless) networks are skipped.
    readonly property var networks: {
        const src = (wifiDev && wifiDev.networks) ? wifiDev.networks.values : null;
        if (!src) return [];
        const out = [];
        for (let i = 0; i < src.length; i++) {
            if (src[i] && src[i].name) out.push(src[i]);
        }
        out.sort((a, b) => {
            if (a.connected !== b.connected) return a.connected ? -1 : 1;
            if (a.known !== b.known) return a.known ? -1 : 1;
            return b.signalStrength - a.signalStrength;
        });
        return out;
    }

    readonly property var connectedNetwork: (networks.length > 0 && networks[0].connected) ? networks[0] : null
    readonly property bool isConnected: connectedNetwork !== null
    readonly property string ssid: connectedNetwork ? connectedNetwork.name : ""
    readonly property real signalStrength: connectedNetwork ? connectedNetwork.signalStrength : 0.0
    readonly property bool wifiOn: Networking.wifiEnabled
    readonly property bool hwBlocked: Networking.wifiHardwareEnabled === false
    readonly property bool rescanning: rescanProc.running

    readonly property string networkIcon: {
        if (!wifiOn) return "󰖪";
        if (!isConnected) return "󰤯";
        return signalGlyph(signalStrength);
    }

    function signalGlyph(strength) {
        const s = Number(strength || 0);
        if (s >= 0.75) return "󰤨";
        if (s >= 0.50) return "󰤥";
        if (s >= 0.25) return "󰤢";
        return "󰤟";
    }

    function isOpen(net) {
        return !!net && (net.security === WifiSecurityType.Open || net.security === WifiSecurityType.Owe);
    }

    function isPsk(net) {
        return !!net && (net.security === WifiSecurityType.WpaPsk
            || net.security === WifiSecurityType.Wpa2Psk
            || net.security === WifiSecurityType.Sae);
    }

    function securityLabel(net) {
        if (isOpen(net)) return "Open";
        if (isPsk(net)) return "Secured";
        return "Enterprise / other";
    }

    function toggleWifi() {
        if (!hwBlocked) Networking.wifiEnabled = !Networking.wifiEnabled;
    }

    function setScanning(enabled) {
        if (wifiDev) wifiDev.scannerEnabled = !!enabled;
    }

    function rescan() {
        if (wifiDev) wifiDev.scannerEnabled = true;
        rescanProc.running = false;
        rescanProc.running = true;
    }

    Process {
        id: rescanProc
        command: ["nmcli", "device", "wifi", "rescan"]
    }
}
