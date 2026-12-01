import QtQuick
import ".."

BarIconModule {
    popupName: "bluetooth"
    glyph: BluetoothPower.icon
    glyphColor: BluetoothPower.enabled ? fgColor : mutedColor
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    tooltipText: {
        if (!BluetoothPower.enabled) return "Bluetooth: Off\nRight-click to enable";
        if (BluetoothPower.hasConnectedDevice) {
            const dev = BluetoothPower.connectedDevice;
            const name = String(dev.name || dev.address || "Connected");
            const bat = (dev.batteryAvailable && dev.battery >= 0) ? (" · " + Math.round(dev.battery * 100) + "%") : "";
            return "Bluetooth: " + name + bat;
        }
        return "Bluetooth: On (No device connected)";
    }
    onClicked: (mouse) => {
        if (mouse.button === Qt.RightButton) BluetoothPower.toggle();
        else togglePopup();
    }
}
