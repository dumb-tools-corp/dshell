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
    property bool _dirEnsured: false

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

    // Stale-while-revalidate snapshot cache for async/network desktop widgets.
    // Returns { hit, data, updatedAtMs, ageMs, stale }.
    function getCache(key, maxAgeMs, signature) {
        const raw = root.get("cache_" + key, null);
        if (!raw || typeof raw !== "object" || raw.data === undefined) {
            return { hit: false, data: null, updatedAtMs: 0, ageMs: 1e15, stale: true };
        }
        if (signature !== undefined && String(raw.signature || "") !== String(signature || "")) {
            return { hit: false, data: null, updatedAtMs: 0, ageMs: 1e15, stale: true };
        }
        const ts = Number(raw.updatedAtMs) || 0;
        const age = Math.max(0, Date.now() - ts);
        const ttl = Number(maxAgeMs) > 0 ? Number(maxAgeMs) : 600000;
        return {
            hit: true,
            data: raw.data,
            updatedAtMs: ts,
            ageMs: age,
            stale: ts <= 0 || age >= ttl
        };
    }

    function setCache(key, payload, signature) {
        root.set("cache_" + key, {
            data: payload,
            updatedAtMs: Date.now(),
            signature: signature !== undefined ? String(signature || "") : ""
        }, false);
    }

    function flushNow() {
        if (!root.isLoaded) return;
        saveTimer.stop();
        root._dirty = false;
        if (!root._dirEnsured) {
            root._dirEnsured = true;
            Quickshell.execDetached(["mkdir", "-p", root.stateDir]);
        }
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
            root._dirEnsured = true;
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
