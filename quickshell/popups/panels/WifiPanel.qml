import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Networking
import "../.."
import ".."

// Reusable Network panel (Wired / Ethernet, VPN / Tailscale / Hotspot, and Wi-Fi)
// shared by WifiPopup (bar) and SettingsPopup (Control Center).
ColumnLayout {
    id: root

    property bool showBack: false
    property bool active: false
    signal backClicked()

    property var promptNet: null
    readonly property bool hasPrompt: promptNet !== null
    property var pendingNet: null
    property bool pendingHadPsk: false
    property string statusText: ""
    property bool statusIsError: false
    property string confirmForgetSsid: ""

    Timer {
        id: forgetConfirmTimer
        interval: 3200
        repeat: false
        onTriggered: root.confirmForgetSsid = ""
    }

    // Pass Wi-Fi password via Process.environment (0400 /proc/<pid>/environ) rather than argv
    // so secrets are never exposed in world-readable /proc/<pid>/cmdline.
    Process {
        id: copySecretProc
        command: ["sh", "-c", "printf '%s' \"$QS_SECRET\" | wl-copy"]
    }

    function copyWifiPassword(pw) {
        if (!pw) return;
        if (copySecretProc.running) copySecretProc.running = false;
        copySecretProc.environment = { QS_SECRET: String(pw) };
        copySecretProc.running = true;
        Notify.status("Copied Wi-Fi password");
    }

    // Inline Wi-Fi QR Code Share state
    property bool qrOpen: false
    property bool qrLoading: false
    property string qrTargetConn: ""
    property string qrSsid: ""
    property string qrPassword: ""
    property string qrSvgUri: ""
    property string qrError: ""
    property bool qrShowPass: false
    property var qrCache: ({})
    property real qrReveal: qrOpen ? 1.0 : 0.0
    readonly property bool qrAnimating: qrRevealAnim.running

    Behavior on qrReveal {
        enabled: root.active
        NumberAnimation {
            id: qrRevealAnim
            duration: 200
            easing.type: Easing.OutCubic
        }
    }

    function toggleQr(connName) {
        const target = String(connName || "");
        if (root.qrOpen && root.qrTargetConn === target) {
            root.qrOpen = false;
            return;
        }
        root.qrTargetConn = target;
        root.qrShowPass = false;
        root.qrError = "";

        const cacheKey = target.length > 0 ? ("conn:" + target) : ("wifi:" + String(WifiState.ssid || ""));
        const cached = root.qrCache && root.qrCache[cacheKey];
        if (cached && cached.svgUri) {
            root.qrSsid = cached.ssid;
            root.qrPassword = cached.password;
            root.qrSvgUri = cached.svgUri;
            root.qrLoading = false;
            root.qrOpen = true;
            return;
        }

        root.qrLoading = true;
        root.qrSvgUri = "";
        root.qrOpen = true;
        if (qrProc.running) qrProc.running = false;
        qrProc.command = target.length > 0
            ? ["python3", Quickshell.shellPath("scripts/wifi_qr.py"), target]
            : ["python3", Quickshell.shellPath("scripts/wifi_qr.py")];
        qrProc.running = true;
    }

    Process {
        id: qrProc
        stdout: StdioCollector {
            onStreamFinished: {
                root.qrLoading = false;
                try {
                    const obj = JSON.parse(String(text || "{}"));
                    if (obj && obj.ok && obj.svgUri) {
                        root.qrSsid = String(obj.ssid || "");
                        root.qrPassword = String(obj.password || "");
                        root.qrSvgUri = String(obj.svgUri || "");
                        root.qrError = "";
                        const cacheKey = root.qrTargetConn.length > 0
                            ? ("conn:" + root.qrTargetConn)
                            : ("wifi:" + String(WifiState.ssid || root.qrSsid));
                        const nextCache = Object.assign({}, root.qrCache || ({}));
                        nextCache[cacheKey] = {
                            ssid: root.qrSsid,
                            password: root.qrPassword,
                            svgUri: root.qrSvgUri
                        };
                        root.qrCache = nextCache;
                    } else {
                        root.qrError = String((obj && obj.error) || "Could not read Wi-Fi credentials");
                    }
                } catch (e) {
                    root.qrError = "Failed to generate QR code";
                }
            }
        }
    }

    spacing: 12

    function setStatus(msg, isError) {
        root.statusText = msg;
        root.statusIsError = !!isError;
    }

    function cancelPrompt() {
        root.promptNet = null;
        pwField.text = "";
    }

    function connectTo(net) {
        if (!net || net.connected) return;
        root.setStatus("", false);
        root.pendingNet = net;
        root.pendingHadPsk = false;
        if (WifiState.isOpen(net) || net.known) {
            root.promptNet = null;
            net.connect();
        } else if (WifiState.isPsk(net)) {
            root.promptNet = net;
            pwField.text = "";
            Qt.callLater(() => pwField.forceActiveFocus());
        } else {
            root.pendingNet = null;
            root.setStatus("Open Network Settings for enterprise auth", true);
        }
    }

    function submitPassword() {
        if (!root.promptNet || pwField.text.length === 0) return;
        root.pendingNet = root.promptNet;
        root.pendingHadPsk = true;
        root.setStatus("Connecting…", false);
        root.promptNet.connectWithPsk(pwField.text);
        root.promptNet = null;
        pwField.text = "";
    }

    onActiveChanged: {
        if (active) {
            root.cancelPrompt();
            root.pendingNet = null;
            root.confirmForgetSsid = "";
            root.setStatus("", false);
            WifiState.setScanning(true);
            WifiState.refreshDetails();
        } else {
            root.confirmForgetSsid = "";
            root.qrOpen = false;
            root.qrShowPass = false;
            root.qrCache = ({});
            WifiState.setScanning(false);
        }
    }

    Component.onCompleted: {
        if (active) {
            WifiState.setScanning(true);
            WifiState.refreshDetails();
        }
    }
    Component.onDestruction: WifiState.setScanning(false)

    Connections {
        target: root.pendingNet
        ignoreUnknownSignals: true

        function onConnectionFailed(reason) {
            const net = root.pendingNet;
            if (!net) return;
            if (reason === ConnectionFailReason.NoSecrets) {
                root.promptNet = net;
                root.setStatus(root.pendingHadPsk ? "Wrong password, try again" : "Password required", true);
                pwField.text = "";
                Qt.callLater(() => pwField.forceActiveFocus());
            } else {
                root.setStatus("Could not connect to " + net.name, true);
            }
            root.pendingNet = null;
        }

        function onConnectedChanged() {
            if (root.pendingNet && root.pendingNet.connected) {
                const name = root.pendingNet.name;
                root.pendingNet = null;
                root.setStatus("Connected to " + name, false);
            }
        }
    }

    ScriptModel {
        id: netModel
        values: WifiState.networks
    }

    PanelHeader {
        showBack: root.showBack
        glyph: WifiState.wiredConnected ? "󰈀" : "󰤨"
        title: WifiState.wiredConnected ? "Network" : "Wi-Fi"
        subtitle: WifiState.wiredConnected && WifiState.isConnected
                  ? "Wired + Wi-Fi"
                  : (WifiState.wiredConnected ? "Wired Ethernet" : "")
        onBackClicked: root.backClicked()

        IconButton {
            visible: WifiState.wifiOn || WifiState.wiredConnected
            glyph: "󰑐"
            active: WifiState.rescanning
            onClicked: {
                root.setStatus("Refreshing network…", false);
                WifiState.rescan();
            }
        }

        ToggleSwitch {
            checked: WifiState.wifiOn
            interactive: !WifiState.hwBlocked
            onToggled: WifiState.toggleWifi()
        }
    }

    Divider {}

    Text {
        Layout.fillWidth: true
        visible: text.length > 0
        text: WifiState.hwBlocked ? "Wi-Fi is blocked by a hardware switch" : root.statusText
        wrapMode: Text.WordWrap
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSizeSmall
        color: (WifiState.hwBlocked || root.statusIsError) ? Theme.error : Theme.on_surface_variant
    }

    // ---- WIRED / ETHERNET CONNECTION CARD (always shown when connected, even if Wi-Fi is off) ----
    Rectangle {
        Layout.fillWidth: true
        visible: WifiState.wiredConnected
        implicitHeight: wiredCol.implicitHeight + 20
        radius: Config.cornerRadius
        color: Theme.surface_variant
        border.color: Theme.alpha(Theme.success, 0.55)
        border.width: 1

        ColumnLayout {
            id: wiredCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 10
            spacing: 6

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Rectangle {
                    implicitWidth: 8
                    implicitHeight: 8
                    radius: Config.cornerRadius
                    color: Theme.success
                }

                Text {
                    text: "󰈀"
                    font.family: Theme.fontFamily
                    font.pixelSize: 15
                    color: Theme.success
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1

                    Text {
                        Layout.fillWidth: true
                        text: WifiState.wiredConnection || "Wired Ethernet"
                        elide: Text.ElideRight
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSize
                        font.bold: true
                        color: Theme.foreground
                    }

                    Text {
                        Layout.fillWidth: true
                        text: {
                            const parts = [];
                            if (WifiState.wiredInterface) parts.push(WifiState.wiredInterface);
                            if (WifiState.wiredIp) parts.push(WifiState.wiredIp);
                            if (WifiState.wiredSpeed) parts.push(WifiState.wiredSpeed);
                            return parts.length > 0 ? parts.join("  ·  ") : "Connected via Ethernet";
                        }
                        elide: Text.ElideRight
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        color: Theme.on_surface_variant
                    }
                }

                Rectangle {
                    implicitWidth: 78
                    implicitHeight: 24
                    radius: Config.cornerRadius
                    color: wiredDisMouse.containsMouse ? Theme.error : Theme.surface
                    border.color: Theme.outline_variant
                    border.width: 1

                    Text {
                        anchors.centerIn: parent
                        text: "Disconnect"
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        font.bold: true
                        color: wiredDisMouse.containsMouse ? Theme.on_primary : Theme.foreground
                    }

                    MouseArea {
                        id: wiredDisMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            WifiState.disconnectWired();
                            root.setStatus("Disconnecting wired interface…", false);
                        }
                    }
                }
            }

            Text {
                visible: WifiState.wiredGateway.length > 0
                Layout.fillWidth: true
                text: "Gateway " + WifiState.wiredGateway + "  ·  Wired link active"
                font.family: Theme.fontFamily
                font.pixelSize: 10
                color: Theme.outline
            }
        }
    }

    // ---- ACTIVE HOTSPOT BANNER ----
    Rectangle {
        Layout.fillWidth: true
        visible: WifiState.hotspotActive
        implicitHeight: 40
        radius: Config.cornerRadius
        color: Theme.alpha(Theme.warning, 0.14)
        border.color: Theme.alpha(Theme.warning, 0.55)
        border.width: 1

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 8
            spacing: 8

            Text { text: "󰀂"; font.family: Theme.fontFamily; font.pixelSize: 15; color: Theme.warning }
            Text {
                Layout.fillWidth: true
                text: "Hotspot: " + WifiState.hotspotName
                elide: Text.ElideRight
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.bold: true
                color: Theme.foreground
            }
            Rectangle {
                implicitWidth: 42; implicitHeight: 24; radius: Config.cornerRadius
                color: (root.qrOpen && root.qrTargetConn === WifiState.hotspotName) ? Theme.primary : (hsQrM.containsMouse ? Theme.surface_variant : Theme.surface)
                border.width: 1; border.color: (root.qrOpen && root.qrTargetConn === WifiState.hotspotName) ? Theme.primary : Theme.outline_variant
                Text {
                    anchors.centerIn: parent
                    text: "󰐲 QR"
                    font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true
                    color: (root.qrOpen && root.qrTargetConn === WifiState.hotspotName) ? Theme.on_primary : Theme.foreground
                }
                MouseArea {
                    id: hsQrM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: root.toggleQr(WifiState.hotspotName)
                }
            }
            Rectangle {
                implicitWidth: 46; implicitHeight: 24; radius: Config.cornerRadius
                color: hsMouse.containsMouse ? Theme.error : Theme.surface
                border.width: 1; border.color: Theme.outline_variant
                Text {
                    anchors.centerIn: parent
                    text: "Stop"
                    font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true
                    color: hsMouse.containsMouse ? Theme.on_primary : Theme.foreground
                }
                MouseArea {
                    id: hsMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: WifiState.stopHotspot()
                }
            }
        }
    }

    // ---- VPN / WIREGUARD / TAILSCALE SECTION ----
    ColumnLayout {
        Layout.fillWidth: true
        visible: WifiState.vpnConnections.length > 0 || WifiState.tailscaleAvailable
        spacing: 6

        SectionLabel {
            title: "VPN & TUNNELS"
            detail: WifiState.anyVpnActive ? "Protected" : "Off"
        }

        // Tailscale row (shown only when tailscale CLI is present)
        Rectangle {
            visible: WifiState.tailscaleAvailable
            Layout.fillWidth: true
            implicitHeight: 40
            radius: Config.cornerRadius
            color: WifiState.tailscaleActive ? Theme.alpha(Theme.primary, 0.12)
                 : (tsMouse.containsMouse ? Theme.surface_variant : "transparent")
            border.width: 1
            border.color: WifiState.tailscaleActive ? Theme.alpha(Theme.primary, 0.5) : Theme.outline_variant

            MouseArea {
                id: tsMouse
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.NoButton
                z: 0
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                spacing: 8
                z: 1

                Text {
                    text: "󰦝"
                    font.family: Theme.fontFamily; font.pixelSize: 15
                    color: WifiState.tailscaleActive ? Theme.primary : Theme.on_surface_variant
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1
                    Text {
                        Layout.fillWidth: true
                        text: "Tailscale"
                        font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: WifiState.tailscaleActive
                        color: WifiState.tailscaleActive ? Theme.primary : Theme.foreground
                    }
                    Text {
                        Layout.fillWidth: true
                        text: WifiState.vpnBusyName === "__tailscale__" ? "Updating…"
                            : (WifiState.tailscaleActive
                                ? ((WifiState.tailscaleIp || "Connected")
                                   + (WifiState.tailscaleExitNode ? (" · Exit " + WifiState.tailscaleExitNode) : ""))
                                : "Disconnected")
                        elide: Text.ElideRight
                        font.family: Theme.fontFamily; font.pixelSize: 10
                        color: Theme.on_surface_variant
                    }
                }
                ToggleSwitch {
                    checked: WifiState.tailscaleActive
                    onToggled: WifiState.toggleTailscale()
                }
            }
        }

        Repeater {
            model: WifiState.vpnConnections
            delegate: Rectangle {
                id: vpnRow
                required property var modelData
                readonly property bool isActive: !!modelData.active
                readonly property bool isBusy: WifiState.vpnBusyName === modelData.name

                Layout.fillWidth: true
                implicitHeight: 40
                radius: Config.cornerRadius
                color: isActive ? Theme.alpha(Theme.primary, 0.12)
                     : (vpnMouse.containsMouse ? Theme.surface_variant : "transparent")
                border.width: 1
                border.color: isActive ? Theme.alpha(Theme.primary, 0.5) : Theme.outline_variant

                MouseArea {
                    id: vpnMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.NoButton
                    z: 0
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    spacing: 8
                    z: 1

                    Text {
                        text: "󰖂"
                        font.family: Theme.fontFamily; font.pixelSize: 15
                        color: vpnRow.isActive ? Theme.primary : Theme.on_surface_variant
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1
                        Text {
                            Layout.fillWidth: true
                            text: vpnRow.modelData.name
                            elide: Text.ElideRight
                            font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: vpnRow.isActive
                            color: vpnRow.isActive ? Theme.primary : Theme.foreground
                        }
                        Text {
                            Layout.fillWidth: true
                            text: vpnRow.isBusy ? (vpnRow.isActive ? "Disconnecting…" : "Connecting…")
                                : (vpnRow.modelData.type === "wireguard" ? "WireGuard" : "VPN")
                                  + (vpnRow.isActive ? " · Connected" : "")
                            font.family: Theme.fontFamily; font.pixelSize: 10
                            color: Theme.on_surface_variant
                        }
                    }
                    ToggleSwitch {
                        checked: vpnRow.isActive
                        onToggled: WifiState.toggleVpn(vpnRow.modelData.name, vpnRow.isActive)
                    }
                }
            }
        }
    }

    EmptyState {
        visible: !WifiState.wifiOn && !WifiState.wiredConnected
        glyph: "󰖪"
        title: "Wi-Fi is turned off"
        subtitle: "Turn it on to see nearby networks"
    }

    // Compact notice when wired is active and Wi-Fi radio is off
    Text {
        visible: !WifiState.wifiOn && WifiState.wiredConnected
        Layout.fillWidth: true
        horizontalAlignment: Text.AlignHCenter
        text: "Wi-Fi is turned off — using wired connection"
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSizeSmall
        color: Theme.on_surface_variant
    }

    ColumnLayout {
        Layout.fillWidth: true
        visible: WifiState.wifiOn
        spacing: 10

        // Connected Wi-Fi network card
        Rectangle {
            Layout.fillWidth: true
            visible: WifiState.connectedNetwork !== null
            implicitHeight: connCol.implicitHeight + 20
            radius: Config.cornerRadius
            color: Theme.surface_variant
            border.color: Theme.alpha(Theme.primary, 0.4)
            border.width: 1

            ColumnLayout {
                id: connCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 10
                spacing: 6

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Rectangle {
                        implicitWidth: 8
                        implicitHeight: 8
                        radius: Config.cornerRadius
                        color: Theme.primary
                    }

                    Text {
                        Layout.fillWidth: true
                        text: WifiState.ssid
                        elide: Text.ElideRight
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSize
                        font.bold: true
                        color: Theme.foreground
                    }

                    Rectangle {
                        implicitWidth: 46
                        implicitHeight: 24
                        radius: Config.cornerRadius
                        color: (root.qrOpen && root.qrTargetConn === "") ? Theme.primary : (qrBtnM.containsMouse ? Theme.surface_variant : Theme.surface)
                        border.color: (root.qrOpen && root.qrTargetConn === "") ? Theme.primary : Theme.outline_variant
                        border.width: 1

                        Text {
                            anchors.centerIn: parent
                            text: "󰐲 QR"
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.bold: true
                            color: (root.qrOpen && root.qrTargetConn === "") ? Theme.on_primary : Theme.foreground
                        }

                        MouseArea {
                            id: qrBtnM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.toggleQr("")
                        }
                    }

                    Rectangle {
                        implicitWidth: 78
                        implicitHeight: 24
                        radius: Config.cornerRadius
                        color: disMouse.containsMouse ? Theme.error : Theme.surface
                        border.color: Theme.outline_variant
                        border.width: 1

                        Text {
                            anchors.centerIn: parent
                            text: "Disconnect"
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.bold: true
                            color: disMouse.containsMouse ? Theme.on_primary : Theme.foreground
                        }

                        MouseArea {
                            id: disMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (WifiState.connectedNetwork) {
                                    const name = WifiState.connectedNetwork.name;
                                    WifiState.connectedNetwork.disconnect();
                                    root.setStatus("Disconnected from " + name, false);
                                }
                            }
                        }
                    }
                }

                Text {
                    Layout.fillWidth: true
                    text: {
                        const parts = ["Signal " + Math.round(WifiState.signalStrength * 100) + "%"];
                        if (WifiState.wifiIp) parts.push(WifiState.wifiIp);
                        if (WifiState.wifiDev) parts.push(WifiState.wifiDev.name);
                        return parts.join("  ·  ");
                    }
                    elide: Text.ElideRight
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    color: Theme.on_surface_variant
                }
            }
        }

        // Inline password prompt
        Rectangle {
            Layout.fillWidth: true
            visible: root.promptNet !== null
            implicitHeight: pwdCol.implicitHeight + 20
            radius: Config.cornerRadius
            color: Theme.surface_variant
            border.color: Theme.primary
            border.width: 1

            ColumnLayout {
                id: pwdCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 10
                spacing: 8

                Text {
                    Layout.fillWidth: true
                    text: "Password for " + (root.promptNet ? root.promptNet.name : "")
                    elide: Text.ElideRight
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    font.bold: true
                    color: Theme.foreground
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 30
                        radius: Config.cornerRadius
                        color: Theme.surface
                        border.color: pwField.activeFocus ? Theme.primary : Theme.outline_variant
                        border.width: 1

                        TextInput {
                            id: pwField
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            verticalAlignment: TextInput.AlignVCenter
                            clip: true
                            selectByMouse: true
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            color: Theme.foreground
                            selectionColor: Theme.primary
                            selectedTextColor: Theme.on_primary
                            echoMode: eyeBtn.active ? TextInput.Normal : TextInput.Password
                            onAccepted: root.submitPassword()
                            Keys.onEscapePressed: root.cancelPrompt()
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.left: parent.left
                            anchors.leftMargin: 8
                            visible: pwField.text.length === 0
                            text: "Enter password"
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            color: Theme.outline
                        }
                    }

                    IconButton {
                        id: eyeBtn
                        implicitWidth: 30
                        implicitHeight: 30
                        glyph: active ? "󰈈" : "󰈉"
                        onClicked: active = !active
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Item { Layout.fillWidth: true }

                    Rectangle {
                        implicitWidth: 64
                        implicitHeight: 26
                        radius: Config.cornerRadius
                        color: cancelMouse.containsMouse ? Theme.surface : "transparent"
                        border.color: Theme.outline_variant
                        border.width: 1

                        Text {
                            anchors.centerIn: parent
                            text: "Cancel"
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                            color: Theme.foreground
                        }

                        MouseArea {
                            id: cancelMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.cancelPrompt()
                        }
                    }

                    Rectangle {
                        implicitWidth: 78
                        implicitHeight: 26
                        radius: Config.cornerRadius
                        opacity: pwField.text.length > 0 ? 1.0 : 0.5
                        color: Theme.primary

                        Text {
                            anchors.centerIn: parent
                            text: "Connect"
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                            font.bold: true
                            color: Theme.on_primary
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.submitPassword()
                        }
                    }
                }
            }
        }

        // Inline Wi-Fi QR Code Share Card (smooth single-pass collapse with fixed body height)
        Item {
            id: qrSlot
            visible: root.qrReveal > 0.001
            Layout.fillWidth: true
            Layout.topMargin: Math.round(-10 * (1.0 - root.qrReveal))
            Layout.preferredHeight: Math.round(qrCard.implicitHeight * root.qrReveal)
            clip: true

            Rectangle {
                id: qrCard
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                implicitHeight: qrCol.implicitHeight + 20
                height: implicitHeight
                opacity: root.qrReveal
                radius: Config.cornerRadius
                color: Theme.surface_variant
                border.width: 1
                border.color: Theme.alpha(Theme.primary, 0.55)

                ColumnLayout {
                    id: qrCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 10
                    spacing: 8

                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            Layout.fillWidth: true
                            text: root.qrLoading ? "Generating QR code…" : ("Share Wi-Fi · " + (root.qrSsid || WifiState.ssid))
                            elide: Text.ElideRight
                            font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true
                            color: Theme.foreground
                        }
                        Text {
                            text: "󰅖"
                            color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 12
                            MouseArea { anchors.fill: parent; anchors.margins: -4; cursorShape: Qt.PointingHandCursor; onClicked: root.qrOpen = false }
                        }
                    }

                    // Constant-height 124px body prevents mid-animation height jumps while QR loads
                    Item {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 124

                        Text {
                            visible: root.qrError.length > 0 && !root.qrLoading
                            anchors.centerIn: parent
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.WordWrap
                            text: root.qrError
                            color: Theme.error
                            font.family: Theme.fontFamily; font.pixelSize: 11
                        }

                        RowLayout {
                            visible: root.qrError.length === 0 || root.qrLoading
                            anchors.fill: parent
                            spacing: 12

                            Rectangle {
                                Layout.preferredWidth: 124
                                Layout.preferredHeight: 124
                                radius: Config.cornerRadius
                                color: root.qrSvgUri.length > 0 && !root.qrLoading ? "#ffffff" : Theme.surface
                                border.width: 1
                                border.color: Theme.outline_variant
                                Behavior on color { ColorAnimation { duration: 140 } }

                                Text {
                                    anchors.centerIn: parent
                                    visible: root.qrLoading || root.qrSvgUri.length === 0
                                    text: "󰐲"
                                    color: Theme.outline
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 28
                                }

                                Image {
                                    anchors.fill: parent
                                    anchors.margins: 4
                                    asynchronous: true
                                    source: root.qrSvgUri
                                    sourceSize: Qt.size(160, 160)
                                    smooth: false
                                    fillMode: Image.PreserveAspectFit
                                    opacity: (!root.qrLoading && status === Image.Ready) ? 1.0 : 0.0
                                    Behavior on opacity { NumberAnimation { duration: 140 } }
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                Layout.alignment: Qt.AlignVCenter
                                spacing: 6

                                Text {
                                    Layout.fillWidth: true
                                    wrapMode: Text.WordWrap
                                    text: root.qrLoading
                                          ? "Preparing Wi-Fi credentials…"
                                          : "Scan with a phone camera to join automatically."
                                    color: Theme.on_surface_variant
                                    font.family: Theme.fontFamily; font.pixelSize: 10
                                }

                                RowLayout {
                                    visible: !root.qrLoading && root.qrPassword.length > 0
                                    Layout.fillWidth: true
                                    spacing: 4

                                    Text {
                                        Layout.fillWidth: true
                                        elide: Text.ElideRight
                                        text: root.qrShowPass ? root.qrPassword : "••••••••••••"
                                        color: Theme.foreground
                                        font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true
                                    }
                                    Rectangle {
                                        width: 24; height: 24; radius: Config.cornerRadius
                                        color: qrPeekM.containsMouse ? Theme.surface : "transparent"
                                        border.width: 1; border.color: Theme.outline_variant
                                        Text { anchors.centerIn: parent; text: root.qrShowPass ? "󰈉" : "󰈈"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 12 }
                                        MouseArea { id: qrPeekM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.qrShowPass = !root.qrShowPass }
                                    }
                                    Rectangle {
                                        width: 24; height: 24; radius: Config.cornerRadius
                                        color: qrCopyM.containsMouse ? Theme.primary : Theme.surface
                                        border.width: 1; border.color: qrCopyM.containsMouse ? Theme.primary : Theme.outline_variant
                                        Text { anchors.centerIn: parent; text: "󰆏"; color: qrCopyM.containsMouse ? Theme.on_primary : Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 11 }
                                        MouseArea {
                                            id: qrCopyM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onClicked: root.copyWifiPassword(root.qrPassword)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        SectionLabel {
            title: "AVAILABLE NETWORKS"
            detail: WifiState.networks.length + " found"
        }

        ListView {
            id: netList
            Layout.fillWidth: true
            Layout.preferredHeight: Math.min(200, Math.max(52, contentHeight))
            clip: true
            spacing: 4
            model: netModel
            boundsBehavior: Flickable.StopAtBounds
            interactive: contentHeight > height

            delegate: Rectangle {
                id: row
                required property var modelData
                readonly property var net: modelData
                readonly property bool isPrompt: root.promptNet === net
                readonly property bool armedForget: !!net && root.confirmForgetSsid === net.name

                width: ListView.view.width - (netList.interactive ? 6 : 0)
                height: 50
                radius: Config.cornerRadius
                color: rowMouse.containsMouse ? Theme.surface_variant
                     : (isPrompt ? Theme.alpha(Theme.primary, 0.12)
                     : (net && net.connected ? Theme.alpha(Theme.primary, 0.08) : "transparent"))
                border.color: isPrompt ? Theme.primary : "transparent"
                border.width: 1

                MouseArea {
                    id: rowMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    z: 0
                    onClicked: root.connectTo(row.net)
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    spacing: 10
                    z: 1

                    Text {
                        Layout.preferredWidth: 20
                        horizontalAlignment: Text.AlignHCenter
                        text: WifiState.signalGlyph(row.net ? row.net.signalStrength : 0)
                        font.family: Theme.fontFamily
                        font.pixelSize: 16
                        color: (row.net && row.net.connected) ? Theme.primary : Theme.foreground
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2

                        Text {
                            Layout.fillWidth: true
                            text: row.net ? row.net.name : ""
                            elide: Text.ElideRight
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall + 1
                            font.bold: !!row.net && row.net.connected
                            color: (row.net && row.net.connected) ? Theme.primary : Theme.foreground
                        }

                        Text {
                            Layout.fillWidth: true
                            text: {
                                if (!row.net) return "";
                                if (row.armedForget) return "Click Forget again to remove";
                                if (row.net.stateChanging) return "Connecting…";
                                if (row.net.connected) return "Connected";
                                if (row.net.known) return "Saved";
                                return WifiState.securityLabel(row.net);
                            }
                            elide: Text.ElideRight
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            color: row.armedForget ? Theme.error : Theme.on_surface_variant
                        }
                    }

                    Rectangle {
                        visible: !!row.net && row.net.known
                        Layout.preferredWidth: row.armedForget ? 50 : 24
                        Layout.preferredHeight: 24
                        radius: Config.cornerRadius
                        color: row.armedForget ? Theme.error
                             : (fgtM.containsMouse ? Theme.alpha(Theme.error, 0.18) : "transparent")
                        border.width: (row.armedForget || fgtM.containsMouse) ? 1 : 0
                        border.color: Theme.error

                        Text {
                            anchors.centerIn: parent
                            text: row.armedForget ? "Forget" : "󰆴"
                            font.family: Theme.fontFamily
                            font.pixelSize: row.armedForget ? 9 : 12
                            font.bold: row.armedForget
                            color: row.armedForget ? Theme.on_primary
                                 : (fgtM.containsMouse ? Theme.error : Theme.outline)
                        }

                        MouseArea {
                            id: fgtM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (!row.net) return;
                                const nm = String(row.net.name || "");
                                if (row.armedForget) {
                                    root.confirmForgetSsid = "";
                                    forgetConfirmTimer.stop();
                                    WifiState.forgetNetwork(nm);
                                    root.setStatus("Forgot saved network " + nm, false);
                                } else {
                                    root.confirmForgetSsid = nm;
                                    forgetConfirmTimer.restart();
                                }
                            }
                        }
                    }

                    Text {
                        visible: !!row.net && !WifiState.isOpen(row.net)
                        text: "󰌾"
                        font.family: Theme.fontFamily
                        font.pixelSize: 13
                        color: Theme.outline
                    }
                }
            }
        }

        Text {
            Layout.fillWidth: true
            visible: WifiState.networks.length === 0
            horizontalAlignment: Text.AlignHCenter
            text: "No networks found. Try the rescan button."
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            color: Theme.on_surface_variant
        }
    }
}
