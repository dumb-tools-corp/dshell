import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Mpris
import ".."

// Size-aware & expandable Media Playing desktop widget backed by MPRIS.
WidgetFrame {
    id: root

    widgetId: "media"
    title: "MEDIA"
    icon: "󰝚"
    minWidth: 230
    minHeight: 118
    maxWidth: 560
    maxHeight: 380
    compactWidth: 292
    compactHeight: 134
    expandedWidth: 360
    expandedHeight: 256

    property int selectedPlayerIndex: -1
    property real displayPosition: 0

    readonly property var players: Mpris.players.values
    readonly property var activePlayer: {
        const list = players || [];
        if (list.length === 0) return null;
        if (selectedPlayerIndex >= 0 && selectedPlayerIndex < list.length) return list[selectedPlayerIndex];
        for (let i = 0; i < list.length; i++) {
            if (list[i] && list[i].isPlaying) return list[i];
        }
        return list[0];
    }

    readonly property bool showExpandedDetails: expanded || isTall
    isAsyncWidget: true
    hasData: activePlayer !== null && String(activePlayer.trackTitle || "").length > 0
    readonly property int artSize: showExpandedDetails
        ? Math.max(64, Math.min(104, Math.round(contentHeight * 0.42)))
        : Math.max(46, Math.min(68, contentHeight - 24))

    function formatTime(secs) {
        const s = Math.max(0, Math.floor(Number(secs) || 0));
        const m = Math.floor(s / 60);
        const r = s % 60;
        return m + ":" + String(r).padStart(2, "0");
    }

    function cyclePlayer() {
        const list = players || [];
        if (list.length <= 1) return;
        const currentIdx = list.indexOf(activePlayer);
        selectedPlayerIndex = (currentIdx + 1) % list.length;
    }

    onActivePlayerChanged: {
        displayPosition = activePlayer ? (Number(activePlayer.position) || 0) : 0;
    }

    onIsStackTopChanged: {
        if (isStackTop && activePlayer) displayPosition = Number(activePlayer.position) || 0;
    }

    // Lightweight 1s progress ticker ONLY while playing, visible, and on top of stack
    Timer {
        interval: 1000
        running: root.visible && root.isStackTop && !!root.activePlayer && root.activePlayer.isPlaying
        repeat: true
        onTriggered: {
            if (root.activePlayer) {
                root.displayPosition = Number(root.activePlayer.position) || 0;
            }
        }
    }

    headerActions: [
        Rectangle {
            visible: (root.players || []).length > 1
            width: switchLabel.implicitWidth + 10
            height: 18
            radius: 3
            anchors.verticalCenter: parent.verticalCenter
            color: switchMouse.containsMouse ? Theme.alpha(Theme.primary, 0.2) : Theme.alpha(Theme.surface_variant, 0.7)

            Text {
                id: switchLabel
                anchors.centerIn: parent
                text: "󰓡 " + (root.players ? root.players.length : 0)
                color: Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: 9
            }

            MouseArea {
                id: switchMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.cyclePlayer()
            }
        },
        Text {
            visible: !!root.activePlayer
            anchors.verticalCenter: parent.verticalCenter
            text: root.activePlayer && root.activePlayer.isPlaying ? "●" : "○"
            color: root.activePlayer && root.activePlayer.isPlaying ? Theme.success : Theme.outline
            font.family: Theme.fontFamily
            font.pixelSize: 10
            leftPadding: 4
            rightPadding: 4
        }
    ]

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 10

        // Empty / idle state
        Item {
            visible: !root.activePlayer
            Layout.fillWidth: true
            Layout.fillHeight: true

            Column {
                anchors.centerIn: parent
                spacing: 4
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "󰝛"
                    color: Theme.outline
                    font.family: Theme.fontFamily
                    font.pixelSize: 26
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "No media playing"
                    color: Theme.on_surface_variant
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                }
            }
        }

        // Active player content
        RowLayout {
            visible: !!root.activePlayer
            Layout.fillWidth: true
            Layout.fillHeight: !root.showExpandedDetails
            spacing: 12

            // Album art thumbnail
            Rectangle {
                Layout.preferredWidth: root.artSize
                Layout.preferredHeight: root.artSize
                radius: 4
                color: Theme.surface_variant
                border.width: 1
                border.color: Theme.outline_variant
                clip: true

                Image {
                    id: artImg
                    anchors.fill: parent
                    source: (root.activePlayer && root.activePlayer.trackArtUrl) ? root.activePlayer.trackArtUrl : ""
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    sourceSize.width: 240
                    sourceSize.height: 240
                    visible: status === Image.Ready
                }

                Text {
                    anchors.centerIn: parent
                    text: {
                        const id = (root.activePlayer && root.activePlayer.identity) ? root.activePlayer.identity.toLowerCase() : "";
                        if (id.indexOf("spotify") !== -1) return "";
                        if (id.indexOf("firefox") !== -1 || id.indexOf("chromium") !== -1 || id.indexOf("brave") !== -1) return "󰖟";
                        return "󰝚";
                    }
                    color: Theme.primary
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.max(20, Math.round(root.artSize * 0.44))
                    visible: artImg.status !== Image.Ready
                }
            }

            // Track info + compact inline controls
            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 3

                Text {
                    visible: root.showExpandedDetails && !!root.activePlayer
                    Layout.fillWidth: true
                    text: root.activePlayer ? String(root.activePlayer.identity || "Player").toUpperCase() : ""
                    elide: Text.ElideRight
                    color: Theme.primary
                    font.family: Theme.fontFamily
                    font.pixelSize: 9
                    font.bold: true
                    font.letterSpacing: 0.6
                }

                Text {
                    Layout.fillWidth: true
                    text: (root.activePlayer && root.activePlayer.trackTitle) ? root.activePlayer.trackTitle : "Unknown Track"
                    elide: Text.ElideRight
                    maximumLineCount: root.showExpandedDetails ? 2 : 1
                    wrapMode: root.showExpandedDetails ? Text.Wrap : Text.NoWrap
                    color: Theme.foreground
                    font.family: Theme.fontFamily
                    font.pixelSize: root.isCompact ? Theme.fontSizeSmall : Theme.fontSize
                    font.bold: true
                }

                Text {
                    Layout.fillWidth: true
                    text: (root.activePlayer && root.activePlayer.trackArtist) ? root.activePlayer.trackArtist : "Unknown Artist"
                    elide: Text.ElideRight
                    color: Theme.on_surface_variant
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                }

                Text {
                    visible: root.showExpandedDetails && !!(root.activePlayer && root.activePlayer.trackAlbum)
                    Layout.fillWidth: true
                    text: (root.activePlayer && root.activePlayer.trackAlbum) ? root.activePlayer.trackAlbum : ""
                    elide: Text.ElideRight
                    color: Theme.outline
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                }

                Item { Layout.fillHeight: true }

                // Compact inline controls row (shown when NOT expanded)
                RowLayout {
                    visible: !root.showExpandedDetails
                    spacing: 10

                    Rectangle {
                        width: 24
                        height: 24
                        radius: 4
                        color: cPrevMouse.containsMouse ? Theme.surface_variant : "transparent"
                        Text {
                            anchors.centerIn: parent
                            text: "󰒮"
                            font.family: Theme.fontFamily
                            font.pixelSize: 14
                            color: root.activePlayer && root.activePlayer.canGoPrevious ? Theme.foreground : Theme.outline
                        }
                        MouseArea {
                            id: cPrevMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: if (root.activePlayer) root.activePlayer.previous()
                        }
                    }

                    Rectangle {
                        width: 28
                        height: 28
                        radius: 14
                        color: cPlayMouse.containsMouse ? Theme.primary : Theme.surface_variant
                        border.width: 1
                        border.color: Theme.outline
                        Text {
                            anchors.centerIn: parent
                            text: root.activePlayer && root.activePlayer.isPlaying ? "󰏤" : "󰐊"
                            font.family: Theme.fontFamily
                            font.pixelSize: 14
                            color: cPlayMouse.containsMouse ? Theme.on_primary : Theme.foreground
                        }
                        MouseArea {
                            id: cPlayMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: if (root.activePlayer) root.activePlayer.togglePlaying()
                        }
                    }

                    Rectangle {
                        width: 24
                        height: 24
                        radius: 4
                        color: cNextMouse.containsMouse ? Theme.surface_variant : "transparent"
                        Text {
                            anchors.centerIn: parent
                            text: "󰒭"
                            font.family: Theme.fontFamily
                            font.pixelSize: 14
                            color: root.activePlayer && root.activePlayer.canGoNext ? Theme.foreground : Theme.outline
                        }
                        MouseArea {
                            id: cNextMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: if (root.activePlayer) root.activePlayer.next()
                        }
                    }
                }
            }
        }

        // Expanded progress bar + large transport controls
        ColumnLayout {
            visible: !!root.activePlayer && root.showExpandedDetails
            Layout.fillWidth: true
            spacing: 6

            ColumnLayout {
                visible: !!root.activePlayer && root.activePlayer.lengthSupported && root.activePlayer.length > 0
                Layout.fillWidth: true
                spacing: 3

                Rectangle {
                    id: progressTrack
                    Layout.fillWidth: true
                    height: 5
                    radius: 2.5
                    color: Theme.surface_variant

                    Rectangle {
                        width: (root.activePlayer && root.activePlayer.length > 0)
                            ? Math.max(0, Math.min(parent.width, parent.width * (root.displayPosition / root.activePlayer.length)))
                            : 0
                        height: parent.height
                        radius: 2.5
                        color: Theme.primary
                        Behavior on width { NumberAnimation { duration: 150 } }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        text: root.formatTime(root.displayPosition)
                        color: Theme.outline
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                    }
                    Item { Layout.fillWidth: true }
                    Text {
                        text: root.activePlayer ? root.formatTime(root.activePlayer.length) : "0:00"
                        color: Theme.outline
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                    }
                }
            }

            RowLayout {
                Layout.alignment: Qt.AlignHCenter
                spacing: 22

                Rectangle {
                    width: 34
                    height: 34
                    radius: 4
                    color: ePrevMouse.containsMouse ? Theme.surface_variant : "transparent"
                    Text {
                        anchors.centerIn: parent
                        text: "󰒮"
                        font.family: Theme.fontFamily
                        font.pixelSize: 19
                        color: root.activePlayer && root.activePlayer.canGoPrevious ? Theme.foreground : Theme.outline
                    }
                    MouseArea {
                        id: ePrevMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: if (root.activePlayer) root.activePlayer.previous()
                    }
                }

                Rectangle {
                    width: 42
                    height: 42
                    radius: 21
                    color: ePlayMouse.containsMouse ? Theme.primary : Theme.surface_variant
                    border.width: 1
                    border.color: Theme.primary
                    Text {
                        anchors.centerIn: parent
                        text: root.activePlayer && root.activePlayer.isPlaying ? "󰏤" : "󰐊"
                        font.family: Theme.fontFamily
                        font.pixelSize: 20
                        color: ePlayMouse.containsMouse ? Theme.on_primary : Theme.foreground
                    }
                    MouseArea {
                        id: ePlayMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: if (root.activePlayer) root.activePlayer.togglePlaying()
                    }
                }

                Rectangle {
                    width: 34
                    height: 34
                    radius: 4
                    color: eNextMouse.containsMouse ? Theme.surface_variant : "transparent"
                    Text {
                        anchors.centerIn: parent
                        text: "󰒭"
                        font.family: Theme.fontFamily
                        font.pixelSize: 19
                        color: root.activePlayer && root.activePlayer.canGoNext ? Theme.foreground : Theme.outline
                    }
                    MouseArea {
                        id: eNextMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: if (root.activePlayer) root.activePlayer.next()
                    }
                }
            }
        }
    }
}
