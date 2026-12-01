import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import ".."
import "./panels"

// Unified top-right Control Center composing the exact same shared domain panels
// (BatteryPanel, WifiPanel, BluetoothPanel, AudioPanel, DisplayPanel, GeneralSettingsPanel)
// used by the direct bar popups — lazy-loaded on demand so idle RSS stays low.
PopupBase {
    id: root

    popupName: "settings"
    popupGravity: Edges.Bottom | Edges.Left
    implicitWidth: activeView === "battery" ? 382 : 360
    implicitHeight: Math.min(650, activeColHeight + (activeView === "battery" ? 32 : 28))

    Behavior on implicitWidth {
        enabled: root.open && root._animShown
        NumberAnimation { duration: 170; easing.type: Easing.OutCubic }
    }
    Behavior on implicitHeight {
        enabled: root.open && root._animShown
        NumberAnimation { duration: 170; easing.type: Easing.OutCubic }
    }

    // Active view: "main" | "general" | "wifi" | "bluetooth" | "battery" | "audio" | "display"
    property string activeView: "main"
    property string confirmPowerAction: ""
    property var usbDrives: []

    readonly property var notifDaemon: parentBar ? parentBar.notifications : null
    readonly property bool dndOn: notifDaemon ? notifDaemon.dnd : false

    // Active MPRIS player for the compact Now-Playing card
    readonly property var activePlayer: {
        const list = (Mpris.players && Mpris.players.values) ? Mpris.players.values : [];
        if (list.length === 0) return null;
        for (let i = 0; i < list.length; i++) {
            if (list[i] && list[i].isPlaying && list[i].trackTitle) return list[i];
        }
        for (let i = 0; i < list.length; i++) {
            if (list[i] && list[i].trackTitle) return list[i];
        }
        return null;
    }
    readonly property bool hasMedia: !!activePlayer && String(activePlayer.trackTitle || "").length > 0

    escapeCloses: root.activeView === "main"

    readonly property int activeColHeight: {
        if (activeView === "general") return generalLoader.item ? generalLoader.item.implicitHeight : 280;
        if (activeView === "wifi") return wifiLoader.item ? wifiLoader.item.implicitHeight : 280;
        if (activeView === "bluetooth") return btLoader.item ? btLoader.item.implicitHeight : 280;
        if (activeView === "battery") return batteryLoader.item ? batteryLoader.item.implicitHeight : 320;
        if (activeView === "audio") return audioLoader.item ? audioLoader.item.implicitHeight : 280;
        if (activeView === "display") return displayLoader.item ? displayLoader.item.implicitHeight : 280;
        return mainCol.implicitHeight;
    }

    function openView(name) {
        root.confirmPowerAction = "";
        root.activeView = name;
        viewScroll.contentY = 0;
        if (name === "main" && root.open) {
            Qt.callLater(() => { if (root.open && root.activeView === "main") tileNetwork.forceActiveFocus(); });
        }
    }

    function triggerPowerAction(action) {
        if (action === "lock") {
            root.dismiss();
            Quickshell.execDetached(["quickshell", "ipc", "call", "lockscreen", "lock"]);
            return;
        }
        if (action === "sleep") {
            root.dismiss();
            Quickshell.execDetached(["systemctl", "suspend"]);
            return;
        }
        if (root.confirmPowerAction !== action) {
            root.confirmPowerAction = action;
            confirmResetTimer.restart();
            return;
        }
        root.confirmPowerAction = "";
        confirmResetTimer.stop();
        root.dismiss();
        if (action === "reboot") Quickshell.execDetached(["systemctl", "reboot"]);
        else if (action === "poweroff") Quickshell.execDetached(["systemctl", "poweroff"]);
    }

    function ejectDrive(d) {
        const cmd = "udisksctl unmount -b '" + d.dev + "' && udisksctl power-off -b '" + d.parentDev + "'";
        Quickshell.execDetached(["sh", "-c", cmd]);
        Notify.status("Ejecting " + d.label + "…");
        usbRescanDelay.restart();
    }

    Process {
        id: usbScanProc
        command: ["sh", "-c", "lsblk -J -o NAME,LABEL,MOUNTPOINT,SIZE,RM,TRAN,PKNAME 2>/dev/null || echo '{}'"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const obj = JSON.parse(text);
                    const devs = Array.isArray(obj.blockdevices) ? obj.blockdevices : [];
                    const found = [];
                    function walk(list, parentUsb) {
                        for (let i = 0; i < list.length; i++) {
                            const d = list[i];
                            const isUsb = parentUsb || d.tran === "usb" || d.rm === true || d.rm === "1";
                            if (isUsb && d.mountpoint && String(d.mountpoint).indexOf("/boot") !== 0 && d.mountpoint !== "/") {
                                found.push({
                                    dev: "/dev/" + d.name,
                                    parentDev: d.pkname ? ("/dev/" + d.pkname) : ("/dev/" + d.name),
                                    label: d.label || d.name,
                                    mount: d.mountpoint,
                                    size: d.size || ""
                                });
                            }
                            if (Array.isArray(d.children)) walk(d.children, isUsb);
                        }
                    }
                    walk(devs, false);
                    root.usbDrives = found;
                } catch (e) {}
            }
        }
    }

    Timer {
        id: usbRescanDelay
        interval: 1500
        repeat: false
        onTriggered: if (!usbScanProc.running) usbScanProc.running = true
    }

    Timer {
        id: confirmResetTimer
        interval: 3500
        repeat: false
        onTriggered: root.confirmPowerAction = ""
    }

    Shortcut {
        sequence: "Escape"
        enabled: root.visible && !root.escapeCloses
        onActivated: {
            if (root.activeView === "wifi" && wifiLoader.item && wifiLoader.item.hasPrompt) {
                wifiLoader.item.cancelPrompt();
            } else {
                root.openView("main");
            }
        }
    }

    Shortcut {
        sequence: "Backspace"
        enabled: root.visible && root.activeView !== "main"
                 && !(root.activeView === "wifi" && wifiLoader.item && wifiLoader.item.hasPrompt)
        onActivated: root.openView("main")
    }

    Component.onCompleted: Brightness.refresh()

    onOpenChanged: {
        if (open) {
            root.activeView = "main";
            root.confirmPowerAction = "";
            viewScroll.contentY = 0;
            Caffeine.refresh();
            Battery.refreshPowerProfile();
            Brightness.refresh();
            Display.refresh();
            WifiState.refreshDetails();
            if (!usbScanProc.running) usbScanProc.running = true;
            Qt.callLater(() => { if (root.open && root.activeView === "main") tileNetwork.forceActiveFocus(); });
        }
    }

    PopupSurface {
        animProgress: root.animProgress
        slideOffset: -10
        minScale: 0.97
        origin: Item.TopRight
        clip: true

        Flickable {
            id: viewScroll
            anchors.fill: parent
            anchors.margins: root.activeView === "battery" ? 16 : 14
            contentWidth: width
            contentHeight: root.activeColHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            interactive: contentHeight > height

            // ================================================================
            // MAIN CONTROL CENTER VIEW
            // ================================================================
            ColumnLayout {
                id: mainCol
                width: viewScroll.width
                visible: root.activeView === "main"
                opacity: visible ? 1.0 : 0.0
                Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                spacing: 12

                // Header: Battery pill + Power action buttons
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Rectangle {
                        id: batPill
                        activeFocusOnTab: true
                        Layout.fillWidth: true
                        height: 30
                        radius: Config.cornerRadius
                        color: (batPillMouse.containsMouse || activeFocus) ? Theme.surface_variant : "transparent"
                        border.width: activeFocus ? 2 : 1
                        border.color: activeFocus ? Theme.primary : Theme.outline_variant

                        Keys.onReturnPressed: root.openView("battery")
                        Keys.onSpacePressed: root.openView("battery")
                        KeyNavigation.down: tileNetwork

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            spacing: 6

                            Text { text: Battery.icon; font.family: Theme.fontFamily; font.pixelSize: 13; color: Battery.color }
                            Text { text: Battery.hasBattery ? (Battery.percentage + "%") : "AC"; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true; color: Theme.foreground }
                            Text { Layout.fillWidth: true; text: Battery.statusText; elide: Text.ElideRight; font.family: Theme.fontFamily; font.pixelSize: 10; color: Theme.on_surface_variant }
                            Text { text: "󰅂"; font.family: Theme.fontFamily; font.pixelSize: 12; color: Theme.on_surface_variant }
                        }

                        MouseArea {
                            id: batPillMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.openView("battery")
                        }
                    }

                    Repeater {
                        model: [
                            { id: "lock",     glyph: "󰌾", danger: false },
                            { id: "sleep",    glyph: "󰤄", danger: false },
                            { id: "reboot",   glyph: "󰑐", danger: true  },
                            { id: "poweroff", glyph: "󰐥", danger: true  }
                        ]
                        delegate: Rectangle {
                            id: pBtn
                            required property var modelData
                            readonly property bool armed: root.confirmPowerAction === modelData.id

                            activeFocusOnTab: true
                            width: 30
                            height: 30
                            radius: Config.cornerRadius
                            color: armed ? Theme.error
                                 : ((pMouse.containsMouse || activeFocus)
                                    ? (modelData.danger ? Theme.alpha(Theme.error, 0.22) : Theme.surface_variant)
                                    : "transparent")
                            border.width: activeFocus ? 2 : 1
                            border.color: armed ? Theme.error : (activeFocus ? Theme.primary : Theme.outline_variant)

                            Keys.onReturnPressed: root.triggerPowerAction(pBtn.modelData.id)
                            Keys.onSpacePressed: root.triggerPowerAction(pBtn.modelData.id)
                            KeyNavigation.down: tileBt

                            Text {
                                anchors.centerIn: parent
                                text: pBtn.modelData.glyph
                                font.family: Theme.fontFamily
                                font.pixelSize: 14
                                color: pBtn.armed ? Theme.on_primary
                                     : (pBtn.modelData.danger && pMouse.containsMouse ? Theme.error : Theme.foreground)
                            }

                            MouseArea {
                                id: pMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.triggerPowerAction(pBtn.modelData.id)
                            }
                        }
                    }
                }

                // Inline confirmation strip for Reboot / Power Off
                Rectangle {
                    visible: root.confirmPowerAction.length > 0
                    Layout.fillWidth: true
                    implicitHeight: 26
                    radius: Config.cornerRadius
                    color: Theme.alpha(Theme.error, 0.16)
                    border.width: 1
                    border.color: Theme.alpha(Theme.error, 0.5)

                    Text {
                        anchors.centerIn: parent
                        text: root.confirmPowerAction === "reboot"
                              ? "Click Reboot again to confirm"
                              : "Click Power Off again to confirm"
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        font.bold: true
                        color: Theme.error
                    }
                }

                // Quick Settings Tiles (2x5) with full keyboard arrow & Tab navigation
                GridLayout {
                    Layout.fillWidth: true
                    columns: 2
                    columnSpacing: 8
                    rowSpacing: 8

                    QuickTile {
                        id: tileNetwork
                        glyph: WifiState.networkIcon
                        title: WifiState.wiredConnected && !WifiState.isConnected ? "Ethernet" : (WifiState.wiredConnected ? "Network" : "Wi-Fi")
                        subtitle: {
                            if (WifiState.wiredConnected) {
                                const w = WifiState.wiredIp || WifiState.wiredConnection || "Wired";
                                return WifiState.anyVpnActive ? (w + " · VPN") : w;
                            }
                            if (!WifiState.wifiOn) return "Off";
                            const s = WifiState.ssid || "On";
                            return WifiState.anyVpnActive ? (s + " · VPN") : s;
                        }
                        active: WifiState.hasInternet || WifiState.wifiOn
                        hasDetail: true
                        onClicked: root.openView("wifi")
                        onDetailClicked: root.openView("wifi")
                        KeyNavigation.up: batPill
                        KeyNavigation.right: tileBt
                        KeyNavigation.down: tileDnd
                    }

                    QuickTile {
                        id: tileBt
                        glyph: BluetoothPower.enabled ? "󰂯" : "󰂲"
                        title: "Bluetooth"
                        subtitle: BluetoothPower.subtitle
                        active: BluetoothPower.enabled
                        hasDetail: true
                        onClicked: root.openView("bluetooth")
                        onDetailClicked: root.openView("bluetooth")
                        KeyNavigation.up: batPill
                        KeyNavigation.left: tileNetwork
                        KeyNavigation.down: tileNightLight
                    }

                    QuickTile {
                        id: tileDnd
                        glyph: root.dndOn ? "󰂛" : "󰂚"
                        title: "Do Not Disturb"
                        subtitle: root.dndOn ? "Silenced" : (root.notifDaemon && root.notifDaemon.history.count > 0 ? (root.notifDaemon.history.count + " saved") : "Off")
                        active: root.dndOn
                        hasDetail: true
                        onClicked: {
                            if (root.notifDaemon) {
                                root.notifDaemon.dnd = !root.notifDaemon.dnd;
                                root.notifDaemon.announce("Do Not Disturb", root.notifDaemon.dnd ? "On" : "Off");
                            } else {
                                Quickshell.execDetached(["quickshell", "ipc", "call", "notifications", "toggleDnd"]);
                            }
                        }
                        onDetailClicked: {
                            root.dismiss();
                            if (root.notifDaemon) root.notifDaemon.openCenter();
                        }
                        KeyNavigation.up: tileNetwork
                        KeyNavigation.right: tileNightLight
                        KeyNavigation.down: tileCaffeine
                    }

                    QuickTile {
                        id: tileNightLight
                        glyph: NightLight.enabled ? "󰖔" : "󰖨"
                        title: "Night Light"
                        subtitle: NightLight.enabled ? NightLight.temp : "Off"
                        active: NightLight.enabled
                        onClicked: NightLight.toggle()
                        KeyNavigation.up: tileBt
                        KeyNavigation.left: tileDnd
                        KeyNavigation.down: tileTheme
                    }

                    QuickTile {
                        id: tileCaffeine
                        glyph: Caffeine.active ? "󰅶" : "󰛊"
                        title: "Caffeine"
                        subtitle: Caffeine.active ? "Keep awake" : "Off"
                        active: Caffeine.active
                        onClicked: Caffeine.toggle()
                        KeyNavigation.up: tileDnd
                        KeyNavigation.right: tileTheme
                        KeyNavigation.down: tilePower
                    }

                    QuickTile {
                        id: tileTheme
                        glyph: Theme.isDark ? "󰖔" : "󰖙"
                        title: Theme.isDark ? "Dark Mode" : "Light Mode"
                        subtitle: "Switch theme"
                        active: !Theme.isDark
                        onClicked: Theme.toggleMode()
                        KeyNavigation.up: tileNightLight
                        KeyNavigation.left: tileCaffeine
                        KeyNavigation.down: tileDisplay
                    }

                    QuickTile {
                        id: tilePower
                        glyph: Battery.powerProfileGlyph
                        title: "Power Mode"
                        subtitle: Battery.powerProfileLabel
                        active: Battery.powerProfile === "performance"
                        hasDetail: true
                        onClicked: root.openView("battery")
                        onDetailClicked: root.openView("battery")
                        KeyNavigation.up: tileCaffeine
                        KeyNavigation.right: tileDisplay
                        KeyNavigation.down: tileFocus
                    }

                    QuickTile {
                        id: tileDisplay
                        glyph: Display.count >= 2 ? "󰍺" : "󰍹"
                        title: "Displays"
                        subtitle: Display.primarySummary
                        active: Display.count >= 2
                        hasDetail: true
                        onClicked: root.openView("display")
                        onDetailClicked: root.openView("display")
                        KeyNavigation.up: tileTheme
                        KeyNavigation.left: tilePower
                        KeyNavigation.down: tileGeneral
                    }

                    QuickTile {
                        id: tileFocus
                        readonly property bool inMode: FocusModes.activeMode.length > 0
                        glyph: inMode ? FocusModes.getMeta(FocusModes.activeMode).icon : "󰔟"
                        title: inMode ? (FocusModes.getMeta(FocusModes.activeMode).label + " Mode") : "Focus Mode"
                        subtitle: inMode ? "Click to exit" : "DND · Auto-hide"
                        active: inMode
                        onClicked: FocusModes.toggleMode(inMode ? FocusModes.activeMode : "focus")
                        KeyNavigation.up: tilePower
                        KeyNavigation.right: tileGeneral
                        KeyNavigation.down: outputSlider
                    }

                    QuickTile {
                        id: tileGeneral
                        glyph: "󰒓"
                        title: "General"
                        subtitle: "Bar & settings"
                        active: false
                        hasDetail: true
                        onClicked: root.openView("general")
                        onDetailClicked: root.openView("general")
                        KeyNavigation.up: tileDisplay
                        KeyNavigation.left: tileFocus
                        KeyNavigation.down: outputSlider
                    }
                }

                // Compact Now Playing card (auto-hides when no media player is active)
                Rectangle {
                    id: mediaCard
                    visible: root.hasMedia
                    Layout.fillWidth: true
                    implicitHeight: 54
                    radius: Config.cornerRadius
                    color: Theme.surface_variant
                    border.width: 1
                    border.color: Theme.outline_variant

                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: 7
                        spacing: 10

                        // Album art / fallback music badge
                        Rectangle {
                            Layout.preferredWidth: 40
                            Layout.preferredHeight: 40
                            radius: Config.cornerRadius
                            color: Theme.surface
                            border.width: 1
                            border.color: Theme.outline_variant
                            clip: true

                            Image {
                                id: artImg
                                anchors.fill: parent
                                source: (root.activePlayer && root.activePlayer.trackArtUrl) ? root.activePlayer.trackArtUrl : ""
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                                visible: status === Image.Ready
                            }

                            Text {
                                anchors.centerIn: parent
                                visible: artImg.status !== Image.Ready
                                text: "󰎈"
                                font.family: Theme.fontFamily
                                font.pixelSize: 16
                                color: Theme.primary
                            }
                        }

                        // Track title & artist
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1

                            Text {
                                Layout.fillWidth: true
                                text: root.activePlayer ? String(root.activePlayer.trackTitle || "") : ""
                                elide: Text.ElideRight
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeSmall
                                font.bold: true
                                color: Theme.foreground
                            }

                            Text {
                                Layout.fillWidth: true
                                text: {
                                    if (!root.activePlayer) return "";
                                    const artist = String(root.activePlayer.trackArtist || "").trim();
                                    const identity = String(root.activePlayer.identity || "").trim();
                                    return artist.length > 0 ? artist : identity;
                                }
                                elide: Text.ElideRight
                                font.family: Theme.fontFamily
                                font.pixelSize: 10
                                color: Theme.on_surface_variant
                            }
                        }

                        // Playback controls
                        Row {
                            spacing: 2

                            IconButton {
                                implicitWidth: 26; implicitHeight: 26
                                glyph: "󰒮"
                                onClicked: if (root.activePlayer && root.activePlayer.canGoPrevious) root.activePlayer.previous()
                            }
                            IconButton {
                                implicitWidth: 28; implicitHeight: 28
                                active: !!(root.activePlayer && root.activePlayer.isPlaying)
                                glyph: (root.activePlayer && root.activePlayer.isPlaying) ? "󰏤" : "󰐊"
                                onClicked: if (root.activePlayer && root.activePlayer.canTogglePlaying) root.activePlayer.togglePlaying()
                            }
                            IconButton {
                                implicitWidth: 26; implicitHeight: 26
                                glyph: "󰒭"
                                onClicked: if (root.activePlayer && root.activePlayer.canGoNext) root.activePlayer.next()
                            }
                        }
                    }
                }

                Divider {}

                // Quick Sliders: Output Volume (+ Audio detail), Microphone, Brightness (+ Display detail)
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 4

                        QsSlider {
                            id: outputSlider
                            glyph: Audio.volumeIcon
                            value: Audio.sinkVolume
                            muted: Audio.sinkMuted
                            onGlyphClicked: Audio.toggleNodeMute(Audio.sink)
                            onMoved: (v) => Audio.setNodeVolume(Audio.sink, v)
                            KeyNavigation.up: tileFocus
                            KeyNavigation.down: micSlider.visible ? micSlider : (brightnessSlider.visible ? brightnessSlider : batPill)
                        }

                        Rectangle {
                            width: 24
                            height: 30
                            radius: Config.cornerRadius
                            color: audioDetailMouse.containsMouse ? Theme.surface_variant : "transparent"
                            Text {
                                anchors.centerIn: parent
                                text: "󰅂"
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                                color: Theme.on_surface_variant
                            }
                            MouseArea {
                                id: audioDetailMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.openView("audio")
                            }
                        }
                    }

                    QsSlider {
                        id: micSlider
                        visible: !!Audio.source
                        glyph: Audio.micIcon
                        value: Audio.sourceVolume
                        muted: Audio.sourceMuted
                        onGlyphClicked: Audio.toggleNodeMute(Audio.source)
                        onMoved: (v) => Audio.setNodeVolume(Audio.source, v)
                        KeyNavigation.up: outputSlider
                        KeyNavigation.down: brightnessSlider.visible ? brightnessSlider : batPill
                    }

                    RowLayout {
                        visible: Brightness.available
                        Layout.fillWidth: true
                        spacing: 4

                        QsSlider {
                            id: brightnessSlider
                            glyph: Brightness.percent <= 30 ? "󰃞" : (Brightness.percent <= 70 ? "󰃟" : "󰃠")
                            value: Brightness.percent / 100.0
                            onGlyphClicked: Brightness.set(Brightness.percent <= 25 ? 80 : 25)
                            onMoved: (v) => Brightness.set(Math.max(1, Math.round(v * 100)))
                            KeyNavigation.up: micSlider.visible ? micSlider : outputSlider
                            KeyNavigation.down: batPill
                        }

                        Rectangle {
                            width: 24
                            height: 30
                            radius: Config.cornerRadius
                            color: dispDetailMouse.containsMouse ? Theme.surface_variant : "transparent"
                            Text {
                                anchors.centerIn: parent
                                text: "󰅂"
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                                color: Theme.on_surface_variant
                            }
                            MouseArea {
                                id: dispDetailMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.openView("display")
                            }
                        }
                    }
                }

                // Removable USB Drives strip (shown only when mounted)
                ColumnLayout {
                    visible: root.usbDrives.length > 0
                    Layout.fillWidth: true
                    spacing: 6

                    Divider {}
                    SectionLabel { title: "REMOVABLE DRIVES" }

                    Repeater {
                        model: root.usbDrives
                        delegate: Rectangle {
                            id: uRow
                            required property var modelData
                            Layout.fillWidth: true
                            height: 36
                            radius: Config.cornerRadius
                            color: Theme.alpha(Theme.surface_variant, 0.65)
                            border.width: 1
                            border.color: Theme.outline_variant

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 6
                                spacing: 8

                                Text { text: "󱊟"; color: Theme.primary; font.family: Theme.fontFamily; font.pixelSize: 14 }
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 0
                                    Text { Layout.fillWidth: true; text: uRow.modelData.label; elide: Text.ElideRight; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true }
                                    Text { text: uRow.modelData.size; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 9 }
                                }
                                Rectangle {
                                    width: 44; height: 22; radius: Config.cornerRadius
                                    color: opM.containsMouse ? Theme.surface : "transparent"
                                    border.width: 1; border.color: Theme.outline_variant
                                    Text { anchors.centerIn: parent; text: "Open"; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 9 }
                                    MouseArea { id: opM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { root.dismiss(); Quickshell.execDetached(["xdg-open", uRow.modelData.mount]); } }
                                }
                                Rectangle {
                                    width: 46; height: 22; radius: Config.cornerRadius
                                    color: ejM.containsMouse ? Theme.error : Theme.alpha(Theme.error, 0.16)
                                    border.width: 1; border.color: Theme.alpha(Theme.error, 0.5)
                                    Text { anchors.centerIn: parent; text: "Eject"; color: ejM.containsMouse ? Theme.on_primary : Theme.error; font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true }
                                    MouseArea { id: ejM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.ejectDrive(uRow.modelData) }
                                }
                            }
                        }
                    }
                }
            }

            // ================================================================
            // LAZY-LOADED SHARED SUBMENU PANELS (mounted only while active)
            // ================================================================
            Loader {
                id: generalLoader
                width: viewScroll.width
                active: root.open && root.activeView === "general"
                visible: active
                sourceComponent: GeneralSettingsPanel {
                    width: generalLoader.width
                    showBack: true
                    onBackClicked: root.openView("main")
                }
            }

            Loader {
                id: wifiLoader
                width: viewScroll.width
                active: root.open && root.activeView === "wifi"
                visible: active
                sourceComponent: WifiPanel {
                    width: wifiLoader.width
                    showBack: true
                    active: root.open && root.activeView === "wifi"
                    onBackClicked: root.openView("main")
                }
            }

            Loader {
                id: btLoader
                width: viewScroll.width
                active: root.open && root.activeView === "bluetooth"
                visible: active
                sourceComponent: BluetoothPanel {
                    width: btLoader.width
                    showBack: true
                    active: root.open && root.activeView === "bluetooth"
                    onBackClicked: root.openView("main")
                }
            }

            Loader {
                id: batteryLoader
                width: viewScroll.width
                active: root.open && root.activeView === "battery"
                visible: active
                sourceComponent: BatteryPanel {
                    width: batteryLoader.width
                    showBack: true
                    active: root.open && root.activeView === "battery"
                    onBackClicked: root.openView("main")
                }
            }

            Loader {
                id: audioLoader
                width: viewScroll.width
                active: root.open && root.activeView === "audio"
                visible: active
                sourceComponent: AudioPanel {
                    width: audioLoader.width
                    showBack: true
                    onBackClicked: root.openView("main")
                    onRequestDismiss: root.dismiss()
                }
            }

            Loader {
                id: displayLoader
                width: viewScroll.width
                active: root.open && root.activeView === "display"
                visible: active
                sourceComponent: DisplayPanel {
                    width: displayLoader.width
                    showBack: true
                    active: root.open && root.activeView === "display"
                    onBackClicked: root.openView("main")
                }
            }
        }
    }
}
