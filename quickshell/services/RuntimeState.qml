pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Persistent runtime state store (~/.local/state/quickshell/runtime-state.json)
// so Pomodoro, QuickTimer, Stopwatch, FocusModes, and Notification history/DND
// survive Quickshell reloads, restarts, and session pauses.
Singleton {
    id: root

    readonly property string stateDir: Quickshell.env("HOME") + "/.local/state/quickshell"
    readonly property string statePath: stateDir + "/runtime-state.json"

    property bool isLoaded: false
    property var data: ({})
    property bool _dirty: false

    function get(key, fallback) {
        if (root.data && typeof root.data === "object" && root.data.hasOwnProperty(key)) {
            return root.data[key];
        }
        return fallback;
    }

    function set(key, value, immediate) {
        const next = Object.assign({}, root.data || ({}));
        if (value === undefined || value === null) {
            delete next[key];
        } else {
            next[key] = value;
        }
        root.data = next;
        root._dirty = true;
        if (immediate) flushNow();
        else saveTimer.restart();
    }

    function flushNow() {
        if (!root.isLoaded) return;
        saveTimer.stop();
        root._dirty = false;
        Quickshell.execDetached(["mkdir", "-p", root.stateDir]);
        stateFile.setText(JSON.stringify(root.data || ({}), null, 2));
    }

    Timer {
        id: saveTimer
        interval: 250
        repeat: false
        onTriggered: root.flushNow()
    }

    FileView {
        id: stateFile
        path: root.statePath
        watchChanges: false
        printErrors: false
        onLoaded: {
            try {
                const raw = String(text() || "").trim();
                const parsed = raw.length > 0 ? JSON.parse(raw) : ({});
                root.data = (parsed && typeof parsed === "object") ? parsed : ({});
            } catch (e) {
                root.data = ({});
            }
            root.isLoaded = true;
        }
        onLoadFailed: {
            root.data = ({});
            root.isLoaded = true;
        }
    }

    Component.onDestruction: {
        if (root._dirty) root.flushNow();
    }
}
