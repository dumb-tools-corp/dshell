import QtQuick
import ".."

BarIconModule {
    popupName: "wifi"
    glyph: WifiState.networkIcon
    glyphColor: WifiState.isConnected ? fgColor : mutedColor
    onClicked: togglePopup()
}
