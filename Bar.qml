import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import "modules"
import "popups"

PanelWindow {
    id: barWindow

    required property var modelData
    screen: modelData

    anchors {
        top: true
        left: true
        right: true
    }
    margins {
        left: Theme.barMargin
        right: Theme.barMargin
        top: Theme.barMargin
    }

    implicitHeight: Theme.barHeight
    color: "transparent"

    // In auto-hide mode, reserve zero screen space so tiled/maximized apps never
    // resize, and float on Overlay so the sliding bar sits cleanly on top of apps.
    exclusionMode: Config.autoHideBar ? ExclusionMode.Ignore : ExclusionMode.Auto
    WlrLayershell.layer: Config.autoHideBar ? WlrLayer.Overlay : WlrLayer.Top
    WlrLayershell.namespace: "quickshell"

    // When auto-hidden, shrink the Wayland input region to a 2px top hover edge
    // so clicks pass straight through to browser tabs / app titlebars underneath.
    mask: Region {
        item: inputMaskItem
    }

    property string activePopup: ""
    property var trayItem: null
    property var trayAnchor: null
    readonly property bool pointerInsideBar: hoverSensor.hovered

    // Auto-hide keeps a tiny hover target at the top edge so the bar can
    // always be revealed without reserving the full bar height.
    property bool barShown: !Config.autoHideBar
    readonly property int revealHeight: 2

    Item {
        id: inputMaskItem
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: (Config.autoHideBar && !barWindow.barShown) ? barWindow.revealHeight : barWindow.height
    }

    Timer {
        id: hideTimer
        interval: 380
        repeat: false
        onTriggered: {
            if (Config.autoHideBar
                    && !hoverSensor.hovered
                    && barWindow.activePopup === "") {
                barWindow.barShown = false;
            }
        }
    }

    Component.onCompleted: {
        if (Config.autoHideBar) {
            barShown = false;
            hideTimer.start();
        }
    }

    Connections {
        target: Config

        function onAutoHideBarChanged() {
            if (!Config.autoHideBar) {
                hideTimer.stop();
                barWindow.barShown = true;
            } else if (!hoverSensor.hovered && barWindow.activePopup === "") {
                hideTimer.restart();
            }
        }
    }

    onActivePopupChanged: {
        if (activePopup !== "") {
            hideTimer.stop();
            barWindow.barShown = true;
        } else if (Config.autoHideBar && !hoverSensor.hovered) {
            hideTimer.restart();
        }
    }

    // Clicks pass through the transparent bar area except where modules
    // provide their own controls. This area only handles empty-space clicks.
    MouseArea {
        anchors.fill: parent
        z: -1
        onClicked: barWindow.activePopup = ""
    }

    // HoverHandler observes pointer movement without sitting above the
    // modules or intercepting their hover and click interactions.
    Item {
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: (Config.autoHideBar && !barWindow.barShown) ? barWindow.revealHeight : parent.height
        z: 10

        HoverHandler {
            id: hoverSensor

            onHoveredChanged: {
                if (hovered) {
                    hideTimer.stop();
                    barWindow.barShown = true;
                } else if (Config.autoHideBar && barWindow.activePopup === "") {
                    hideTimer.restart();
                }
            }
        }
    }

    Item {
        id: barContent
        width: parent.width
        height: parent.height
        y: (Config.autoHideBar && !barWindow.barShown) ? -Theme.barHeight : 0
        opacity: (Config.autoHideBar && !barWindow.barShown) ? 0.0 : 1.0

        Behavior on y {
            NumberAnimation {
                duration: 200
                easing.type: Easing.OutCubic
            }
        }
        Behavior on opacity {
            NumberAnimation {
                duration: 160
                easing.type: Easing.OutCubic
            }
        }

        // Background surface slides with barContent so hidden state is completely invisible.
        Rectangle {
            anchors.fill: parent
            color: Config.autoHideBar ? Theme.alpha(Theme.surface, 0.95) : Theme.surface
            border.width: Config.autoHideBar ? 1 : 0
            border.color: Theme.outline_variant
        }

        Row {
            id: leftModules
            anchors.left: parent.left
            anchors.leftMargin: 0
            anchors.verticalCenter: parent.verticalCenter
            spacing: 0

            Workspaces {
                parentBar: barWindow
                visible: Config.showWorkspaces
            }

            MprisModule {
                id: mprisMod
                parentBar: barWindow
                visible: Config.showMpris
            }
        }

        ClockModule {
            id: clockMod
            anchors.centerIn: parent
            parentBar: barWindow
            visible: Config.showClock
        }

        Row {
            id: rightModules
            anchors.right: parent.right
            anchors.rightMargin: 2
            anchors.verticalCenter: parent.verticalCenter
            spacing: 0

            BluetoothModule {
                id: btMod
                parentBar: barWindow
                visible: Config.showBluetooth
            }

            CaffeineModule {
                parentBar: barWindow
                visible: Config.showCaffeine
            }

            NetworkModule {
                id: netMod
                parentBar: barWindow
                visible: Config.showNetwork
            }

            // Keep the subtle separators between the right-side status groups.
            Item {
                width: 10
                height: Theme.barHeight
                Rectangle {
                    anchors.centerIn: parent
                    width: 1
                    height: 14
                    radius: 1
                    color: Theme.outline
                }
            }

            VolumeModule {
                id: volMod
                parentBar: barWindow
            }

            Item {
                width: Config.showBattery ? 10 : 0
                height: Theme.barHeight
                visible: Config.showBattery
                Rectangle {
                    anchors.centerIn: parent
                    width: 1
                    height: 14
                    radius: 1
                    color: Theme.outline
                }
            }

            BatteryModule {
                id: batMod
                parentBar: barWindow
                visible: Config.showBattery
            }
        }
    }

    // Popup windows are expensive layer surfaces with their own object trees.
    // Only the selected popup exists; closing it destroys its object tree.
    LazyLoader {
        activeAsync: barWindow.activePopup === "wifi"
        WifiPopup {
            parentBar: barWindow
            anchorItem: netMod
        }
    }

    LazyLoader {
        activeAsync: barWindow.activePopup === "volume"
        VolumePopup {
            parentBar: barWindow
            anchorItem: volMod
        }
    }

    LazyLoader {
        activeAsync: barWindow.activePopup === "bluetooth"
        BluetoothPopup {
            parentBar: barWindow
            anchorItem: btMod
        }
    }

    // Keep the power popup pre-rendered so its controls and profile state are
    // ready before it is shown. Only the layer surface visibility changes.
    BatteryPopup {
        visible: barWindow.activePopup === "battery"
        parentBar: barWindow
        anchorItem: batMod
    }

    LazyLoader {
        activeAsync: barWindow.activePopup === "traymenu"
        TrayMenuPopup {
            parentBar: barWindow
            anchorItem: barWindow.trayAnchor
        }
    }

    LazyLoader {
        activeAsync: barWindow.activePopup === "calendar"
        CalendarPopup {
            parentBar: barWindow
            anchorItem: clockMod
        }
    }

    LazyLoader {
        activeAsync: barWindow.activePopup === "mpris"
        MprisPopup {
            parentBar: barWindow
            anchorItem: mprisMod
            player: mprisMod.activePlayer
        }
    }
}
