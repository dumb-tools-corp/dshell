pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Single source of truth for Caffeine (inhibit idle/sleep) flag state.
// Watches /tmp/caffeine_on created/removed by ~/.config/hypr/scripts/caffeine.sh.
Singleton {
    id: root

    readonly property string flagPath: "/tmp/caffeine_on"
    property bool active: false

    function toggle() {
        if (!toggleProc.running) toggleProc.running = true;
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

    Process {
        id: toggleProc
        command: [Quickshell.env("HOME") + "/.config/hypr/scripts/caffeine.sh", "toggle"]
        onExited: flag.reload()
    }
}
