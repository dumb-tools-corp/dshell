import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Mpris
import Quickshell.Services.Pam
import ".."

// Windows 11-inspired two-stage Wayland session lockscreen (ext-session-lock-v1 + PAM):
//   Stage 1 (Curtain): Full crisp wallpaper, upper-center bold clock & date, bottom-right
//                      status icons, and optional Now Playing media card. Click, swipe up,
//                      or start typing any key to smoothly lift the curtain.
//   Stage 2 (Sign-In): Blurred wallpaper, centered circular avatar, username, Fluent
//                      bottom-accent password box with peek toggle & submit arrow, and
//                      a Windows-style bottom-right power popup menu.
//
// IPC:
//   qs ipc call lockscreen lock
//   qs ipc call lockscreen isLocked
//   qs ipc call lockscreen testPam
Scope {
    id: root

    readonly property string userName: Quickshell.env("USER") || "user"
    readonly property string displayName: userName.length > 0 ? (userName.charAt(0).toUpperCase() + userName.slice(1)) : "User"
    readonly property string avatarPath: {
        const home = Quickshell.env("HOME") || "";
        return home.length > 0 ? ("file://" + home + "/.face") : "";
    }

    property string wallpaperUrl: ""
    property bool signInOpen: false
    property bool showPassword: false
    property bool powerMenuOpen: false
    property string confirmPowerAction: ""

    property string passwordText: ""
    property string pendingPassword: ""
    property string statusMessage: ""
    property bool statusIsError: false
    property bool authenticating: false
    property bool capsLockOn: false
    property int shakeNonce: 0
    property int focusNonce: 0
    property date now: new Date()

    // Safe PAM status check (never submits credentials to PAM or triggers pam_faillock)
    property string lastPamProbeResult: ""

    readonly property var activePlayer: {
        if (!Mpris.players || !Mpris.players.values || Mpris.players.values.length === 0) return null;
        for (let i = 0; i < Mpris.players.values.length; i++) {
            const p = Mpris.players.values[i];
            if (p && p.isPlaying) return p;
        }
        return Mpris.players.values[0];
    }
    readonly property bool hasMedia: !!activePlayer && !!activePlayer.trackTitle && activePlayer.trackTitle.length > 0

    readonly property string netIcon: WifiState.networkIcon
    readonly property string netLabel: WifiState.primaryLabel
    readonly property bool netConnected: WifiState.wiredConnected || (WifiState.wifiOn && WifiState.ssid.length > 0)
    readonly property int unreadNotifications: (ShellState.notificationDaemon && ShellState.notificationDaemon.unreadCount > 0)
        ? ShellState.notificationDaemon.unreadCount
        : 0
    readonly property string nextEventText: CalendarService.nextEventSummary

    function lock() {
        if (sessionLock.locked) return;
        if (pam.active) pam.abort();
        root.signInOpen = false;
        root.showPassword = false;
        root.powerMenuOpen = false;
        root.confirmPowerAction = "";
        root.passwordText = "";
        root.pendingPassword = "";
        root.statusMessage = "";
        root.statusIsError = false;
        root.authenticating = false;
        root.now = new Date();
        refreshWallpaper();
        refreshCapsLock();
        sessionLock.locked = true;
    }

    function openSignIn(initialChar) {
        if (!root.signInOpen) {
            root.signInOpen = true;
            root.powerMenuOpen = false;
            root.confirmPowerAction = "";
            refreshCapsLock();
        }
        if (initialChar && initialChar.length > 0) {
            root.passwordText = root.passwordText + initialChar;
            root.statusIsError = false;
            root.statusMessage = "";
        }
        root.focusNonce++;
        curtainIdleTimer.restart();
    }

    function returnToCurtain() {
        if (root.authenticating) return;
        root.signInOpen = false;
        root.showPassword = false;
        root.powerMenuOpen = false;
        root.confirmPowerAction = "";
        root.passwordText = "";
        root.statusMessage = "";
        root.statusIsError = false;
        curtainIdleTimer.stop();
        root.focusNonce++;
    }

    function submitPassword() {
        if (root.authenticating) return;
        if (root.passwordText.length === 0) return;

        curtainIdleTimer.stop();
        root.pendingPassword = root.passwordText;
        root.authenticating = true;
        root.statusMessage = "Authenticating…";
        root.statusIsError = false;

        if (pam.active) {
            if (pam.responseRequired) {
                const pw = root.pendingPassword;
                root.pendingPassword = "";
                pam.respond(pw);
            }
            return;
        }

        if (!pam.start()) {
            root.authenticating = false;
            root.pendingPassword = "";
            root.statusMessage = "Authentication service unavailable";
            root.statusIsError = true;
            root.shakeNonce++;
        }
    }

    function runPamProbe() {
        const state = sessionLock.locked ? "locked"
            : (root.authenticating ? "authenticating"
            : (pam.active ? "pam_active" : "ready"));
        const summary = "ok:" + state + ":config=" + pam.config + ":user=" + root.userName;
        root.lastPamProbeResult = summary;
        return summary;
    }

    function triggerPowerAction(action) {
        if (root.confirmPowerAction !== action) {
            root.confirmPowerAction = action;
            powerConfirmReset.restart();
            return;
        }
        root.powerMenuOpen = false;
        root.confirmPowerAction = "";
        powerConfirmReset.stop();
        if (action === "sleep") Quickshell.execDetached([Quickshell.shellPath("scripts/graceful_sleep.sh"), "--force"]);
        else if (action === "reboot") Quickshell.execDetached(["systemctl", "reboot"]);
        else if (action === "poweroff") Quickshell.execDetached(["systemctl", "poweroff"]);
    }

    function refreshWallpaper() {
        if (!wallpaperProc.running) wallpaperProc.running = true;
    }

    function refreshCapsLock() {
        if (!capsProc.running) capsProc.running = true;
    }

    Process {
        id: wallpaperProc
        command: ["awww", "query"]
        stdout: StdioCollector {
            onStreamFinished: {
                const m = text.match(/image:\s*([^\r\n]+)/);
                if (m && m[1]) {
                    const p = m[1].trim();
                    if (p.length > 0) root.wallpaperUrl = p.startsWith("file://") ? p : ("file://" + p);
                }
            }
        }
    }

    Process {
        id: capsProc
        command: ["sh", "-c", "cat /sys/class/leds/*::capslock/brightness 2>/dev/null | grep -q '^1$' && echo 1 || echo 0"]
        stdout: StdioCollector {
            onStreamFinished: {
                const on = (text.trim() === "1");
                root.capsLockOn = on;
                ShellState.capsLockOn = on;
            }
        }
    }

    Connections {
        target: ShellState
        function onCapsLockOnChanged() {
            root.capsLockOn = ShellState.capsLockOn;
        }
    }

    Timer {
        id: clockTimer
        interval: 1000
        repeat: true
        running: sessionLock.locked
        onTriggered: root.now = new Date()
    }

    // Like Windows 11, return to the clean wallpaper curtain after 30s idle with empty input
    Timer {
        id: curtainIdleTimer
        interval: 30000
        repeat: false
        onTriggered: {
            if (sessionLock.locked && root.signInOpen && !root.authenticating && root.passwordText.length === 0 && !root.powerMenuOpen) {
                root.returnToCurtain();
            }
        }
    }

    Timer {
        id: powerConfirmReset
        interval: 3500
        repeat: false
        onTriggered: root.confirmPowerAction = ""
    }

    Component.onCompleted: refreshWallpaper()

    // PAM authentication context using standard Arch /etc/pam.d/login
    PamContext {
        id: pam
        config: "login"
        user: root.userName

        onPamMessage: {
            if (pam.responseRequired && root.pendingPassword.length > 0) {
                const pw = root.pendingPassword;
                root.pendingPassword = "";
                pam.respond(pw);
            } else if (pam.message && pam.message.length > 0 && pam.messageIsError) {
                root.statusMessage = pam.message;
                root.statusIsError = true;
            }
        }

        onResponseRequiredChanged: {
            if (pam.responseRequired && root.pendingPassword.length > 0) {
                const pw = root.pendingPassword;
                root.pendingPassword = "";
                pam.respond(pw);
            }
        }

        onCompleted: (result) => {
            root.authenticating = false;
            root.pendingPassword = "";

            if (result === PamResult.Success) {
                root.passwordText = "";
                root.statusMessage = "Welcome";
                root.statusIsError = false;
                root.signInOpen = false;
                root.powerMenuOpen = false;
                root.confirmPowerAction = "";
                curtainIdleTimer.stop();
                sessionLock.locked = false;
            } else {
                root.passwordText = "";
                root.statusIsError = true;
                if (result === PamResult.MaxTries) {
                    root.statusMessage = "Too many failed attempts. Please wait.";
                } else if (pam.message && pam.message.length > 0 && pam.messageIsError) {
                    root.statusMessage = pam.message;
                } else {
                    root.statusMessage = "The password is incorrect. Try again.";
                }
                root.shakeNonce++;
                curtainIdleTimer.restart();
            }
        }

        onError: (err) => {
            root.authenticating = false;
            root.pendingPassword = "";
            root.passwordText = "";
            root.statusIsError = true;
            root.statusMessage = "PAM error: " + PamError.toString(err);
            root.shakeNonce++;
        }
    }

    WlSessionLock {
        id: sessionLock
        locked: false
        onLockedChanged: ShellState.screenLocked = locked

        WlSessionLockSurface {
            id: surface
            color: Theme.background

            FocusScope {
                id: container
                anchors.fill: parent
                focus: true
                opacity: 0

                function syncFocus() {
                    if (root.signInOpen) passInput.forceActiveFocus();
                    else curtainKeys.forceActiveFocus();
                }

                Component.onCompleted: {
                    fadeInAnim.start();
                    Qt.callLater(syncFocus);
                }

                Connections {
                    target: root
                    function onFocusNonceChanged() { Qt.callLater(container.syncFocus); }
                    function onSignInOpenChanged() { Qt.callLater(container.syncFocus); }
                }

                NumberAnimation {
                    id: fadeInAnim
                    target: container
                    property: "opacity"
                    from: 0
                    to: 1
                    duration: 220
                    easing.type: Easing.OutCubic
                }

                // ---- Wallpaper Layer (Crisp on Curtain -> Frosted Blur on Sign-In)
                Rectangle {
                    anchors.fill: parent
                    color: Theme.background
                }

                Image {
                    id: wpImage
                    anchors.fill: parent
                    source: root.wallpaperUrl
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    cache: false
                    sourceSize: Qt.size(Math.max(1, Math.round(container.width)), Math.max(1, Math.round(container.height)))
                    smooth: true
                    visible: false
                }

                MultiEffect {
                    anchors.fill: parent
                    scale: root.signInOpen ? 1.06 : 1.0
                    source: wpImage
                    visible: wpImage.status === Image.Ready
                    blurEnabled: true
                    blurMax: 52
                    blur: root.signInOpen ? 0.72 : 0.0
                    brightness: root.signInOpen ? -0.18 : -0.04

                    Behavior on blur { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }
                    Behavior on scale { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
                    Behavior on brightness { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }
                }

                // Subtle vignette for crisp legibility on both light & dark wallpapers
                Rectangle {
                    anchors.fill: parent
                    opacity: root.signInOpen ? 1.0 : 0.65
                    Behavior on opacity { NumberAnimation { duration: 260 } }
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: Qt.rgba(0, 0, 0, root.signInOpen ? 0.42 : 0.34) }
                        GradientStop { position: 0.5; color: Qt.rgba(0, 0, 0, root.signInOpen ? 0.34 : 0.08) }
                        GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, root.signInOpen ? 0.58 : 0.45) }
                    }
                }

                // =============================================================
                // STAGE 1: WINDOWS 11 CURTAIN (Crisp wallpaper + Upper Clock)
                // =============================================================
                Item {
                    id: curtainLayer
                    anchors.fill: parent
                    y: root.signInOpen ? -height * 0.22 : 0
                    opacity: root.signInOpen ? 0.0 : 1.0
                    visible: opacity > 0.01

                    Behavior on y { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }
                    Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

                    // Captures ANY key press on the curtain to seamlessly slide up into Sign-In
                    Item {
                        id: curtainKeys
                        focus: !root.signInOpen
                        Keys.onPressed: (ev) => {
                            if (ev.key === Qt.Key_CapsLock) {
                                capsDelayCurtain.restart();
                                return;
                            }
                            if (ev.key === Qt.Key_Shift || ev.key === Qt.Key_Control || ev.key === Qt.Key_Alt || ev.key === Qt.Key_Meta) {
                                return;
                            }
                            const isPrintable = ev.text && ev.text.length === 1
                                                && ev.key !== Qt.Key_Return && ev.key !== Qt.Key_Enter
                                                && ev.key !== Qt.Key_Space && ev.key !== Qt.Key_Escape
                                                && ev.key !== Qt.Key_Tab && ev.key !== Qt.Key_Backspace;
                            root.openSignIn(isPrintable ? ev.text : "");
                            ev.accepted = true;
                        }
                    }

                    Timer {
                        id: capsDelayCurtain
                        interval: 60
                        repeat: false
                        onTriggered: root.refreshCapsLock()
                    }

                    // Click or swipe upward anywhere on curtain to lift it
                    MouseArea {
                        anchors.fill: parent
                        property real pressY: 0
                        onPressed: (m) => { pressY = m.y; }
                        onReleased: (m) => {
                            if ((pressY - m.y) > 24 || Math.abs(pressY - m.y) < 12) {
                                root.openSignIn("");
                            }
                        }
                    }

                    // Iconic Windows 11 Upper-Center Clock & Date
                    Column {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: Math.round(parent.height * 0.14)
                        spacing: 6

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: Qt.formatTime(root.now, "HH:mm")
                            font.family: Theme.fontFamily
                            font.pixelSize: 108
                            font.bold: true
                            font.letterSpacing: -3
                            color: "#ffffff"
                            style: Text.Raised
                            styleColor: Qt.rgba(0, 0, 0, 0.45)
                        }

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: Qt.formatDate(root.now, "dddd, d MMMM")
                            font.family: Theme.fontFamily
                            font.pixelSize: 21
                            font.weight: Font.Medium
                            color: Qt.rgba(1, 1, 1, 0.92)
                            style: Text.Raised
                            styleColor: Qt.rgba(0, 0, 0, 0.45)
                        }

                        // At-a-glance curtain info (Next Calendar Event + Privacy-safe Unread Pill)
                        Row {
                            anchors.horizontalCenter: parent.horizontalCenter
                            visible: !Config.lockScreenPrivacy && (root.nextEventText.length > 0 || root.unreadNotifications > 0)
                            spacing: 10
                            topPadding: 10

                            Rectangle {
                                visible: !Config.lockScreenPrivacy && root.nextEventText.length > 0
                                height: 30
                                width: Math.min(440, evRow.implicitWidth + 22)
                                radius: Config.cornerRadius > 0 ? Config.cornerRadius : 15
                                color: Qt.rgba(0, 0, 0, 0.36)
                                border.width: 1
                                border.color: Qt.rgba(1, 1, 1, 0.16)

                                Row {
                                    id: evRow
                                    anchors.centerIn: parent
                                    spacing: 7
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: "󰃭"
                                        font.family: Theme.fontFamily; font.pixelSize: 13
                                        color: Theme.primary
                                    }
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: Math.min(390, implicitWidth)
                                        text: root.nextEventText
                                        elide: Text.ElideRight
                                        font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.Medium
                                        color: Qt.rgba(1, 1, 1, 0.94)
                                    }
                                }
                            }

                            Rectangle {
                                visible: !Config.lockScreenPrivacy && root.unreadNotifications > 0
                                height: 30
                                width: unreadRow.implicitWidth + 20
                                radius: Config.cornerRadius > 0 ? Config.cornerRadius : 15
                                color: Qt.rgba(0, 0, 0, 0.36)
                                border.width: 1
                                border.color: Qt.rgba(1, 1, 1, 0.16)

                                Row {
                                    id: unreadRow
                                    anchors.centerIn: parent
                                    spacing: 6
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: "󰂚"
                                        font.family: Theme.fontFamily; font.pixelSize: 13
                                        color: Theme.secondary
                                    }
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: root.unreadNotifications + " unread"
                                        font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.Medium
                                        color: Qt.rgba(1, 1, 1, 0.94)
                                    }
                                }
                            }
                        }
                    }

                    // Bottom-center subtle unlock cue
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 32
                        text: "Click or press any key to unlock"
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        color: Qt.rgba(1, 1, 1, 0.72)
                        style: Text.Raised
                        styleColor: Qt.rgba(0, 0, 0, 0.45)
                    }
                }

                // =============================================================
                // STAGE 2: WINDOWS 11 SIGN-IN SCREEN (Avatar + Fluent Input)
                // =============================================================
                Item {
                    id: signInLayer
                    anchors.fill: parent
                    opacity: root.signInOpen ? 1.0 : 0.0
                    scale: root.signInOpen ? 1.0 : 0.96
                    visible: opacity > 0.01

                    Behavior on opacity { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
                    Behavior on scale { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }

                    MouseArea {
                        anchors.fill: parent
                        onClicked: {
                            root.powerMenuOpen = false;
                            root.confirmPowerAction = "";
                            passInput.forceActiveFocus();
                            curtainIdleTimer.restart();
                        }
                    }

                    Column {
                        anchors.centerIn: parent
                        anchors.verticalCenterOffset: -18
                        spacing: 16
                        width: 320

                        // Circular Windows 11 User Avatar
                        Rectangle {
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: 128
                            height: 128
                            radius: Config.cornerRadius
                            color: Theme.alpha(Theme.surface, 0.72)
                            border.width: 2
                            border.color: Qt.rgba(1, 1, 1, 0.22)
                            clip: true

                            Image {
                                id: avatarImg
                                anchors.fill: parent
                                source: root.avatarPath
                                sourceSize: Qt.size(128, 128)
                                fillMode: Image.PreserveAspectCrop
                                visible: status === Image.Ready
                            }

                            Column {
                                anchors.centerIn: parent
                                visible: avatarImg.status !== Image.Ready
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: "󰀄"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 58
                                    color: Qt.rgba(1, 1, 1, 0.85)
                                }
                            }
                        }

                        // Username
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: root.displayName
                            font.family: Theme.fontFamily
                            font.pixelSize: 28
                            font.weight: Font.DemiBold
                            color: "#ffffff"
                            style: Text.Raised
                            styleColor: Qt.rgba(0, 0, 0, 0.45)
                        }

                        // Spacer
                        Item { width: 1; height: 4 }

                        // Windows 11 Fluent Password Input Box (bottom accent bar + peek + submit)
                        Item {
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: 304
                            height: 42

                            Rectangle {
                                id: inputBox
                                width: parent.width
                                height: parent.height
                                x: 0
                                radius: Config.cornerRadius
                                color: Theme.alpha(Theme.surface, 0.88)
                                border.width: 1
                                border.color: Qt.rgba(1, 1, 1, 0.16)
                                clip: true

                                SequentialAnimation {
                                    id: shakeAnim
                                    NumberAnimation { target: inputBox; property: "x"; to: -10; duration: 45; easing.type: Easing.InOutQuad }
                                    NumberAnimation { target: inputBox; property: "x"; to: 10;  duration: 60; easing.type: Easing.InOutQuad }
                                    NumberAnimation { target: inputBox; property: "x"; to: -7;  duration: 55; easing.type: Easing.InOutQuad }
                                    NumberAnimation { target: inputBox; property: "x"; to: 5;   duration: 50; easing.type: Easing.InOutQuad }
                                    NumberAnimation { target: inputBox; property: "x"; to: 0;   duration: 45; easing.type: Easing.OutQuad }
                                }

                                Connections {
                                    target: root
                                    function onShakeNonceChanged() {
                                        shakeAnim.restart();
                                        passInput.forceActiveFocus();
                                    }
                                }

                                // Fluent bottom accent line
                                Rectangle {
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.bottom: parent.bottom
                                    height: 2
                                    color: root.statusIsError ? Theme.error
                                         : (passInput.activeFocus ? Theme.primary : Theme.outline)
                                    Behavior on color { ColorAnimation { duration: 120 } }
                                }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 12
                                    anchors.rightMargin: 4
                                    anchors.bottomMargin: 2
                                    spacing: 4

                                    Item {
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true

                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            anchors.left: parent.left
                                            anchors.right: parent.right
                                            visible: passInput.text.length === 0
                                            text: root.authenticating ? "Signing in…" : "Password"
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.fontSize
                                            color: Theme.on_surface_variant
                                            elide: Text.ElideRight
                                        }

                                        TextInput {
                                            id: passInput
                                            anchors.fill: parent
                                            verticalAlignment: Text.AlignVCenter
                                            focus: root.signInOpen
                                            enabled: !root.authenticating
                                            echoMode: root.showPassword ? TextInput.Normal : TextInput.Password
                                            passwordCharacter: "•"
                                            passwordMaskDelay: 0
                                            color: Theme.foreground
                                            selectionColor: Theme.primary
                                            selectedTextColor: Theme.on_primary
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.fontSize + 1
                                            clip: true

                                            Component.onCompleted: {
                                                if (text !== root.passwordText) {
                                                    text = root.passwordText;
                                                    cursorPosition = text.length;
                                                }
                                            }

                                            Connections {
                                                target: root
                                                function onPasswordTextChanged() {
                                                    if (passInput.text !== root.passwordText) {
                                                        passInput.text = root.passwordText;
                                                        passInput.cursorPosition = passInput.text.length;
                                                    }
                                                }
                                            }

                                            onTextEdited: {
                                                root.passwordText = text;
                                                curtainIdleTimer.restart();
                                                if (root.statusIsError) {
                                                    root.statusIsError = false;
                                                    root.statusMessage = "";
                                                }
                                            }

                                            onAccepted: root.submitPassword()

                                            Keys.onPressed: (ev) => {
                                                curtainIdleTimer.restart();
                                                if (ev.key === Qt.Key_CapsLock) {
                                                    capsDelaySignIn.restart();
                                                } else if (ev.key === Qt.Key_Escape) {
                                                    if (root.powerMenuOpen) {
                                                        root.powerMenuOpen = false;
                                                        root.confirmPowerAction = "";
                                                    } else if (root.passwordText.length > 0) {
                                                        root.passwordText = "";
                                                        root.statusMessage = "";
                                                        root.statusIsError = false;
                                                    } else {
                                                        root.returnToCurtain();
                                                    }
                                                    ev.accepted = true;
                                                }
                                            }
                                        }

                                        Timer {
                                            id: capsDelaySignIn
                                            interval: 60
                                            repeat: false
                                            onTriggered: root.refreshCapsLock()
                                        }
                                    }

                                    // Show/Hide password peek button
                                    Rectangle {
                                        visible: root.passwordText.length > 0 && !root.authenticating
                                        Layout.preferredWidth: 30
                                        Layout.preferredHeight: 30
                                        radius: Config.cornerRadius
                                        color: eyeM.containsMouse ? Theme.alpha(Theme.foreground, 0.10) : "transparent"
                                        Text {
                                            anchors.centerIn: parent
                                            text: root.showPassword ? "󰈉" : "󰈈"
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 14
                                            color: Theme.on_surface_variant
                                        }
                                        MouseArea {
                                            id: eyeM
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onPressed: root.showPassword = true
                                            onReleased: { root.showPassword = false; passInput.forceActiveFocus(); }
                                            onCanceled: root.showPassword = false
                                        }
                                    }

                                    // Submit arrow button
                                    Rectangle {
                                        Layout.preferredWidth: 32
                                        Layout.preferredHeight: 32
                                        radius: Config.cornerRadius
                                        color: (root.passwordText.length > 0 && !root.authenticating)
                                               ? (subM.containsMouse ? Qt.lighter(Theme.primary, 1.12) : Theme.primary)
                                               : (subM.containsMouse ? Theme.alpha(Theme.foreground, 0.10) : "transparent")
                                        Behavior on color { ColorAnimation { duration: 120 } }

                                        Text {
                                            anchors.centerIn: parent
                                            text: root.authenticating ? "󰔟" : "󰁔"
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 15
                                            font.bold: true
                                            color: (root.passwordText.length > 0 && !root.authenticating)
                                                   ? Theme.on_primary
                                                   : Theme.on_surface_variant
                                        }
                                        MouseArea {
                                            id: subM
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: root.submitPassword()
                                        }
                                    }
                                }
                            }
                        }

                        // Caps Lock + Error / Welcome Feedback
                        Column {
                            anchors.horizontalCenter: parent.horizontalCenter
                            spacing: 4
                            width: 304

                            Text {
                                visible: root.capsLockOn
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: "󰪛  Caps Lock is on"
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                font.bold: true
                                color: Theme.warning
                            }

                            Text {
                                visible: root.statusMessage.length > 0
                                width: parent.width
                                horizontalAlignment: Text.AlignHCenter
                                wrapMode: Text.Wrap
                                text: root.statusMessage
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeSmall
                                font.bold: root.statusIsError
                                color: root.statusIsError ? Theme.error : "#ffffff"
                            }
                        }
                    }
                }

                // =============================================================
                // SHARED BOTTOM-LEFT NOW PLAYING MEDIA CARD (Curtain + Sign-In)
                // =============================================================
                Rectangle {
                    visible: !Config.lockScreenPrivacy && root.hasMedia
                    anchors.left: parent.left
                    anchors.bottom: parent.bottom
                    anchors.leftMargin: 28
                    anchors.bottomMargin: 24
                    width: 320
                    height: 64
                    radius: Config.cornerRadius
                    color: Theme.alpha(Theme.surface, root.signInOpen ? 0.80 : 0.72)
                    border.width: 1
                    border.color: Qt.rgba(1, 1, 1, 0.14)

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 10

                        Rectangle {
                            Layout.preferredWidth: 44
                            Layout.preferredHeight: 44
                            radius: Config.cornerRadius
                            color: Theme.surface_variant
                            clip: true

                            Image {
                                anchors.fill: parent
                                source: (root.activePlayer && root.activePlayer.trackArtUrl) ? root.activePlayer.trackArtUrl : ""
                                sourceSize: Qt.size(44, 44)
                                fillMode: Image.PreserveAspectCrop
                                visible: status === Image.Ready
                            }
                            Text {
                                anchors.centerIn: parent
                                visible: !(root.activePlayer && root.activePlayer.trackArtUrl)
                                text: "󰝚"
                                font.family: Theme.fontFamily; font.pixelSize: 18; color: Theme.primary
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2
                            Text {
                                Layout.fillWidth: true
                                text: root.activePlayer ? (root.activePlayer.trackTitle || "") : ""
                                elide: Text.ElideRight
                                font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true
                                color: Theme.foreground
                            }
                            Text {
                                Layout.fillWidth: true
                                text: root.activePlayer ? (root.activePlayer.trackArtist || root.activePlayer.identity || "") : ""
                                elide: Text.ElideRight
                                font.family: Theme.fontFamily; font.pixelSize: 10
                                color: Theme.on_surface_variant
                            }
                        }

                        Row {
                            spacing: 2
                            Rectangle {
                                width: 26; height: 26; radius: Config.cornerRadius; color: cpM.containsMouse ? Theme.surface_variant : "transparent"
                                Text { anchors.centerIn: parent; text: "󰒮"; font.family: Theme.fontFamily; font.pixelSize: 13; color: Theme.foreground }
                                MouseArea { id: cpM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: if (root.activePlayer) root.activePlayer.previous() }
                            }
                            Rectangle {
                                width: 28; height: 28; radius: Config.cornerRadius; color: ctM.containsMouse ? Theme.primary : Theme.alpha(Theme.primary, 0.25)
                                Text { anchors.centerIn: parent; text: (root.activePlayer && root.activePlayer.isPlaying) ? "󰏤" : "󰐊"; font.family: Theme.fontFamily; font.pixelSize: 13; color: Theme.foreground }
                                MouseArea { id: ctM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: if (root.activePlayer) root.activePlayer.togglePlaying() }
                            }
                            Rectangle {
                                width: 26; height: 26; radius: Config.cornerRadius; color: cnM.containsMouse ? Theme.surface_variant : "transparent"
                                Text { anchors.centerIn: parent; text: "󰒭"; font.family: Theme.fontFamily; font.pixelSize: 13; color: Theme.foreground }
                                MouseArea { id: cnM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: if (root.activePlayer) root.activePlayer.next() }
                            }
                        }
                    }
                }

                // =============================================================
                // SHARED BOTTOM-RIGHT WINDOWS 11 UTILITY STRIP
                // =============================================================
                Item {
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.rightMargin: 28
                    anchors.bottomMargin: 24
                    width: utilRow.implicitWidth
                    height: utilRow.implicitHeight

                    // Upward Windows 11 Power Menu Popover
                    Rectangle {
                        visible: root.signInOpen && root.powerMenuOpen
                        anchors.right: parent.right
                        anchors.bottom: utilRow.top
                        anchors.bottomMargin: 8
                        width: 176
                        implicitHeight: pmCol.implicitHeight + 12
                        radius: Config.cornerRadius
                        color: Theme.alpha(Theme.surface, 0.94)
                        border.width: 1
                        border.color: Theme.outline_variant

                        ColumnLayout {
                            id: pmCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: 6
                            spacing: 2

                            Repeater {
                                model: [
                                    { id: "sleep",    glyph: "󰤄", label: "Sleep",     danger: false },
                                    { id: "reboot",   glyph: "󰑐", label: "Restart",   danger: true  },
                                    { id: "poweroff", glyph: "󰐥", label: "Shut down", danger: true  }
                                ]
                                delegate: Rectangle {
                                    id: pmItem
                                    required property var modelData
                                    readonly property bool armed: root.confirmPowerAction === modelData.id
                                    Layout.fillWidth: true
                                    height: 34
                                    radius: Config.cornerRadius
                                    color: armed ? Theme.error
                                         : (pmM.containsMouse ? Theme.surface_variant : "transparent")

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 10
                                        anchors.rightMargin: 10
                                        spacing: 10
                                        Text {
                                            text: pmItem.modelData.glyph
                                            font.family: Theme.fontFamily; font.pixelSize: 14
                                            color: pmItem.armed ? Theme.on_primary : (pmItem.modelData.danger && pmM.containsMouse ? Theme.error : Theme.foreground)
                                        }
                                        Text {
                                            Layout.fillWidth: true
                                            text: pmItem.armed ? ("Confirm " + pmItem.modelData.label) : pmItem.modelData.label
                                            font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall
                                            font.bold: pmItem.armed
                                            color: pmItem.armed ? Theme.on_primary : Theme.foreground
                                        }
                                    }

                                    MouseArea {
                                        id: pmM
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.triggerPowerAction(pmItem.modelData.id)
                                    }
                                }
                            }
                        }
                    }

                    Row {
                        id: utilRow
                        spacing: 10

                        // Network indicator (supports wired Ethernet + Wi-Fi + VPN via WifiState)
                        Rectangle {
                            height: 36
                            width: netUtilRow.implicitWidth + 18
                            radius: Config.cornerRadius
                            color: Qt.rgba(0, 0, 0, root.signInOpen ? 0.34 : 0.26)
                            Row {
                                id: netUtilRow
                                anchors.centerIn: parent
                                spacing: 6
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: root.netIcon
                                    font.family: Theme.fontFamily; font.pixelSize: 15
                                    color: "#ffffff"
                                }
                                Text {
                                    visible: !Config.lockScreenPrivacy && root.signInOpen && root.netConnected && root.netLabel.length > 0
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: root.netLabel
                                    font.family: Theme.fontFamily; font.pixelSize: 11
                                    color: Qt.rgba(1, 1, 1, 0.88)
                                }
                            }
                        }

                        // Battery indicator
                        Rectangle {
                            visible: Battery.hasBattery
                            height: 36
                            width: batUtilRow.implicitWidth + 18
                            radius: Config.cornerRadius
                            color: Qt.rgba(0, 0, 0, root.signInOpen ? 0.34 : 0.26)
                            Row {
                                id: batUtilRow
                                anchors.centerIn: parent
                                spacing: 6
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: Battery.icon
                                    font.family: Theme.fontFamily; font.pixelSize: 15
                                    color: Battery.percent <= 20 && !Battery.plugged ? Theme.error : "#ffffff"
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: Battery.percentage + "%"
                                    font.family: Theme.fontFamily; font.pixelSize: 11; font.bold: true
                                    color: "#ffffff"
                                }
                            }
                        }

                        // Windows 11 Power Menu Icon Button (shown on Sign-In screen)
                        Rectangle {
                            visible: root.signInOpen
                            width: 36
                            height: 36
                            radius: Config.cornerRadius
                            color: root.powerMenuOpen || pwrBtnM.containsMouse
                                   ? Qt.rgba(1, 1, 1, 0.18)
                                   : Qt.rgba(0, 0, 0, 0.34)
                            border.width: root.powerMenuOpen ? 1 : 0
                            border.color: Qt.rgba(1, 1, 1, 0.28)

                            Text {
                                anchors.centerIn: parent
                                text: "󰐥"
                                font.family: Theme.fontFamily; font.pixelSize: 16
                                color: "#ffffff"
                            }

                            MouseArea {
                                id: pwrBtnM
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root.powerMenuOpen = !root.powerMenuOpen;
                                    root.confirmPowerAction = "";
                                    curtainIdleTimer.restart();
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    IpcHandler {
        target: "lockscreen"
        function lock(): void { root.lock(); }
        function isLocked(): bool { return sessionLock.locked; }
        function testPam(): string { return root.runPamProbe(); }
        function lastProbe(): string { return root.lastPamProbeResult; }
    }
}
