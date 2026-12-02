pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.Notifications
import ".."

// One-line status feedback and dsearch daemon event notifications.
// When Config.nativeOsdEnabled is on, transient shell status messages route directly
// into the in-process native OsdOverlay pill (zero notify-send spawn, zero overlap,
// and no Notification Center clutter).
Singleton {
    function inferGlyphAndTone(msg) {
        const low = String(msg || "").toLowerCase();
        if (low.indexOf("fail") >= 0 || low.indexOf("error") >= 0 || low.indexOf("cancel") >= 0) {
            return { glyph: "󰅙", tone: "error" };
        }
        if (low.indexOf("power profile") >= 0 || low.indexOf("power saver") >= 0 || low.indexOf("performance") >= 0 || low.indexOf("balanced") >= 0) {
            if (low.indexOf("performance") >= 0) return { glyph: "󰓅", tone: "error" };
            if (low.indexOf("saver") >= 0) return { glyph: "󰌪", tone: "success" };
            return { glyph: "󰾅", tone: "primary" };
        }
        if (low.indexOf("battery") >= 0 || low.indexOf("charge") >= 0 || low.indexOf("top-up") >= 0 || low.indexOf("topping") >= 0) {
            return { glyph: "󰁹", tone: "success" };
        }
        if (low.indexOf("copied") >= 0 || low.indexOf("clipboard") >= 0) {
            return { glyph: "󰅌", tone: "primary" };
        }
        if (low.indexOf("output:") >= 0 || low.indexOf("volume") >= 0 || low.indexOf("audio") >= 0) {
            return { glyph: "󰕾", tone: "primary" };
        }
        if (low.indexOf("bluetooth") >= 0 || low.indexOf("pair") >= 0) {
            return { glyph: "󰂯", tone: "primary" };
        }
        if (low.indexOf("wi-fi") >= 0 || low.indexOf("wifi") >= 0 || low.indexOf("vpn") >= 0 || low.indexOf("hotspot") >= 0) {
            return { glyph: "󰤨", tone: "primary" };
        }
        if (low.indexOf("stack") >= 0) {
            return { glyph: "󰓩", tone: "primary" };
        }
        if (low.indexOf("undo") >= 0 || low.indexOf("redo") >= 0 || low.indexOf("revert") >= 0 || low.indexOf("reset") >= 0) {
            return { glyph: "󰕌", tone: "warning" };
        }
        if (low.indexOf("folder") >= 0 || low.indexOf("pinned") >= 0 || low.indexOf("unpin") >= 0) {
            return { glyph: "󰉋", tone: "primary" };
        }
        if (low.indexOf("focus") >= 0 || low.indexOf("timer") >= 0 || low.indexOf("pomodoro") >= 0) {
            return { glyph: "󰔟", tone: "primary" };
        }
        if (low.indexOf("night") >= 0 || low.indexOf("presentation") >= 0) {
            return { glyph: "󰖔", tone: "warning" };
        }
        if (low.indexOf("sync") >= 0 || low.indexOf("reload") >= 0 || low.indexOf("index") >= 0) {
            return { glyph: "󰑐", tone: "primary" };
        }
        if (low.indexOf("removed") >= 0 || low.indexOf("deleted") >= 0 || low.indexOf("cleared") >= 0) {
            return { glyph: "󰆴", tone: "warning" };
        }
        return { glyph: "󰄬", tone: "primary" };
    }

    function status(message) {
        if (!message) return;
        const msg = String(message);
        if (Config.nativeOsdEnabled) {
            const meta = inferGlyphAndTone(msg);
            ShellState.osdRequested(meta.glyph, msg, -1, meta.tone);
            return;
        }
        Quickshell.execDetached([
            "notify-send", "--app-name=Quickshell", "--expire-time=2000", msg
        ]);
    }

    function send(summary, body, opts) {
        const sum = String(summary || "").trim();
        const b = String(body || "").trim();
        if (!sum && !b) return;
        const o = (opts && typeof opts === "object") ? opts : ({});
        const nd = ShellState.notificationDaemon;
        if (nd && typeof nd.upsertLocal === "function") {
            let urg = NotificationUrgency.Normal;
            if (o.urgency !== undefined && o.urgency !== null) {
                if (typeof o.urgency === "string") {
                    const u = o.urgency.toLowerCase();
                    if (u === "low") urg = NotificationUrgency.Low;
                    else if (u === "critical") urg = NotificationUrgency.Critical;
                    else urg = NotificationUrgency.Normal;
                } else {
                    urg = Math.round(Number(o.urgency));
                }
            }
            const inferred = inferGlyphAndTone(sum + " " + b);
            const spec = {
                key: String(o.key || ""),
                appName: String(o.appName || "Quickshell"),
                summary: sum || b,
                body: sum ? b : "",
                icon: String(o.icon || ""),
                glyph: String(o.glyph || inferred.glyph || "󰂚"),
                urgency: urg,
                value: -1,
                timeout: (o.timeout !== undefined && o.timeout !== null) ? Number(o.timeout) : 6000,
                bypassDnd: !!o.bypassDnd
            };
            if (Array.isArray(o.actions)) spec.actions = o.actions;
            if (typeof o.onAction === "function") spec.onAction = o.onAction;
            if (typeof o.onDismiss === "function") spec.onDismiss = o.onDismiss;
            if (typeof o.onExpire === "function") spec.onExpire = o.onExpire;
            nd.upsertLocal(spec);
            return;
        }
        status(sum && b ? (sum + " — " + b) : (sum || b));
    }

    function dsearch(title, body, urgency, syncKey) {
        if (!title && !body) return;
        const urg = (urgency === "critical" || urgency === "low") ? urgency : "normal";
        const args = [
            "notify-send",
            "--app-name=dsearch",
            "--urgency=" + urg,
            "--expire-time=" + (urg === "critical" ? "0" : (urg === "low" ? "2600" : "4500"))
        ];
        if (syncKey) {
            args.push("-h", "string:x-canonical-private-synchronous:" + String(syncKey));
        }
        args.push(String(title || "dsearch"));
        if (body) args.push(String(body));
        Quickshell.execDetached(args);
    }
}
