import QtQuick
import ".."

BarIconModule {
    popupName: "bluetooth"
    glyph: BluetoothPower.icon
    glyphColor: BluetoothPower.enabled ? fgColor : mutedColor
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    onClicked: (mouse) => {
        if (mouse.button === Qt.RightButton) BluetoothPower.toggle();
        else togglePopup();
    }
}
