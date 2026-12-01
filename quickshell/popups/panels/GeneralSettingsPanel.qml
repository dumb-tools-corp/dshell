import QtQuick
import QtQuick.Layouts
import Quickshell
import "../.."
import ".."

// General Settings submenu (Bar behaviour, widget visibility, hidden tray restore).
ColumnLayout {
    id: root

    property bool showBack: true
    signal backClicked()

    readonly property var barWidgets: [
        { label: "Workspaces",    key: "showWorkspaces" },
        { label: "Layout Mode",   key: "showLayout" },
        { label: "Media",         key: "showMpris" },
        { label: "Activity Pill",    key: "showActivityPill" },
        { label: "System Telemetry", key: "showSystemTelemetry" },
        { label: "Clock",            key: "showClock" },
        { label: "System Tray",   key: "showTray" },
        { label: "Caffeine",      key: "showCaffeine" },
        { label: "Wi-Fi",         key: "showNetwork" },
        { label: "Bluetooth",     key: "showBluetooth" },
        { label: "Notifications", key: "showNotificationsBell" },
        { label: "Battery",       key: "showBattery" }
    ]

    spacing: 12

    PanelHeader {
        showBack: root.showBack
        glyph: "󰒓"
        title: "General Settings"
        onBackClicked: root.backClicked()
    }

    Divider {}

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 10

        SectionLabel { title: "BEHAVIOUR" }

        RowLayout {
            Layout.fillWidth: true
            Text { Layout.fillWidth: true; text: "Transparent top bar"; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; color: Theme.foreground }
            ToggleSwitch {
                checked: Config.barTransparent
                onToggled: {
                    const next = !Config.barTransparent;
                    Config.set("barTransparent", next);
                    if (next && Config.barOpacity >= 0.7) Config.set("barOpacity", 0.0);
                    else if (!next && Config.barOpacity < 0.5) Config.set("barOpacity", 1.0);
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Text { Layout.fillWidth: true; text: "Auto-color bar text"; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; color: Theme.foreground }
            ToggleSwitch {
                checked: Config.barSmartContrast
                onToggled: Config.set("barSmartContrast", !Config.barSmartContrast)
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Text { Layout.fillWidth: true; text: "Auto-color folder names"; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; color: Theme.foreground }
            ToggleSwitch {
                checked: Config.folderSmartContrast
                onToggled: Config.set("folderSmartContrast", !Config.folderSmartContrast)
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Text { Layout.fillWidth: true; text: "Auto-hide bar"; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; color: Theme.foreground }
            ToggleSwitch {
                checked: Config.autoHideBar
                onToggled: Config.set("autoHideBar", !Config.autoHideBar)
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Text { Layout.fillWidth: true; text: "Bottom bar position"; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; color: Theme.foreground }
            ToggleSwitch {
                checked: Config.barPosition === "bottom"
                onToggled: Config.set("barPosition", Config.barPosition === "bottom" ? "top" : "bottom")
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Text { Layout.fillWidth: true; text: "Desktop widgets"; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; color: Theme.foreground }
            ToggleSwitch {
                checked: Config.desktopWidgetsEnabled
                onToggled: Config.set("desktopWidgetsEnabled", !Config.desktopWidgetsEnabled)
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Text { Layout.fillWidth: true; text: "Clock weekday format"; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; color: Theme.foreground }
            ToggleSwitch {
                checked: Config.clockFormat === "weekday"
                onToggled: Config.set("clockFormat", Config.clockFormat === "weekday" ? "time" : "weekday")
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Text { Layout.fillWidth: true; text: "Collapsible system tray"; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; color: Theme.foreground }
            ToggleSwitch {
                checked: Config.trayCollapsible
                onToggled: Config.set("trayCollapsible", !Config.trayCollapsible)
            }
        }
    }

    Divider {}

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8

        SectionLabel { title: "BAR WIDGETS" }

        Repeater {
            model: root.barWidgets
            delegate: RowLayout {
                id: bwRow
                required property var modelData
                Layout.fillWidth: true

                Text {
                    Layout.fillWidth: true
                    text: bwRow.modelData.label
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.foreground
                }

                ToggleSwitch {
                    checked: !!Config[bwRow.modelData.key]
                    onToggled: Config.set(bwRow.modelData.key, !Config[bwRow.modelData.key])
                }
            }
        }
    }

    ColumnLayout {
        visible: Array.isArray(Config.trayHiddenApps) && Config.trayHiddenApps.length > 0
        Layout.fillWidth: true
        spacing: 6

        Divider {}
        SectionLabel { title: "HIDDEN TRAY APPS" }

        Repeater {
            model: Array.isArray(Config.trayHiddenApps) ? Config.trayHiddenApps : []
            delegate: RowLayout {
                id: hidRow
                required property string modelData
                Layout.fillWidth: true
                spacing: 8

                Text {
                    Layout.fillWidth: true
                    text: hidRow.modelData
                    elide: Text.ElideRight
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.foreground
                }

                Rectangle {
                    width: 48
                    height: 22
                    radius: Config.cornerRadius
                    color: unhideM.containsMouse ? Theme.primary : Theme.surface_variant
                    border.width: 1
                    border.color: Theme.outline_variant
                    Text {
                        anchors.centerIn: parent
                        text: "Show"
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        font.bold: true
                        color: unhideM.containsMouse ? Theme.on_primary : Theme.foreground
                    }
                    MouseArea {
                        id: unhideM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Config.unhideTrayApp(hidRow.modelData)
                    }
                }
            }
        }
    }

    Divider {}

    FooterButton {
        glyph: "󰒓"
        label: "Open All Settings…"
        onClicked: {
            Quickshell.execDetached(["quickshell", "ipc", "call", "popup", "close"]);
            Quickshell.execDetached(["quickshell", "ipc", "call", "settings", "open"]);
        }
    }
}
