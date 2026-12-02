pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Networking

// Single source of truth for network state: Wi-Fi, wired/Ethernet, VPN/WireGuard,
// Tailscale, and active Wi-Fi hotspot.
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
    readonly property real signalStrength: (connectedNetwork && connectedNetwork.signalStrength !== undefined) ? (Number(connectedNetwork.signalStrength) || 0.0) : 0.0
    readonly property bool wifiOn: Networking.wifiEnabled
    readonly property bool hwBlocked: Networking.wifiHardwareEnabled === false
    readonly property bool rescanning: rescanProc.running

    // ---- Wired / Ethernet & Wi-Fi IP details (via NetworkManager) ----
    property bool wiredConnected: false
    property string wiredInterface: ""
    property string wiredConnection: ""
    property string wiredIp: ""
    property string wiredGateway: ""
    property string wiredSpeed: ""
    property string wifiIp: ""
    property string wifiSpeed: ""

    // ---- VPN / WireGuard / Tailscale / Hotspot ----
    property var vpnConnections: []   // [{ name, uuid, type, active }]
    property bool vpnActive: false
    property string activeVpnName: ""
    property bool tailscaleAvailable: false
    property bool tailscaleActive: false
    property string tailscaleIp: ""
    property string tailscaleExitNode: ""
    property bool hotspotActive: false
    property string hotspotName: ""
    property string vpnBusyName: ""
    property string _pendingForgetSsid: ""

    readonly property bool anyVpnActive: vpnActive || tailscaleActive
    readonly property bool hasInternet: wiredConnected || isConnected
    readonly property string primaryLinkType: wiredConnected ? "wired" : (isConnected ? "wifi" : "none")
    readonly property string primaryLabel: {
        if (wiredConnected) return wiredConnection || wiredInterface || "Wired";
        if (isConnected) return ssid;
        return wifiOn ? "Disconnected" : "Off";
    }

    readonly property string networkIcon: {
        if (wiredConnected) return "󰈀";
        if (!wifiOn) return "󰖪";
        if (!isConnected) return "󰤯";
        return signalGlyph(signalStrength);
    }

    readonly property string tooltipText: {
        const lines = [];
        if (wiredConnected) {
            const meta = [];
            if (wiredIp) meta.push(wiredIp);
            if (wiredSpeed) meta.push(wiredSpeed);
            lines.push("Wired: " + (wiredConnection || wiredInterface || "Ethernet")
                + (meta.length > 0 ? (" (" + meta.join(" · ") + ")") : ""));
        }
        if (isConnected) {
            const meta = [Math.round(signalStrength * 100) + "%"];
            if (wifiIp) meta.push(wifiIp);
            lines.push("Wi-Fi: " + ssid + " (" + meta.join(" · ") + ")");
        } else if (!wiredConnected) {
            lines.push(wifiOn ? "Wi-Fi: Disconnected" : "Wi-Fi: Off");
        }
        if (hotspotActive) {
            lines.push("Hotspot: " + (hotspotName || "Active"));
        }
        if (vpnActive) {
            lines.push("VPN: " + activeVpnName);
        }
        if (tailscaleActive) {
            lines.push("Tailscale: " + (tailscaleIp || "Connected")
                + (tailscaleExitNode ? (" · Exit " + tailscaleExitNode) : ""));
        }
        return lines.join("\n");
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
        refreshDetails();
    }

    function refreshDetails() {
        if (!detailsProc.running) detailsProc.running = true;
    }

    function disconnectWired() {
        if (!wiredInterface || actionProc.running) return;
        root._pendingForgetSsid = "";
        actionProc.command = ["nmcli", "device", "disconnect", wiredInterface];
        actionProc.running = true;
    }

    function toggleVpn(name, currentlyActive) {
        if (!name || actionProc.running) return;
        root._pendingForgetSsid = "";
        root.vpnBusyName = name;
        actionProc.command = ["nmcli", "connection", currentlyActive ? "down" : "up", name];
        actionProc.running = true;
    }

    function toggleTailscale() {
        if (!tailscaleAvailable || actionProc.running) return;
        root._pendingForgetSsid = "";
        root.vpnBusyName = "__tailscale__";
        actionProc.command = tailscaleActive
            ? ["sh", "-c", "tailscale down 2>/dev/null || pkexec tailscale down 2>/dev/null || true"]
            : ["sh", "-c", "tailscale up 2>/dev/null || pkexec tailscale up 2>/dev/null || true"];
        actionProc.running = true;
    }

    function stopHotspot() {
        if (!hotspotName || actionProc.running) return;
        root._pendingForgetSsid = "";
        actionProc.command = ["nmcli", "connection", "down", hotspotName];
        actionProc.running = true;
    }

    function forgetNetwork(ssid) {
        const name = String(ssid || "").trim();
        if (!name || actionProc.running) return;
        root._pendingForgetSsid = name;
        actionProc.command = ["nmcli", "connection", "delete", "id", name];
        actionProc.running = true;
    }

    function isRelevantNmEvent(line) {
        const raw = String(line || "").trim();
        if (raw.length === 0) return false;
        const low = raw.toLowerCase();
        // Ignore noisy container/virtual bridge interface churn
        if (/^(veth|docker|br-|virbr|cni|flannel|cali|podman)/.test(low)) return false;
        if (low.indexOf(": veth") >= 0) return false;
        return /\b(connected|disconnected|connecting|unavailable|enabled|disabled|wifi|wi-fi|vpn|wireguard|tun\d*|tailscale|added|removed|primary connection|connectivity is now)\b/.test(low);
    }

    function parseDetails(raw) {
        const sections = String(raw || "").split("===SECTION===");
        const devText = sections[0] || "";
        const connText = sections[1] || "";
        const hotspotText = (sections[2] || "").trim();
        const tsText = (sections[3] || "").trim();

        // 1. Parse `nmcli -t ... device show` blocks separated by blank lines
        let wConn = false, wIf = "", wName = "", wIp = "", wGw = "", wSpd = "";
        let wifiAddr = "", wifiSpd = "";

        const blocks = devText.trim().split(/\n\s*\n/);
        for (let i = 0; i < blocks.length; i++) {
            const lines = blocks[i].split("\n");
            let dev = "", type = "", state = "", conn = "", ip4 = "", gw = "", spd = "";
            for (let j = 0; j < lines.length; j++) {
                const ln = lines[j];
                const idx = ln.indexOf(":");
                if (idx < 0) continue;
                const k = ln.slice(0, idx).trim();
                const v = ln.slice(idx + 1).trim();
                if (k === "GENERAL.DEVICE") dev = v;
                else if (k === "GENERAL.TYPE") type = v;
                else if (k === "GENERAL.STATE") state = v;
                else if (k === "GENERAL.CONNECTION") conn = (v === "--" ? "" : v);
                else if (k.indexOf("IP4.ADDRESS") === 0 && !ip4) ip4 = v.split("/")[0];
                else if (k === "IP4.GATEWAY" && v !== "--") gw = v;
                else if (k === "CAPABILITIES.SPEED" && v !== "unknown" && v !== "--") spd = v;
            }
            const connected = state.indexOf("100") === 0
                || (state.indexOf("connected") !== -1 && state.indexOf("disconnected") === -1);
            if (!connected) continue;

            if (type === "ethernet" || type === "bridge" || type === "bond") {
                if (!wConn) {
                    wConn = true;
                    wIf = dev;
                    wName = conn || dev;
                    wIp = ip4;
                    wGw = gw;
                    wSpd = spd;
                }
            } else if (type === "wifi") {
                wifiAddr = ip4;
                wifiSpd = spd;
            }
        }

        root.wiredConnected = wConn;
        root.wiredInterface = wIf;
        root.wiredConnection = wName;
        root.wiredIp = wIp;
        root.wiredGateway = wGw;
        root.wiredSpeed = wSpd;
        root.wifiIp = wifiAddr;
        root.wifiSpeed = wifiSpd;

        // 2. Parse VPN & WireGuard profiles
        const vpns = [];
        let activeVpn = "";
        const connLines = connText.trim().split("\n");
        for (let i = 0; i < connLines.length; i++) {
            const line = connLines[i];
            if (!line) continue;
            // nmcli -t escapes colons as \:
            const parts = line.replace(/\\:/g, "\u0001").split(":").map(s => s.replace(/\u0001/g, ":"));
            if (parts.length < 4) continue;
            const name = parts[0];
            const uuid = parts[1];
            const type = parts[2];
            const active = parts[3] === "yes";
            if (type === "vpn" || type === "wireguard") {
                vpns.push({ name: name, uuid: uuid, type: type, active: active });
                if (active && !activeVpn) activeVpn = name;
            }
        }
        vpns.sort((a, b) => (a.active === b.active ? a.name.localeCompare(b.name) : (a.active ? -1 : 1)));
        root.vpnConnections = vpns;
        root.vpnActive = activeVpn.length > 0;
        root.activeVpnName = activeVpn;

        // 3. Parse Hotspot
        root.hotspotActive = hotspotText.length > 0;
        root.hotspotName = hotspotText;

        // 4. Parse Tailscale status JSON (when installed)
        if (tsText === "__NONE__" || tsText.length === 0) {
            root.tailscaleAvailable = false;
            root.tailscaleActive = false;
            root.tailscaleIp = "";
            root.tailscaleExitNode = "";
        } else {
            root.tailscaleAvailable = true;
            try {
                const ts = JSON.parse(tsText);
                const running = String(ts.BackendState || "") === "Running";
                root.tailscaleActive = running;
                const ips = (ts.Self && Array.isArray(ts.Self.TailscaleIPs)) ? ts.Self.TailscaleIPs : [];
                root.tailscaleIp = running && ips.length > 0 ? String(ips[0]) : "";
                let exitLabel = "";
                if (running && ts.ExitNodeStatus && ts.ExitNodeStatus.ID) {
                    const peers = ts.Peer || ({});
                    for (const k in peers) {
                        if (peers[k] && peers[k].ID === ts.ExitNodeStatus.ID) {
                            exitLabel = String(peers[k].HostName || peers[k].DNSName || "Exit node").split(".")[0];
                            break;
                        }
                    }
                    if (!exitLabel) exitLabel = "Active";
                }
                root.tailscaleExitNode = exitLabel;
            } catch (e) {
                root.tailscaleActive = false;
                root.tailscaleIp = "";
                root.tailscaleExitNode = "";
            }
        }
    }

    Timer {
        id: refreshDebounce
        interval: 800
        repeat: false
        onTriggered: root.refreshDetails()
    }

    onIsConnectedChanged: refreshDebounce.restart()
    onWifiOnChanged: refreshDebounce.restart()

    Process {
        id: rescanProc
        command: ["nmcli", "device", "wifi", "rescan"]
    }

    Process {
        id: actionProc
        onExited: (exitCode) => {
            const forgotten = root._pendingForgetSsid;
            root._pendingForgetSsid = "";
            if (forgotten.length > 0) {
                if (exitCode === 0) Notify.status("Forgot Wi-Fi: " + forgotten);
                else Notify.status("Failed to forget Wi-Fi: " + forgotten);
            }
            root.vpnBusyName = "";
            refreshDebounce.restart();
        }
    }

    Process {
        id: detailsProc
        command: [
            "sh", "-c",
            "nmcli -t -f GENERAL.DEVICE,GENERAL.TYPE,GENERAL.STATE,GENERAL.CONNECTION,IP4.ADDRESS,IP4.GATEWAY,CAPABILITIES.SPEED device show 2>/dev/null; " +
            "echo '===SECTION==='; " +
            "nmcli -t -f NAME,UUID,TYPE,ACTIVE connection show 2>/dev/null; " +
            "echo '===SECTION==='; " +
            "nmcli -t -f NAME,TYPE connection show --active 2>/dev/null | awk -F: '$NF==\"802-11-wireless\"{sub(/:802-11-wireless$/,\"\"); gsub(/\\\\:/,\":\"); print}' | while IFS= read -r c; do " +
            "  [ -z \"$c\" ] && continue; " +
            "  m=$(nmcli -g 802-11-wireless.mode connection show \"$c\" 2>/dev/null); " +
            "  if [ \"$m\" = \"ap\" ]; then echo \"$c\"; break; fi; " +
            "done; " +
            "echo '===SECTION==='; " +
            "if command -v tailscale >/dev/null 2>&1; then tailscale status --json 2>/dev/null || echo '{}'; else echo '__NONE__'; fi"
        ]
        stdout: StdioCollector {
            onStreamFinished: root.parseDetails(text)
        }
    }

    // Event-driven NetworkManager watcher: updates wired/VPN state immediately when cables or VPNs change.
    Process {
        id: nmMonitor
        running: true
        command: ["nmcli", "monitor"]
        stdout: SplitParser {
            onRead: (line) => {
                if (root.isRelevantNmEvent(line)) refreshDebounce.restart();
            }
        }
    }

    Component.onCompleted: root.refreshDetails()
}
