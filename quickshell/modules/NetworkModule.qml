import QtQuick
import ".."

BarIconModule {
    id: netMod

    popupName: "wifi"
    glyph: WifiState.networkIcon
    glyphColor: WifiState.hasInternet ? fgColor : mutedColor
    tooltipText: WifiState.tooltipText
    onClicked: togglePopup()

    // Subtle VPN / Tailscale indicator dot in top-right corner when a tunnel is active.
    Rectangle {
        visible: WifiState.anyVpnActive
        width: 5
        height: 5
        radius: Config.cornerRadius
        color: Theme.success
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.topMargin: 4
        anchors.rightMargin: 5
    }
}
