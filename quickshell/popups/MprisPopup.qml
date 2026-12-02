import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Mpris
import ".."

PopupBase {
    id: root

    property var player: null
    property int selectedPlayerIndex: -1
    property real displayPosition: 0
    property bool seeking: false
    property real seekRatio: 0

    readonly property var allPlayers: (Mpris.players && Mpris.players.values) ? Mpris.players.values : []
    readonly property var activePlayer: {
        const list = allPlayers;
        if (list.length === 0) return root.player;
        if (selectedPlayerIndex >= 0 && selectedPlayerIndex < list.length) return list[selectedPlayerIndex];
        if (root.player && list.indexOf(root.player) !== -1) return root.player;
        for (let i = 0; i < list.length; i++) {
            if (list[i] && list[i].isPlaying) return list[i];
        }
        return list[0];
    }

    readonly property bool hasDuration: !!activePlayer && activePlayer.lengthSupported && activePlayer.length > 0
    readonly property real shownPosition: seeking
        ? (hasDuration ? seekRatio * activePlayer.length : 0)
        : displayPosition

    function formatTime(secs) {
        const s = Math.max(0, Math.floor(Number(secs) || 0));
        const m = Math.floor(s / 60);
        const r = s % 60;
        return m + ":" + String(r).padStart(2, "0");
    }

    function playerIcon(p) {
        const id = String((p && p.identity) || "").toLowerCase();
        if (id.indexOf("spotify") !== -1) return "";
        if (id.indexOf("firefox") !== -1) return "󰈹";
        if (id.indexOf("chrom") !== -1 || id.indexOf("brave") !== -1) return "󰊯";
        if (id.indexOf("vlc") !== -1 || id.indexOf("mpv") !== -1) return "󰕼";
        return "󰝚";
    }

    function shortPlayerName(p) {
        const id = String((p && p.identity) || "Player").trim();
        return id.length > 14 ? (id.slice(0, 12) + "…") : id;
    }

    function cycleLoop() {
        const p = root.activePlayer;
        if (!p || !p.loopSupported) return;
        if (p.loopState === MprisLoopState.None) p.loopState = MprisLoopState.Playlist;
        else if (p.loopState === MprisLoopState.Playlist) p.loopState = MprisLoopState.Track;
        else p.loopState = MprisLoopState.None;
    }

    function syncPosition() {
        if (!root.seeking && root.activePlayer) {
            root.displayPosition = Math.max(0, Number(root.activePlayer.position) || 0);
        } else if (!root.activePlayer) {
            root.displayPosition = 0;
        }
    }

    onOpenChanged: {
        if (open) {
            selectedPlayerIndex = -1;
            seeking = false;
            syncPosition();
        }
    }

    onActivePlayerChanged: {
        seeking = false;
        syncPosition();
    }

    Timer {
        interval: 1000
        repeat: true
        running: root.open && !!root.activePlayer && root.activePlayer.isPlaying && !root.seeking
        onTriggered: root.syncPosition()
    }

    popupName: "mpris"
    popupGravity: Edges.Bottom | Edges.Right
    implicitWidth: 336
    implicitHeight: 360

    mask: Region {
        item: bg
    }

    PopupSurface {
        id: bg
        animProgress: root.animProgress
        surfaceHeight: Math.min(360, Math.max(120, mainLayout.implicitHeight + 28))
        animateHeight: root.open && root._animShown
        clip: true

        ColumnLayout {
            id: mainLayout
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 14
            spacing: 12

            // Multi-player switcher tabs (shown when 2+ MPRIS players are active)
            Flickable {
                visible: root.allPlayers.length > 1
                Layout.fillWidth: true
                Layout.preferredHeight: 26
                contentWidth: playerTabRow.implicitWidth
                contentHeight: 26
                clip: true
                interactive: contentWidth > width
                boundsBehavior: Flickable.StopAtBounds

                Row {
                    id: playerTabRow
                    spacing: 6
                    height: 26

                    Repeater {
                        model: root.allPlayers
                        delegate: Rectangle {
                            id: pTab
                            required property var modelData
                            required property int index
                            readonly property bool sel: root.activePlayer === modelData
                            height: 24
                            width: tabContent.implicitWidth + 14
                            radius: Config.cornerRadius
                            color: sel ? Theme.alpha(Theme.primary, 0.22)
                                       : (tabM.containsMouse ? Theme.surface_variant : Theme.alpha(Theme.surface_variant, 0.45))
                            border.width: 1
                            border.color: sel ? Theme.primary : Theme.outline_variant

                            Row {
                                id: tabContent
                                anchors.centerIn: parent
                                spacing: 5

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: root.playerIcon(pTab.modelData)
                                    color: pTab.sel ? Theme.primary : Theme.on_surface_variant
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: root.shortPlayerName(pTab.modelData)
                                    color: pTab.sel ? Theme.foreground : Theme.on_surface_variant
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 10
                                    font.bold: pTab.sel
                                }
                                Rectangle {
                                    visible: !!pTab.modelData && pTab.modelData.isPlaying
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 5
                                    height: 5
                                    radius: 3
                                    color: Theme.success
                                }
                            }

                            MouseArea {
                                id: tabM
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.selectedPlayerIndex = pTab.index
                            }
                        }
                    }
                }
            }

            // Top Header: Player identity + playback badge
            RowLayout {
                Layout.fillWidth: true
                Text {
                    text: root.activePlayer ? (root.activePlayer.identity || "Media Player") : "No Media Player"
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    font.bold: true
                    color: Theme.on_surface_variant
                }
                Item { Layout.fillWidth: true }
                Text {
                    text: root.activePlayer && root.activePlayer.isPlaying ? "Playing" : "Paused"
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    font.bold: true
                    color: root.activePlayer && root.activePlayer.isPlaying ? Theme.success : Theme.on_surface_variant
                }
            }

            // Media Info: Art + Title/Artist/Album
            RowLayout {
                Layout.fillWidth: true
                spacing: 12

                Rectangle {
                    Layout.preferredWidth: 56
                    Layout.preferredHeight: 56
                    radius: Config.cornerRadius
                    color: Theme.surface_variant
                    clip: true

                    Image {
                        id: artImg
                        anchors.fill: parent
                        source: (root.activePlayer && root.activePlayer.trackArtUrl) ? root.activePlayer.trackArtUrl : ""
                        sourceSize: Qt.size(56, 56)
                        fillMode: Image.PreserveAspectCrop
                        visible: status === Image.Ready
                    }

                    Text {
                        anchors.centerIn: parent
                        text: root.playerIcon(root.activePlayer)
                        font.family: Theme.fontFamily
                        font.pixelSize: 24
                        color: Theme.primary
                        visible: artImg.status !== Image.Ready
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4

                    Text {
                        Layout.fillWidth: true
                        text: (root.activePlayer && root.activePlayer.trackTitle) ? root.activePlayer.trackTitle : "No media playing"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSize
                        font.bold: true
                        color: Theme.foreground
                        elide: Text.ElideRight
                    }

                    Text {
                        Layout.fillWidth: true
                        text: (root.activePlayer && root.activePlayer.trackArtist) ? root.activePlayer.trackArtist : "Unknown Artist"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        color: Theme.on_surface_variant
                        elide: Text.ElideRight
                    }

                    Text {
                        Layout.fillWidth: true
                        text: (root.activePlayer && root.activePlayer.trackAlbum) ? root.activePlayer.trackAlbum : ""
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        color: Theme.outline
                        elide: Text.ElideRight
                        visible: text.length > 0
                    }
                }
            }

            // Interactive Seek Bar + Elapsed / Total Timestamps
            ColumnLayout {
                visible: root.hasDuration
                Layout.fillWidth: true
                spacing: 4

                Item {
                    id: seekWrap
                    Layout.fillWidth: true
                    Layout.preferredHeight: 16
                    readonly property bool seekable: !!root.activePlayer && root.activePlayer.canSeek
                    readonly property real progress: root.hasDuration
                        ? Math.max(0, Math.min(1, root.shownPosition / root.activePlayer.length))
                        : 0

                    Rectangle {
                        id: seekTrack
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        height: (seekMouse.containsMouse || root.seeking) ? 6 : 4
                        radius: Config.cornerRadius
                        color: Theme.surface_variant
                        Behavior on height { NumberAnimation { duration: 100 } }

                        Rectangle {
                            width: Math.max(0, Math.min(parent.width, parent.width * seekWrap.progress))
                            height: parent.height
                            radius: parent.radius
                            color: Theme.primary
                        }
                    }

                    // Draggable thumb
                    Rectangle {
                        visible: seekWrap.seekable && (seekMouse.containsMouse || root.seeking)
                        width: 12
                        height: 12
                        radius: 6
                        anchors.verticalCenter: parent.verticalCenter
                        x: Math.max(0, Math.min(parent.width - width, parent.width * seekWrap.progress - width / 2))
                        color: Theme.primary
                        border.width: 2
                        border.color: Theme.surface
                    }

                    MouseArea {
                        id: seekMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: seekWrap.seekable
                        cursorShape: seekWrap.seekable ? Qt.PointingHandCursor : Qt.ArrowCursor

                        function ratioForX(mx) {
                            return Math.max(0, Math.min(1, width > 0 ? mx / width : 0));
                        }

                        onPressed: (mouse) => {
                            if (!seekWrap.seekable) return;
                            root.seeking = true;
                            root.seekRatio = ratioForX(mouse.x);
                        }
                        onPositionChanged: (mouse) => {
                            if (pressed && seekWrap.seekable) {
                                root.seekRatio = ratioForX(mouse.x);
                            }
                        }
                        onReleased: (mouse) => {
                            if (!root.seeking) return;
                            const r = ratioForX(mouse.x);
                            root.seeking = false;
                            if (root.activePlayer && root.hasDuration) {
                                const target = r * root.activePlayer.length;
                                root.activePlayer.position = target;
                                root.displayPosition = target;
                            }
                        }
                        onCanceled: root.seeking = false
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        text: root.formatTime(root.shownPosition)
                        color: Theme.on_surface_variant
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                    }
                    Item { Layout.fillWidth: true }
                    Text {
                        text: root.activePlayer ? root.formatTime(root.activePlayer.length) : "0:00"
                        color: Theme.on_surface_variant
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                    }
                }
            }

            // Playback Controls Row: Shuffle | Prev | Play/Pause | Next | Loop
            RowLayout {
                Layout.alignment: Qt.AlignHCenter
                spacing: 12

                // Shuffle toggle
                Rectangle {
                    readonly property bool supported: !!root.activePlayer && root.activePlayer.shuffleSupported
                    readonly property bool active: supported && root.activePlayer.shuffle
                    width: 30
                    height: 30
                    radius: Config.cornerRadius
                    color: active ? Theme.alpha(Theme.primary, 0.22)
                                  : (shufMouse.containsMouse && supported ? Theme.surface_variant : "transparent")
                    border.width: active ? 1 : 0
                    border.color: Theme.alpha(Theme.primary, 0.65)
                    opacity: supported ? 1.0 : 0.4

                    Text {
                        anchors.centerIn: parent
                        text: "󰒟"
                        font.family: Theme.fontFamily
                        font.pixelSize: 15
                        color: parent.active ? Theme.primary : Theme.on_surface_variant
                    }

                    MouseArea {
                        id: shufMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: parent.supported
                        cursorShape: parent.supported ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: if (root.activePlayer && root.activePlayer.shuffleSupported) root.activePlayer.shuffle = !root.activePlayer.shuffle
                    }
                }

                // Previous
                Rectangle {
                    width: 32
                    height: 32
                    radius: Config.cornerRadius
                    color: prevMouse.containsMouse ? Theme.surface_variant : "transparent"

                    Text {
                        anchors.centerIn: parent
                        text: "󰒮"
                        font.family: Theme.fontFamily
                        font.pixelSize: 18
                        color: root.activePlayer && root.activePlayer.canGoPrevious ? Theme.foreground : Theme.outline
                    }

                    MouseArea {
                        id: prevMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: if (root.activePlayer) root.activePlayer.previous()
                    }
                }

                // Play / Pause
                Rectangle {
                    width: 38
                    height: 38
                    radius: Config.cornerRadius
                    color: playMouse.containsMouse ? Theme.primary : Theme.surface_variant
                    border.color: Theme.outline
                    border.width: 1

                    Text {
                        anchors.centerIn: parent
                        text: root.activePlayer && root.activePlayer.isPlaying ? "󰏤" : "󰐊"
                        font.family: Theme.fontFamily
                        font.pixelSize: 18
                        color: playMouse.containsMouse ? Theme.on_primary : Theme.foreground
                    }

                    MouseArea {
                        id: playMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: if (root.activePlayer) root.activePlayer.togglePlaying()
                    }
                }

                // Next
                Rectangle {
                    width: 32
                    height: 32
                    radius: Config.cornerRadius
                    color: nextMouse.containsMouse ? Theme.surface_variant : "transparent"

                    Text {
                        anchors.centerIn: parent
                        text: "󰒭"
                        font.family: Theme.fontFamily
                        font.pixelSize: 18
                        color: root.activePlayer && root.activePlayer.canGoNext ? Theme.foreground : Theme.outline
                    }

                    MouseArea {
                        id: nextMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: if (root.activePlayer) root.activePlayer.next()
                    }
                }

                // Loop toggle (None -> Playlist -> Track)
                Rectangle {
                    readonly property bool supported: !!root.activePlayer && root.activePlayer.loopSupported
                    readonly property int state: supported ? root.activePlayer.loopState : MprisLoopState.None
                    readonly property bool active: supported && state !== MprisLoopState.None
                    width: 30
                    height: 30
                    radius: Config.cornerRadius
                    color: active ? Theme.alpha(Theme.primary, 0.22)
                                  : (loopMouse.containsMouse && supported ? Theme.surface_variant : "transparent")
                    border.width: active ? 1 : 0
                    border.color: Theme.alpha(Theme.primary, 0.65)
                    opacity: supported ? 1.0 : 0.4

                    Text {
                        anchors.centerIn: parent
                        text: parent.state === MprisLoopState.Track ? "󰑘"
                            : (parent.state === MprisLoopState.Playlist ? "󰑖" : "󰑗")
                        font.family: Theme.fontFamily
                        font.pixelSize: 15
                        color: parent.active ? Theme.primary : Theme.on_surface_variant
                    }

                    MouseArea {
                        id: loopMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: parent.supported
                        cursorShape: parent.supported ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: root.cycleLoop()
                    }
                }
            }
        }
    }
}
