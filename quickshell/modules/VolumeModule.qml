import QtQuick
import Quickshell
import ".."

BarIconModule {
    popupName: "volume"
    glyph: Audio.volumeIcon
    glyphColor: Audio.sinkMuted ? mutedColor : fgColor
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    tooltipText: {
        const dev = Audio.nodeLabel(Audio.sink, "Output");
        const vol = Audio.sinkMuted ? "Muted" : (Math.round(Audio.sinkVolume * 100) + "%");
        return "Volume: " + vol + "\n" + dev;
    }

    onClicked: (mouse) => {
        if (mouse.button === Qt.RightButton) {
            // Keep OSD and icon in sync with the hardware mute keybind.
            Quickshell.execDetached(["prgnotifier", "volume", "toggle"]);
        } else {
            togglePopup();
        }
    }

    onWheelScrolled: (wheel) => {
        Audio.stepSinkVolume(wheel.angleDelta.y > 0 ? 0.05 : -0.05);
    }
}
