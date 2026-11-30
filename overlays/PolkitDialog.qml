import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Services.Polkit
import ".."

// Native themed PolicyKit authentication agent (replaces polkit-gnome).
Scope {
    id: root

    property bool showPw: false
    property int shakeNonce: 0

    readonly property var targetScreen: {
        const fm = Hyprland.focusedMonitor;
        if (fm) {
            for (let i = 0; i < Quickshell.screens.length; i++)
                if (Quickshell.screens[i].name === fm.name) return Quickshell.screens[i];
        }
        return Quickshell.screens.length > 0 ? Quickshell.screens[0] : null;
    }

    PolkitAgent {
        id: agent
        onAuthenticationRequestStarted: {
            root.showPw = false;
        }
    }

    Connections {
        target: agent.flow
        ignoreUnknownSignals: true
        function onAuthenticationFailed() {
            root.shakeNonce++;
        }
    }

    LazyLoader {
        active: agent.isActive && !!agent.flow

        PanelWindow {
            id: win
            screen: root.targetScreen
            anchors { top: true; bottom: true; left: true; right: true }
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore

            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-polkit"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

            readonly property var flow: agent.flow

            function submit() {
                if (!win.flow || !win.flow.isResponseRequired) return;
                const val = pwIn.text;
                pwIn.text = "";
                win.flow.submit(val);
            }

            function cancel() {
                pwIn.text = "";
                if (win.flow) win.flow.cancelAuthenticationRequest();
            }

            Rectangle {
                anchors.fill: parent
                color: Qt.rgba(0, 0, 0, 0.56)

                MouseArea {
                    anchors.fill: parent
                    onClicked: pwIn.forceActiveFocus()
                }

                Rectangle {
                    id: card
                    anchors.centerIn: parent
                    width: 416
                    implicitHeight: cardCol.implicitHeight + 36
                    height: implicitHeight
                    radius: Config.cornerRadius
                    color: Theme.surface
                    border.width: 1
                    border.color: Theme.outline_variant

                    SequentialAnimation {
                        id: shakeAnim
                        NumberAnimation { target: card; property: "anchors.horizontalCenterOffset"; to: -10; duration: 45 }
                        NumberAnimation { target: card; property: "anchors.horizontalCenterOffset"; to: 10;  duration: 55 }
                        NumberAnimation { target: card; property: "anchors.horizontalCenterOffset"; to: -6;  duration: 50 }
                        NumberAnimation { target: card; property: "anchors.horizontalCenterOffset"; to: 0;   duration: 45 }
                    }

                    Connections {
                        target: root
                        function onShakeNonceChanged() {
                            shakeAnim.restart();
                            pwIn.text = "";
                            pwIn.forceActiveFocus();
                        }
                    }

                    ColumnLayout {
                        id: cardCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 18
                        spacing: 14

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 12

                            Rectangle {
                                Layout.preferredWidth: 42
                                Layout.preferredHeight: 42
                                radius: Config.cornerRadius
                                color: Theme.alpha(Theme.primary, 0.16)
                                border.width: 1
                                border.color: Theme.alpha(Theme.primary, 0.45)

                                Text {
                                    anchors.centerIn: parent
                                    text: "󰌾"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 20
                                    color: Theme.primary
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 2
                                Text {
                                    Layout.fillWidth: true
                                    text: "Authentication Required"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeLarge
                                    font.bold: true
                                    color: Theme.foreground
                                }
                                Text {
                                    Layout.fillWidth: true
                                    visible: text.length > 0
                                    text: win.flow ? String(win.flow.actionId || "") : ""
                                    elide: Text.ElideMiddle
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 9
                                    color: Theme.on_surface_variant
                                }
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            text: win.flow ? String(win.flow.message || "Enter your password to authorize this action.") : ""
                            wrapMode: Text.Wrap
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                            color: Theme.foreground
                        }

                        // Password input box
                        Rectangle {
                            Layout.fillWidth: true
                            height: 40
                            radius: Config.cornerRadius
                            color: Theme.surface_variant
                            border.width: 1
                            border.color: pwIn.activeFocus ? Theme.primary : Theme.outline_variant
                            clip: true

                            Rectangle {
                                anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                                height: 2
                                color: (win.flow && (win.flow.failed || win.flow.supplementaryIsError)) ? Theme.error : Theme.primary
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 6
                                anchors.bottomMargin: 2
                                spacing: 6

                                TextInput {
                                    id: pwIn
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    verticalAlignment: Text.AlignVCenter
                                    focus: true
                                    echoMode: (root.showPw || (win.flow && win.flow.responseVisible)) ? TextInput.Normal : TextInput.Password
                                    passwordCharacter: "•"
                                    color: Theme.foreground
                                    selectionColor: Theme.primary
                                    selectedTextColor: Theme.on_primary
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSize
                                    clip: true
                                    onAccepted: win.submit()
                                    Keys.onEscapePressed: win.cancel()

                                    Component.onCompleted: Qt.callLater(() => forceActiveFocus())

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        visible: pwIn.text.length === 0
                                        text: (win.flow && win.flow.inputPrompt) ? win.flow.inputPrompt : "Password"
                                        color: Theme.on_surface_variant
                                        font: pwIn.font
                                    }
                                }

                                Rectangle {
                                    width: 28; height: 28; radius: Config.cornerRadius
                                    color: eyeM.containsMouse ? Theme.alpha(Theme.foreground, 0.1) : "transparent"
                                    Text { anchors.centerIn: parent; text: root.showPw ? "󰈉" : "󰈈"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 13 }
                                    MouseArea {
                                        id: eyeM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                        onPressed: root.showPw = true
                                        onReleased: { root.showPw = false; pwIn.forceActiveFocus(); }
                                        onCanceled: root.showPw = false
                                    }
                                }
                            }
                        }

                        Text {
                            visible: text.length > 0
                            Layout.fillWidth: true
                            wrapMode: Text.Wrap
                            text: {
                                if (!win.flow) return "";
                                if (win.flow.supplementaryMessage && win.flow.supplementaryMessage.length > 0)
                                    return win.flow.supplementaryMessage;
                                if (win.flow.failed) return "Authentication failed. Please try again.";
                                return "";
                            }
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.bold: true
                            color: (win.flow && (win.flow.failed || win.flow.supplementaryIsError)) ? Theme.error : Theme.on_surface_variant
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Item { Layout.fillWidth: true }

                            Rectangle {
                                width: 92; height: 32; radius: Config.cornerRadius
                                color: cM.containsMouse ? Theme.surface_variant : "transparent"
                                border.width: 1; border.color: Theme.outline_variant
                                Text { anchors.centerIn: parent; text: "Cancel"; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall }
                                MouseArea { id: cM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.cancel() }
                            }

                            Rectangle {
                                width: 118; height: 32; radius: Config.cornerRadius
                                color: aM.containsMouse ? Qt.lighter(Theme.primary, 1.1) : Theme.primary
                                Text { anchors.centerIn: parent; text: "Authenticate"; color: Theme.on_primary; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true }
                                MouseArea { id: aM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.submit() }
                            }
                        }
                    }
                }
            }
        }
    }
}
