import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import ".."
import "./panels"

// Unified top-right Control Center composing the exact same shared domain panels
// (BatteryPanel, WifiPanel, BluetoothPanel, AudioPanel, GeneralSettingsPanel)
// used by the direct bar popups — zero duplicated UI or hardware state.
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

    // Active view: "main" | "general" | "wifi" | "bluetooth" | "battery" | "audio"
    property string activeView: "main"
    property string confirmPowerAction: ""
    property var usbDrives: []

    readonly property var notifDaemon: parentBar ? parentBar.notifications : null
    readonly property bool dndOn: notifDaemon ? notifDaemon.dnd : false

    escapeCloses: root.activeView === "main"

    readonly property int activeColHeight: {
        if (activeView === "general") return generalPanel.implicitHeight;
        if (activeView === "wifi") return wifiPanel.implicitHeight;
        if (activeView === "bluetooth") return btPanel.implicitHeight;
        if (activeView === "battery") return batteryPanel.implicitHeight;
        if (activeView === "audio") return audioPanel.implicitHeight;
        return mainCol.implicitHeight;
    }

    function openView(name) {
        root.confirmPowerAction = "";
        root.activeView = name;
        viewScroll.contentY = 0;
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
            if (root.activeView === "wifi" && wifiPanel.hasPrompt) {
                wifiPanel.cancelPrompt();
            } else {
                root.openView("main");
            }
        }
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
            if (!usbScanProc.running) usbScanProc.running = true;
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
                        Layout.fillWidth: true
                        height: 30
                        radius: Config.cornerRadius
                        color: batPillMouse.containsMouse ? Theme.surface_variant : "transparent"
                        border.width: 1
                        border.color: Theme.outline_variant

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

                            width: 30
                            height: 30
                            radius: Config.cornerRadius
                            color: armed ? Theme.error
                                 : (pMouse.containsMouse
                                    ? (modelData.danger ? Theme.alpha(Theme.error, 0.22) : Theme.surface_variant)
                                    : "transparent")
                            border.width: 1
                            border.color: armed ? Theme.error : Theme.outline_variant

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

                // Quick Settings Tiles (2x4) — body toggles or opens shared inline panel
                GridLayout {
                    Layout.fillWidth: true
                    columns: 2
                    columnSpacing: 8
                    rowSpacing: 8

                    QuickTile {
                        glyph: WifiState.wifiOn ? "󰤨" : "󰤭"
                        title: "Wi-Fi"
                        subtitle: WifiState.wifiOn ? (WifiState.ssid || "On") : "Off"
                        active: WifiState.wifiOn
                        hasDetail: true
                        onClicked: root.openView("wifi")
                        onDetailClicked: root.openView("wifi")
                    }

                    QuickTile {
                        glyph: BluetoothPower.enabled ? "󰂯" : "󰂲"
                        title: "Bluetooth"
                        subtitle: BluetoothPower.subtitle
                        active: BluetoothPower.enabled
                        hasDetail: true
                        onClicked: root.openView("bluetooth")
                        onDetailClicked: root.openView("bluetooth")
                    }

                    QuickTile {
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
                    }

                    QuickTile {
                        glyph: NightLight.enabled ? "󰖔" : "󰖨"
                        title: "Night Light"
                        subtitle: NightLight.enabled ? NightLight.temp : "Off"
                        active: NightLight.enabled
                        onClicked: NightLight.toggle()
                    }

                    QuickTile {
                        glyph: Caffeine.active ? "󰅶" : "󰛊"
                        title: "Caffeine"
                        subtitle: Caffeine.active ? "Keep awake" : "Off"
                        active: Caffeine.active
                        onClicked: Caffeine.toggle()
                    }

                    QuickTile {
                        glyph: Theme.isDark ? "󰖔" : "󰖙"
                        title: Theme.isDark ? "Dark Mode" : "Light Mode"
                        subtitle: "Switch theme"
                        active: !Theme.isDark
                        onClicked: Theme.toggleMode()
                    }

                    QuickTile {
                        glyph: Battery.powerProfileGlyph
                        title: "Power Mode"
                        subtitle: Battery.powerProfileLabel
                        active: Battery.powerProfile === "performance"
                        hasDetail: true
                        onClicked: root.openView("battery")
                        onDetailClicked: root.openView("battery")
                    }

                    QuickTile {
                        glyph: "󰒓"
                        title: "General"
                        subtitle: "Bar & settings"
                        active: false
                        hasDetail: true
                        onClicked: root.openView("general")
                        onDetailClicked: root.openView("general")
                    }
                }

                Divider {}

                // Quick Sliders: Output Volume (+ Audio detail chevron), Microphone, Brightness
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 4

                        QsSlider {
                            glyph: Audio.volumeIcon
                            value: Audio.sinkVolume
                            muted: Audio.sinkMuted
                            onGlyphClicked: Audio.toggleNodeMute(Audio.sink)
                            onMoved: (v) => Audio.setNodeVolume(Audio.sink, v)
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
                        visible: !!Audio.source
                        glyph: Audio.micIcon
                        value: Audio.sourceVolume
                        muted: Audio.sourceMuted
                        onGlyphClicked: Audio.toggleNodeMute(Audio.source)
                        onMoved: (v) => Audio.setNodeVolume(Audio.source, v)
                    }

                    QsSlider {
                        visible: Brightness.available
                        glyph: Brightness.percent <= 30 ? "󰃞" : (Brightness.percent <= 70 ? "󰃟" : "󰃠")
                        value: Brightness.percent / 100.0
                        onGlyphClicked: Brightness.set(Brightness.percent <= 25 ? 80 : 25)
                        onMoved: (v) => Brightness.set(Math.max(1, Math.round(v * 100)))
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
            // REUSED SHARED SUBMENU PANELS (100% identical to direct bar popups)
            // ================================================================
            GeneralSettingsPanel {
                id: generalPanel
                width: viewScroll.width
                visible: root.activeView === "general"
                opacity: visible ? 1.0 : 0.0
                Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                showBack: true
                onBackClicked: root.openView("main")
            }

            WifiPanel {
                id: wifiPanel
                width: viewScroll.width
                visible: root.activeView === "wifi"
                opacity: visible ? 1.0 : 0.0
                Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                showBack: true
                active: root.open && root.activeView === "wifi"
                onBackClicked: root.openView("main")
            }

            BluetoothPanel {
                id: btPanel
                width: viewScroll.width
                visible: root.activeView === "bluetooth"
                opacity: visible ? 1.0 : 0.0
                Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                showBack: true
                active: root.open && root.activeView === "bluetooth"
                onBackClicked: root.openView("main")
            }

            BatteryPanel {
                id: batteryPanel
                width: viewScroll.width
                visible: root.activeView === "battery"
                opacity: visible ? 1.0 : 0.0
                Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                showBack: true
                active: root.open && root.activeView === "battery"
                onBackClicked: root.openView("main")
            }

            AudioPanel {
                id: audioPanel
                width: viewScroll.width
                visible: root.activeView === "audio"
                opacity: visible ? 1.0 : 0.0
                Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                showBack: true
                onBackClicked: root.openView("main")
                onRequestDismiss: root.dismiss()
            }
        }
    }
}
