import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "../popups"
import ".."

// Dedicated 760x520 Recording Studio modal (matching Launcher dimensions).
// Displays a live ScreencopyView screen preview alongside comprehensive recording settings.
Item {
    id: root

    property bool open: false
    property var targetScreen: null
    property string selectedMonitorName: ""
    property var customRegion: null // null or { x, y, w, h, gx, gy, monName, monW, monH }

    property string audioMode: "none"      // "none" | "system" | "mic" | "custom"
    property string customAudioSource: ""
    property int recordFps: 60             // 60 | 30 | 0 (Auto)
    property string recordFormat: "mp4"    // "mp4" | "mkv" | "gif"
    property string recordQuality: "high"  // "standard" | "high" | "lossless"
    property int countdownSecs: 3          // 0 | 3 | 5
    property bool constantFps: false       // wf-recorder -D (--no-damage)

    signal closed()
    signal pickRegionRequested()
    signal clearCustomRegionRequested()
    signal startRequested()

    property var audioSources: []
    property bool _windowAlive: false

    // Keep PanelWindow alive briefly after hiding ScreencopyView so Qt's render loop
    // frees WlDmaBufferQSGTexture with a current GL context.
    Timer {
        id: teardownTimer
        interval: 90
        repeat: false
        onTriggered: {
            if (!root.open) root._windowAlive = false;
        }
    }

    onOpenChanged: {
        if (open) {
            teardownTimer.stop();
            if (!selectedMonitorName && targetScreen && targetScreen.name) {
                selectedMonitorName = targetScreen.name;
            }
            _windowAlive = true;
            if (!audioListProc.running) audioListProc.running = true;
        } else {
            teardownTimer.restart();
        }
    }

    readonly property var previewScreen: {
        const screens = Quickshell.screens || [];
        if (selectedMonitorName) {
            for (let i = 0; i < screens.length; i++) {
                if (screens[i] && screens[i].name === selectedMonitorName) return screens[i];
            }
        }
        return targetScreen || (screens.length > 0 ? screens[0] : null);
    }

    Process {
        id: audioListProc
        command: [
            "python3", "-c",
            "import json, subprocess\n" +
            "out = []\n" +
            "try:\n" +
            "    raw = subprocess.check_output(['pactl', 'list', 'short', 'sources'], text=True, stderr=subprocess.DEVNULL)\n" +
            "    for line in raw.splitlines():\n" +
            "        parts = line.split('\\t')\n" +
            "        if len(parts) < 2: continue\n" +
            "        name = parts[1].strip()\n" +
            "        is_mon = name.endswith('.monitor')\n" +
            "        label = ('Monitor: ' if is_mon else 'Mic: ') + name.replace('.monitor', '').split('.')[-1]\n" +
            "        out.append({'name': name, 'label': label, 'isMonitor': is_mon})\n" +
            "except Exception:\n" +
            "    pass\n" +
            "print(json.dumps(out))\n"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const arr = JSON.parse(String(text || "[]"));
                    if (Array.isArray(arr)) {
                        root.audioSources = arr;
                        if (!root.customAudioSource && arr.length > 0) {
                            root.customAudioSource = String(arr[0].name || "");
                        }
                    }
                } catch (e) {}
            }
        }
    }

    LazyLoader {
        active: root._windowAlive

        PanelWindow {
            id: modalWin
            screen: root.targetScreen || (Quickshell.screens.length > 0 ? Quickshell.screens[0] : null)
            anchors { top: true; bottom: true; left: true; right: true }
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-record-modal"
            WlrLayershell.keyboardFocus: root.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

            // Scrim backdrop
            Rectangle {
                anchors.fill: parent
                color: Qt.rgba(0, 0, 0, root.open ? 0.42 : 0.0)
                Behavior on color { ColorAnimation { duration: 120 } }
                MouseArea {
                    anchors.fill: parent
                    onClicked: root.closed()
                }
            }

            FocusScope {
                id: keyScope
                anchors.fill: parent
                focus: root.open
                Component.onCompleted: if (root.open) Qt.callLater(() => forceActiveFocus())
                Connections {
                    target: root
                    function onOpenChanged() {
                        if (root.open) Qt.callLater(() => keyScope.forceActiveFocus());
                    }
                }
                Keys.onEscapePressed: root.closed()
                Keys.onReturnPressed: root.startRequested()
                Keys.onEnterPressed: root.startRequested()

                // Centered 760x520 modal frame (matches Launcher)
                Rectangle {
                    id: frame
                    visible: root.open
                    anchors.centerIn: parent
                    width: 760
                    height: 520
                    radius: Config.cornerRadius
                    color: Theme.alpha(Theme.surface, 0.97)
                    border.width: 1
                    border.color: Theme.outline_variant
                    clip: true

                    // Absorb clicks inside frame
                    MouseArea { anchors.fill: parent }

                    ColumnLayout {
                        anchors.fill: parent
                        spacing: 0

                        // ---- Header Bar
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 48
                            color: "transparent"

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                anchors.rightMargin: 14
                                spacing: 10

                                Rectangle {
                                    width: 10; height: 10; radius: 5
                                    color: Theme.error
                                }

                                Text {
                                    text: "Screen Recorder"
                                    color: Theme.foreground
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeLarge
                                    font.bold: true
                                }

                                Rectangle {
                                    implicitWidth: targetBadgeLbl.implicitWidth + 14
                                    height: 22
                                    radius: Config.cornerRadius
                                    color: Theme.alpha(Theme.primary, 0.16)
                                    border.width: 1
                                    border.color: Theme.alpha(Theme.primary, 0.45)
                                    Text {
                                        id: targetBadgeLbl
                                        anchors.centerIn: parent
                                        text: root.customRegion
                                            ? ("Region · " + root.customRegion.w + "×" + root.customRegion.h)
                                            : ("Display · " + (root.previewScreen ? (root.previewScreen.name + " (" + root.previewScreen.width + "×" + root.previewScreen.height + ")") : "Screen"))
                                        color: Theme.primary
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 10
                                        font.bold: true
                                    }
                                }

                                Item { Layout.fillWidth: true }

                                Rectangle {
                                    width: 26; height: 26
                                    radius: Config.cornerRadius
                                    color: closeM.containsMouse ? Theme.alpha(Theme.error, 0.20) : "transparent"
                                    Text {
                                        anchors.centerIn: parent
                                        text: "✕"
                                        color: closeM.containsMouse ? Theme.error : Theme.on_surface_variant
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 12
                                        font.bold: true
                                    }
                                    MouseArea {
                                        id: closeM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                        onClicked: root.closed()
                                    }
                                }
                            }
                        }

                        Rectangle { Layout.fillWidth: true; height: 1; color: Theme.outline_variant }

                        // ---- Main 2-Column Body
                        RowLayout {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            spacing: 0

                            // LEFT: Live Screen View + Source Selection
                            ColumnLayout {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                Layout.margins: 14
                                spacing: 10

                                Text {
                                    text: "CAPTURE SOURCE"
                                    color: Theme.on_surface_variant
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 10
                                    font.bold: true
                                    font.letterSpacing: 0.6
                                }

                                // Live 16:9 Screen Preview
                                Rectangle {
                                    id: previewBox
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    radius: Config.cornerRadius
                                    color: Theme.background
                                    border.width: 1
                                    border.color: Theme.outline_variant
                                    clip: true

                                    Loader {
                                        anchors.fill: parent
                                        anchors.margins: 2
                                        active: root.open && !!root.previewScreen
                                        sourceComponent: ScreencopyView {
                                            captureSource: root.previewScreen
                                            live: root.open
                                            paintCursor: true
                                        }
                                    }

                                    // Fallback label when screen preview isn't ready
                                    Text {
                                        visible: !root.previewScreen
                                        anchors.centerIn: parent
                                        text: "No display preview available"
                                        color: Theme.on_surface_variant
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSizeSmall
                                    }

                                    // Visual region highlight overlay when custom region is selected
                                    Item {
                                        visible: !!root.customRegion && root.previewScreen && root.customRegion.monName === root.previewScreen.name
                                        anchors.fill: parent
                                        anchors.margins: 2
                                        readonly property real mw: (root.customRegion && root.customRegion.monW > 0) ? root.customRegion.monW : 1
                                        readonly property real mh: (root.customRegion && root.customRegion.monH > 0) ? root.customRegion.monH : 1
                                        readonly property real rx: root.customRegion ? (root.customRegion.x / mw) * width : 0
                                        readonly property real ry: root.customRegion ? (root.customRegion.y / mh) * height : 0
                                        readonly property real rw: root.customRegion ? (root.customRegion.w / mw) * width : 0
                                        readonly property real rh: root.customRegion ? (root.customRegion.h / mh) * height : 0

                                        Rectangle {
                                            x: parent.rx; y: parent.ry; width: parent.rw; height: parent.rh
                                            color: Theme.alpha(Theme.error, 0.14)
                                            border.width: 2
                                            border.color: Theme.error
                                        }
                                    }

                                    // Corner Live badge
                                    Rectangle {
                                        anchors.top: parent.top
                                        anchors.left: parent.left
                                        anchors.margins: 8
                                        width: liveBadgeRow.implicitWidth + 12
                                        height: 20
                                        radius: Config.cornerRadius
                                        color: Theme.alpha(Theme.surface, 0.88)
                                        border.width: 1
                                        border.color: Theme.outline_variant
                                        Row {
                                            id: liveBadgeRow
                                            anchors.centerIn: parent
                                            spacing: 5
                                            Rectangle { width: 6; height: 6; radius: 3; color: Theme.success; anchors.verticalCenter: parent.verticalCenter }
                                            Text {
                                                text: root.previewScreen ? root.previewScreen.name : "Live"
                                                color: Theme.foreground
                                                font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true
                                            }
                                        }
                                    }
                                }

                                // Monitor + Region Selector Chips
                                Flow {
                                    Layout.fillWidth: true
                                    spacing: 6

                                    Repeater {
                                        model: Quickshell.screens
                                        delegate: Rectangle {
                                            id: monBtn
                                            required property var modelData
                                            readonly property string monName: String(modelData && modelData.name || "")
                                            readonly property bool sel: !root.customRegion && root.previewScreen && root.previewScreen.name === monName
                                            width: monLbl.implicitWidth + 16
                                            height: 28
                                            radius: Config.cornerRadius
                                            color: sel ? Theme.primary : (monM.containsMouse ? Theme.surface_variant : Theme.alpha(Theme.surface_variant, 0.5))
                                            border.width: 1
                                            border.color: sel ? Theme.primary : Theme.outline_variant
                                            Text {
                                                id: monLbl; anchors.centerIn: parent
                                                text: "󰍹 " + monBtn.monName
                                                color: monBtn.sel ? Theme.on_primary : Theme.foreground
                                                font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: monBtn.sel
                                            }
                                            MouseArea {
                                                id: monM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                onClicked: {
                                                    root.selectedMonitorName = monBtn.monName;
                                                    root.clearCustomRegionRequested();
                                                }
                                            }
                                        }
                                    }

                                    Rectangle {
                                        readonly property bool sel: !!root.customRegion
                                        width: regLbl.implicitWidth + 16
                                        height: 28
                                        radius: Config.cornerRadius
                                        color: sel ? Theme.primary : (regM.containsMouse ? Theme.surface_variant : Theme.alpha(Theme.surface_variant, 0.5))
                                        border.width: 1
                                        border.color: sel ? Theme.primary : Theme.outline_variant
                                        Text {
                                            id: regLbl; anchors.centerIn: parent
                                            text: root.customRegion ? ("󰩬 Region (" + root.customRegion.w + "×" + root.customRegion.h + ")") : "󰩬 Select Region…"
                                            color: parent.sel ? Theme.on_primary : Theme.foreground
                                            font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: parent.sel
                                        }
                                        MouseArea {
                                            id: regM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onClicked: root.pickRegionRequested()
                                        }
                                    }
                                }

                                // Output Folder Row
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 8
                                    Text {
                                        text: "󰉋"
                                        color: Theme.primary
                                        font.family: Theme.fontFamily; font.pixelSize: 12
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        text: "Saves to " + Config.tildePath(Config.recordingSaveDir)
                                        elide: Text.ElideMiddle
                                        color: Theme.on_surface_variant
                                        font.family: Theme.fontFamily; font.pixelSize: 10
                                    }
                                    Rectangle {
                                        width: openDirLbl.implicitWidth + 12
                                        height: 22
                                        radius: Config.cornerRadius
                                        color: openDirM.containsMouse ? Theme.surface_variant : "transparent"
                                        border.width: 1; border.color: Theme.outline_variant
                                        Text {
                                            id: openDirLbl; anchors.centerIn: parent
                                            text: "Open"
                                            color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 9
                                        }
                                        MouseArea {
                                            id: openDirM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                const p = Config.expandHome(Config.recordingSaveDir);
                                                Quickshell.execDetached(["sh", "-c", "mkdir -p \"$1\"; if command -v nautilus >/dev/null 2>&1; then exec nautilus \"$1\"; else exec xdg-open \"$1\"; fi", "_", p]);
                                            }
                                        }
                                    }
                                }
                            }

                            Rectangle { Layout.fillHeight: true; width: 1; color: Theme.outline_variant }

                            // RIGHT: Comprehensive Recording Settings Panel
                            Flickable {
                                Layout.preferredWidth: 318
                                Layout.fillHeight: true
                                contentWidth: width
                                contentHeight: settingsCol.implicitHeight + 28
                                boundsBehavior: Flickable.StopAtBounds
                                clip: true

                                ColumnLayout {
                                    id: settingsCol
                                    x: 14
                                    y: 14
                                    width: parent.width - 28
                                    spacing: 12

                                    // 1. Audio Source
                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 6
                                        opacity: root.recordFormat === "gif" ? 0.45 : 1.0

                                        Text {
                                            text: root.recordFormat === "gif" ? "AUDIO (DISABLED FOR GIF)" : "AUDIO"
                                            color: Theme.on_surface_variant
                                            font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true; font.letterSpacing: 0.6
                                        }

                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 5
                                            Repeater {
                                                model: [
                                                    { id: "none",   label: "󰖁 Off" },
                                                    { id: "system", label: "󰕾 System" },
                                                    { id: "mic",    label: "󰍬 Mic" },
                                                    { id: "custom", label: "󰒓 Device" }
                                                ]
                                                delegate: Rectangle {
                                                    id: aChip
                                                    required property var modelData
                                                    readonly property bool sel: root.audioMode === modelData.id
                                                    Layout.fillWidth: true
                                                    height: 28
                                                    radius: Config.cornerRadius
                                                    color: sel ? Theme.primary : (aM.containsMouse ? Theme.surface_variant : Theme.alpha(Theme.surface_variant, 0.5))
                                                    border.width: 1
                                                    border.color: sel ? Theme.primary : Theme.outline_variant
                                                    Text {
                                                        anchors.centerIn: parent
                                                        text: aChip.modelData.label
                                                        color: aChip.sel ? Theme.on_primary : Theme.foreground
                                                        font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: aChip.sel
                                                    }
                                                    MouseArea {
                                                        id: aM; anchors.fill: parent; hoverEnabled: true; enabled: root.recordFormat !== "gif"; cursorShape: Qt.PointingHandCursor
                                                        onClicked: root.audioMode = aChip.modelData.id
                                                    }
                                                }
                                            }
                                        }

                                        // Device picker when Custom audio source is chosen
                                        ColumnLayout {
                                            visible: root.audioMode === "custom" && root.recordFormat !== "gif"
                                            Layout.fillWidth: true
                                            spacing: 4

                                            Repeater {
                                                model: root.audioSources.slice(0, 5)
                                                delegate: Rectangle {
                                                    id: srcRow
                                                    required property var modelData
                                                    readonly property bool sel: root.customAudioSource === modelData.name
                                                    Layout.fillWidth: true
                                                    height: 26
                                                    radius: Config.cornerRadius
                                                    color: sel ? Theme.alpha(Theme.primary, 0.20) : Theme.alpha(Theme.surface_variant, 0.4)
                                                    border.width: 1
                                                    border.color: sel ? Theme.primary : Theme.outline_variant
                                                    Text {
                                                        anchors.fill: parent
                                                        anchors.leftMargin: 8; anchors.rightMargin: 8
                                                        verticalAlignment: Text.AlignVCenter
                                                        text: srcRow.modelData.label
                                                        elide: Text.ElideRight
                                                        color: srcRow.sel ? Theme.primary : Theme.foreground
                                                        font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: srcRow.sel
                                                    }
                                                    MouseArea {
                                                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                                        onClicked: root.customAudioSource = srcRow.modelData.name
                                                    }
                                                }
                                            }
                                        }
                                    }

                                    Rectangle { Layout.fillWidth: true; height: 1; color: Theme.outline_variant }

                                    // 2. Output Format
                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 6
                                        Text {
                                            text: "FORMAT"
                                            color: Theme.on_surface_variant
                                            font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true; font.letterSpacing: 0.6
                                        }
                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 6
                                            Repeater {
                                                model: [
                                                    { id: "mp4", label: "MP4" },
                                                    { id: "mkv", label: "MKV" },
                                                    { id: "gif", label: "GIF" }
                                                ]
                                                delegate: Rectangle {
                                                    id: fChip
                                                    required property var modelData
                                                    readonly property bool sel: root.recordFormat === modelData.id
                                                    Layout.fillWidth: true
                                                    height: 28
                                                    radius: Config.cornerRadius
                                                    color: sel ? Theme.primary : (fM.containsMouse ? Theme.surface_variant : Theme.alpha(Theme.surface_variant, 0.5))
                                                    border.width: 1; border.color: sel ? Theme.primary : Theme.outline_variant
                                                    Text {
                                                        anchors.centerIn: parent
                                                        text: fChip.modelData.label
                                                        color: fChip.sel ? Theme.on_primary : Theme.foreground
                                                        font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: fChip.sel
                                                    }
                                                    MouseArea {
                                                        id: fM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                        onClicked: root.recordFormat = fChip.modelData.id
                                                    }
                                                }
                                            }
                                        }
                                    }

                                    // 3. Framerate
                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 6
                                        Text {
                                            text: "FRAMERATE"
                                            color: Theme.on_surface_variant
                                            font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true; font.letterSpacing: 0.6
                                        }
                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 6
                                            Repeater {
                                                model: [
                                                    { val: 60, label: "60 fps" },
                                                    { val: 30, label: "30 fps" },
                                                    { val: 0,  label: "Auto" }
                                                ]
                                                delegate: Rectangle {
                                                    id: rChip
                                                    required property var modelData
                                                    readonly property bool sel: root.recordFps === modelData.val
                                                    Layout.fillWidth: true
                                                    height: 28
                                                    radius: Config.cornerRadius
                                                    color: sel ? Theme.primary : (rM.containsMouse ? Theme.surface_variant : Theme.alpha(Theme.surface_variant, 0.5))
                                                    border.width: 1; border.color: sel ? Theme.primary : Theme.outline_variant
                                                    Text {
                                                        anchors.centerIn: parent
                                                        text: rChip.modelData.label
                                                        color: rChip.sel ? Theme.on_primary : Theme.foreground
                                                        font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: rChip.sel
                                                    }
                                                    MouseArea {
                                                        id: rM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                        onClicked: root.recordFps = rChip.modelData.val
                                                    }
                                                }
                                            }
                                        }
                                    }

                                    // 4. Video Quality
                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 6
                                        opacity: root.recordFormat === "gif" ? 0.45 : 1.0
                                        Text {
                                            text: "QUALITY"
                                            color: Theme.on_surface_variant
                                            font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true; font.letterSpacing: 0.6
                                        }
                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 6
                                            Repeater {
                                                model: [
                                                    { id: "standard", label: "Standard" },
                                                    { id: "high",     label: "High" },
                                                    { id: "lossless", label: "Lossless" }
                                                ]
                                                delegate: Rectangle {
                                                    id: qChip
                                                    required property var modelData
                                                    readonly property bool sel: root.recordQuality === modelData.id
                                                    Layout.fillWidth: true
                                                    height: 28
                                                    radius: Config.cornerRadius
                                                    color: sel ? Theme.primary : (qM.containsMouse ? Theme.surface_variant : Theme.alpha(Theme.surface_variant, 0.5))
                                                    border.width: 1; border.color: sel ? Theme.primary : Theme.outline_variant
                                                    Text {
                                                        anchors.centerIn: parent
                                                        text: qChip.modelData.label
                                                        color: qChip.sel ? Theme.on_primary : Theme.foreground
                                                        font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: qChip.sel
                                                    }
                                                    MouseArea {
                                                        id: qM; anchors.fill: parent; hoverEnabled: true; enabled: root.recordFormat !== "gif"; cursorShape: Qt.PointingHandCursor
                                                        onClicked: root.recordQuality = qChip.modelData.id
                                                    }
                                                }
                                            }
                                        }
                                    }

                                    // 5. Countdown Timer (displays in Bar Pill)
                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 6
                                        Text {
                                            text: "COUNTDOWN (BAR PILL)"
                                            color: Theme.on_surface_variant
                                            font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true; font.letterSpacing: 0.6
                                        }
                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 6
                                            Repeater {
                                                model: [
                                                    { val: 0, label: "Off" },
                                                    { val: 3, label: "3s" },
                                                    { val: 5, label: "5s" }
                                                ]
                                                delegate: Rectangle {
                                                    id: cdChip
                                                    required property var modelData
                                                    readonly property bool sel: root.countdownSecs === modelData.val
                                                    Layout.fillWidth: true
                                                    height: 28
                                                    radius: Config.cornerRadius
                                                    color: sel ? Theme.primary : (cdM.containsMouse ? Theme.surface_variant : Theme.alpha(Theme.surface_variant, 0.5))
                                                    border.width: 1; border.color: sel ? Theme.primary : Theme.outline_variant
                                                    Text {
                                                        anchors.centerIn: parent
                                                        text: cdChip.modelData.label
                                                        color: cdChip.sel ? Theme.on_primary : Theme.foreground
                                                        font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: cdChip.sel
                                                    }
                                                    MouseArea {
                                                        id: cdM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                        onClicked: root.countdownSecs = cdChip.modelData.val
                                                    }
                                                }
                                            }
                                        }
                                    }

                                    // 6. Constant Frame Rate (--no-damage)
                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 8
                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 1
                                            Text { text: "Constant frame rate"; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall }
                                            Text { text: "Record continuous frames even when static"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 9 }
                                        }
                                        ToggleSwitch {
                                            checked: root.constantFps
                                            onToggled: root.constantFps = !root.constantFps
                                        }
                                    }
                                }
                            }
                        }

                        Rectangle { Layout.fillWidth: true; height: 1; color: Theme.outline_variant }

                        // ---- Footer Action Bar
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 50
                            color: "transparent"

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                anchors.rightMargin: 16
                                spacing: 10

                                Text {
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                    text: {
                                        const parts = [root.recordFormat.toUpperCase()];
                                        parts.push(root.recordFps > 0 ? (root.recordFps + "fps") : "Auto fps");
                                        if (root.recordFormat !== "gif") {
                                            parts.push(root.audioMode === "none" ? "Muted" : (root.audioMode === "system" ? "System Audio" : (root.audioMode === "mic" ? "Microphone" : "Custom Audio")));
                                        }
                                        if (root.countdownSecs > 0) parts.push(root.countdownSecs + "s countdown");
                                        return parts.join(" · ");
                                    }
                                    color: Theme.on_surface_variant
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeSmall
                                }

                                Rectangle {
                                    width: 78; height: 32
                                    radius: Config.cornerRadius
                                    color: cancelBtnM.containsMouse ? Theme.surface_variant : "transparent"
                                    border.width: 1; border.color: Theme.outline_variant
                                    Text {
                                        anchors.centerIn: parent
                                        text: "Cancel"
                                        color: Theme.foreground
                                        font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall
                                    }
                                    MouseArea {
                                        id: cancelBtnM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                        onClicked: root.closed()
                                    }
                                }

                                Rectangle {
                                    width: startBtnRow.implicitWidth + 24; height: 32
                                    radius: Config.cornerRadius
                                    color: startBtnM.containsMouse ? Qt.lighter(Theme.error, 1.1) : Theme.error
                                    Row {
                                        id: startBtnRow
                                        anchors.centerIn: parent
                                        spacing: 6
                                        Text { text: "󰑋"; color: Theme.on_primary; font.family: Theme.fontFamily; font.pixelSize: 13 }
                                        Text { text: "Start Recording"; color: Theme.on_primary; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true }
                                    }
                                    MouseArea {
                                        id: startBtnM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                        onClicked: root.startRequested()
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
