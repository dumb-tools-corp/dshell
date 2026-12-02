import QtQuick
import QtQuick.Layouts
import Quickshell
import "../.."
import ".."

// Reusable Audio & Mixer panel shared by VolumePopup (bar) and SettingsPopup (Control Center).
ColumnLayout {
    id: root

    property bool showBack: false
    signal backClicked()
    signal requestDismiss()

    spacing: 12

    PanelHeader {
        showBack: root.showBack
        glyph: ""
        title: "Audio & Mixer"
        onBackClicked: root.backClicked()
    }

    Divider {}

    // ---- OUTPUT VOLUME + DEVICE SWITCHER
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 6

        SectionLabel {
            title: "OUTPUT"
            detail: Audio.nodeLabel(Audio.sink, "Default Output")
        }

        QsSlider {
            glyph: Audio.volumeIcon
            value: Audio.sinkVolume
            muted: Audio.sinkMuted
            onGlyphClicked: Audio.toggleNodeMute(Audio.sink)
            onMoved: (v) => Audio.setNodeVolume(Audio.sink, v)
        }

        ColumnLayout {
            visible: Audio.outputDevices.length > 1
            Layout.fillWidth: true
            spacing: 4

            Repeater {
                model: Audio.outputDevices
                delegate: Rectangle {
                    id: sDev
                    required property var modelData
                    readonly property bool isCur: Audio.sink && modelData && Audio.sink.id === modelData.id

                    Layout.fillWidth: true
                    height: 28
                    radius: Config.cornerRadius
                    color: isCur ? Theme.alpha(Theme.primary, 0.16) : (sdM.containsMouse ? Theme.surface_variant : "transparent")
                    border.width: 1
                    border.color: isCur ? Theme.primary : Theme.outline_variant

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        spacing: 6
                        Text { text: sDev.isCur ? "󰄬" : "󰓃"; color: sDev.isCur ? Theme.primary : Theme.outline; font.family: Theme.fontFamily; font.pixelSize: 11 }
                        Text { Layout.fillWidth: true; text: Audio.nodeLabel(sDev.modelData, "Output"); elide: Text.ElideRight; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: sDev.isCur }
                    }

                    MouseArea {
                        id: sdM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Audio.setDefaultOutput(sDev.modelData)
                    }
                }
            }
        }
    }

    // ---- PER-APP VOLUME MIXER
    ColumnLayout {
        visible: Audio.appStreams.length > 0
        Layout.fillWidth: true
        spacing: 6

        Divider {}
        SectionLabel { title: "APPLICATIONS" }

        Repeater {
            model: Audio.appStreams
            delegate: ColumnLayout {
                id: appRow
                required property var modelData
                Layout.fillWidth: true
                spacing: 2

                Text {
                    Layout.fillWidth: true
                    text: Audio.nodeLabel(appRow.modelData, "App")
                    elide: Text.ElideRight
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    font.bold: true
                    color: Theme.foreground
                }

                QsSlider {
                    glyph: (appRow.modelData && appRow.modelData.audio && appRow.modelData.audio.muted) ? "" : "󰝚"
                    value: (appRow.modelData && appRow.modelData.audio) ? appRow.modelData.audio.volume : 1
                    muted: !!(appRow.modelData && appRow.modelData.audio && appRow.modelData.audio.muted)
                    onGlyphClicked: Audio.toggleNodeMute(appRow.modelData)
                    onMoved: (v) => Audio.setNodeVolume(appRow.modelData, v)
                }
            }
        }
    }

    Divider { visible: !!Audio.source }

    // ---- INPUT (MICROPHONE) + DEVICE SWITCHER
    ColumnLayout {
        visible: !!Audio.source
        Layout.fillWidth: true
        spacing: 6

        SectionLabel {
            title: "INPUT (MICROPHONE)"
            detail: Audio.nodeLabel(Audio.source, "Default Input")
            maxDetailWidth: 165
        }

        QsSlider {
            glyph: Audio.micIcon
            value: Audio.sourceVolume
            muted: Audio.sourceMuted
            onGlyphClicked: Audio.toggleNodeMute(Audio.source)
            onMoved: (v) => Audio.setNodeVolume(Audio.source, v)
        }

        ColumnLayout {
            visible: Audio.inputDevices.length > 1
            Layout.fillWidth: true
            spacing: 4

            Repeater {
                model: Audio.inputDevices
                delegate: Rectangle {
                    id: iDev
                    required property var modelData
                    readonly property bool isCur: Audio.source && modelData && Audio.source.id === modelData.id

                    Layout.fillWidth: true
                    height: 28
                    radius: Config.cornerRadius
                    color: isCur ? Theme.alpha(Theme.primary, 0.16) : (idM.containsMouse ? Theme.surface_variant : "transparent")
                    border.width: 1
                    border.color: isCur ? Theme.primary : Theme.outline_variant

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        spacing: 6
                        Text { text: iDev.isCur ? "󰄬" : "󰍬"; color: iDev.isCur ? Theme.primary : Theme.outline; font.family: Theme.fontFamily; font.pixelSize: 11 }
                        Text { Layout.fillWidth: true; text: Audio.nodeLabel(iDev.modelData, "Input"); elide: Text.ElideRight; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: iDev.isCur }
                    }

                    MouseArea {
                        id: idM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Audio.setDefaultInput(iDev.modelData)
                    }
                }
            }
        }
    }

    Divider {}

    FooterButton {
        glyph: "󰓃"
        label: "Open Audio Mixer (pulsemixer)"
        onClicked: {
            const term = String(Config.terminalCmd || "ghostty").trim();
            const base = term.split("/").pop().toLowerCase();
            let cmd;
            if (base === "ghostty") cmd = [term, "--class=floating", "-e", "pulsemixer"];
            else if (base === "kitty" || base === "alacritty") cmd = [term, "--class", "floating", "-e", "pulsemixer"];
            else if (base === "foot") cmd = [term, "--app-id=floating", "-e", "pulsemixer"];
            else if (base === "wezterm") cmd = [term, "start", "--class", "floating", "--", "pulsemixer"];
            else cmd = [term, "-e", "pulsemixer"];
            Quickshell.execDetached(cmd);
            root.requestDismiss();
        }
    }
}
