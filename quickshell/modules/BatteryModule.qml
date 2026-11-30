import QtQuick
import ".."

BarIconModule {
    popupName: "battery"
    glyph: Battery.icon
    glyphColor: (!Battery.hasBattery || Battery.plugged || Battery.percent > 40) ? fgColor : Battery.color
    onClicked: togglePopup()
}
