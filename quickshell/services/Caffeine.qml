pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Single source of truth for Caffeine (inhibit idle/sleep) flag state.
// Watches /tmp/caffeine_on created/removed by ~/.config/hypr/scripts/caffeine.sh.
Singleton {
    id: root

    readonly property string flagPath: "/tmp/caffeine_on"
    readonly property string scriptPath: Quickshell.env("HOME") + "/.config/hypr/scripts/caffeine.sh"
    property bool active: false

    function toggle() {
        if (!toggleProc.running) {
            toggleProc.command = [root.scriptPath, "toggle"];
            toggleProc.running = true;
        }
    }

    function setEnabled(wantOn) {
        const target = !!wantOn;
        if (target === root.active) return;
        fallbackTimer.wantOn = target;
        if (!toggleProc.running) {
            toggleProc.command = [root.scriptPath, target ? "on" : "off"];
            toggleProc.running = true;
        }
        fallbackTimer.restart();
    }

    function refresh() {
        flag.reload();
    }

    FileView {
        id: flag
        path: root.flagPath
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.active = true
        onLoadFailed: root.active = false
    }

    Timer {
        id: fallbackTimer
        property bool wantOn: false
        interval: 450
        repeat: false
        onTriggered: {
            flag.reload();
            if (root.active !== wantOn) root.toggle();
        }
    }

    Process {
        id: toggleProc
        command: [root.scriptPath, "toggle"]
        onExited: flag.reload()
    }
}
