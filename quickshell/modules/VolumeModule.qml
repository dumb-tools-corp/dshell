import QtQuick
import Quickshell
import ".."

BarIconModule {
    popupName: "volume"
    glyph: Audio.volumeIcon
    glyphColor: Audio.sinkMuted ? mutedColor : fgColor
    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
    tooltipText: {
        const dev = Audio.nodeLabel(Audio.sink, "Output");
        const vol = Audio.sinkMuted ? "Muted" : (Math.round(Audio.sinkVolume * 100) + "%");
        let lines = ["Volume: " + vol, dev];
        const streams = Audio.appStreams || [];
        if (streams.length > 0) {
            const shown = Math.min(3, streams.length);
            for (let i = 0; i < shown; i++) {
                const st = streams[i];
                const nm = Audio.nodeLabel(st, "App");
                const sv = (st && st.audio) ? (st.audio.muted ? "muted" : (Math.round(st.audio.volume * 100) + "%")) : "";
                lines.push("· " + nm + (sv ? (" " + sv) : ""));
            }
        }
        if ((Audio.outputDevices || []).length > 1) {
            lines.push("Middle-click to switch output");
        }
        return lines.join("\n");
    }

    onClicked: (mouse) => {
        if (mouse.button === Qt.RightButton) {
            // Keep OSD and icon in sync with the hardware mute keybind.
            Quickshell.execDetached(["prgnotifier", "volume", "toggle"]);
        } else if (mouse.button === Qt.MiddleButton) {
            Audio.cycleOutputDevice();
        } else {
            togglePopup();
        }
    }

    onWheelScrolled: (wheel) => {
        Audio.stepSinkVolume(wheel.angleDelta.y > 0 ? 0.05 : -0.05);
    }
}
