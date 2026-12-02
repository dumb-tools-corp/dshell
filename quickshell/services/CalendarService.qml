pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import ".."

// Lightweight background calendar companion for proactive reminders (10 min before events)
// and live next-event preview on the top bar Clock tooltip.
Singleton {
    id: root

    readonly property string dsearchApiBase: "http://127.0.0.1:17891"
    readonly property string tokenPath: Quickshell.env("HOME") + "/.local/state/dsearch/dsearch-api-token"
    property string apiToken: ""

    property var events: []          // [{ id, title, startMs, endMs, allDay }]
    property var nextEvent: null
    property string nextEventSummary: ""
    property var notifiedIds: ({})
    property var _xhr: null
    property bool _initialFetched: false

    function pad(n) { return (n < 10 ? "0" : "") + n; }

    function formatTime(ms) {
        const d = new Date(ms);
        return pad(d.getHours()) + ":" + pad(d.getMinutes());
    }

    function formatRelative(diffMs) {
        const mins = Math.max(0, Math.round(diffMs / 60000));
        if (mins <= 1) return "now";
        if (mins < 60) return "in " + mins + "m";
        const h = Math.floor(mins / 60);
        const r = mins % 60;
        return r > 0 ? ("in " + h + "h " + r + "m") : ("in " + h + "h");
    }

    function parsePayload(raw) {
        try {
            const parsed = JSON.parse(String(raw || "[]"));
            const arr = Array.isArray(parsed) ? parsed : (Array.isArray(parsed.events) ? parsed.events : []);
            const out = [];
            for (let i = 0; i < arr.length; i++) {
                const ev = arr[i];
                if (!ev || !ev.start) continue;
                const s = new Date(ev.start).getTime();
                if (isNaN(s)) continue;
                const e = ev.end ? new Date(ev.end).getTime() : (s + 3600000);
                out.push({
                    id: String(ev.id || (ev.title + "@" + s)),
                    title: String(ev.title || ev.summary || "Event"),
                    startMs: s,
                    endMs: isNaN(e) ? (s + 3600000) : e,
                    allDay: !!ev.allDay || !!ev.all_day
                });
            }
            out.sort((a, b) => a.startMs - b.startMs);
            root.events = out;
            root.evaluateUpcoming();
        } catch (e) {}
    }

    function evaluateUpcoming() {
        const now = Date.now();
        const horizon = now + 24 * 3600000;
        let upcoming = null;

        // Prune expired event IDs periodically so notifiedIds stays bounded across multi-day uptime.
        let nextNotified = null;
        const notifiedKeys = Object.keys(root.notifiedIds || ({}));
        for (let k = 0; k < notifiedKeys.length; k++) {
            const id = notifiedKeys[k];
            const exp = Number(root.notifiedIds[id]) || 0;
            if (exp > 0 && exp < now - 3600000) {
                if (!nextNotified) nextNotified = Object.assign({}, root.notifiedIds);
                delete nextNotified[id];
            }
        }

        for (let i = 0; i < root.events.length; i++) {
            const ev = root.events[i];
            if (ev.allDay) continue;
            if (ev.startMs >= now - 60000 && ev.startMs <= horizon) {
                if (!upcoming) upcoming = ev;
                const diff = ev.startMs - now;
                // Proactive 10-minute reminder toast (once per event)
                const alreadySent = nextNotified ? !!nextNotified[ev.id] : !!root.notifiedIds[ev.id];
                if (diff > 0 && diff <= 10 * 60000 && !alreadySent) {
                    if (!nextNotified) nextNotified = Object.assign({}, root.notifiedIds);
                    nextNotified[ev.id] = Math.max(ev.endMs || 0, ev.startMs + 3600000);
                    Notify.send(
                        "Upcoming · " + formatRelative(diff),
                        ev.title + " (" + formatTime(ev.startMs) + ")",
                        { appName: "Calendar", glyph: "󰃭", timeout: 8000 }
                    );
                }
            }
        }
        if (nextNotified) root.notifiedIds = nextNotified;
        root.nextEvent = upcoming;
        if (upcoming) {
            root.nextEventSummary = "Next: " + upcoming.title + " · " + formatTime(upcoming.startMs) + " (" + formatRelative(upcoming.startMs - now) + ")";
        } else {
            root.nextEventSummary = "";
        }
    }

    function refresh() {
        const now = new Date();
        const fromIso = now.getFullYear() + "-" + pad(now.getMonth() + 1) + "-" + pad(now.getDate());
        if (root._xhr) {
            try { root._xhr.abort(); } catch (e) {}
            root._xhr = null;
        }
        if (root.apiToken.length > 0) {
            const xhr = new XMLHttpRequest();
            xhr.open("GET", root.dsearchApiBase + "/api/calendar?from=" + encodeURIComponent(fromIso) + "&days=3");
            xhr.setRequestHeader("Authorization", "Bearer " + root.apiToken);
            root._xhr = xhr;
            xhr.onreadystatechange = function () {
                if (xhr !== root._xhr || xhr.readyState !== XMLHttpRequest.DONE) return;
                root._xhr = null;
                if (xhr.status >= 200 && xhr.status < 300) root.parsePayload(xhr.responseText);
            };
            xhr.send();
        } else if (!cliProc.running) {
            cliProc.command = ["sh", "-c", "dsearch calendar list --from \"$1\" --days 3 --json 2>/dev/null || echo '[]'", "sh", fromIso];
            cliProc.running = true;
        }
    }

    FileView {
        id: tokenFile
        path: root.tokenPath
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            startupFallbackTimer.stop();
            root.apiToken = String(text() || "").trim();
            root._initialFetched = true;
            root.refresh();
        }
        onLoadFailed: {
            startupFallbackTimer.stop();
            root.apiToken = "";
            if (!root._initialFetched) {
                root._initialFetched = true;
                root.refresh();
            }
        }
    }

    // Fallback initial fetch if tokenFile does not exist or fails to notify promptly
    Timer {
        id: startupFallbackTimer
        interval: 600
        running: true
        repeat: false
        onTriggered: {
            if (!root._initialFetched) {
                root._initialFetched = true;
                root.refresh();
            }
        }
    }

    Process {
        id: cliProc
        stdout: StdioCollector { onStreamFinished: root.parsePayload(text) }
    }

    // Refresh agenda from dsearch every 10 minutes
    Timer {
        interval: 600000
        running: true
        repeat: true
        onTriggered: root.refresh()
    }

    // Evaluate upcoming reminders & relative labels once per minute
    Timer {
        interval: 60000
        running: root.events.length > 0
        repeat: true
        onTriggered: root.evaluateUpcoming()
    }
}
