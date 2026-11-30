pragma Singleton
import QtQuick
import Quickshell
import ".."

// One-line status toasts and dsearch daemon event notifications delivered
// through Quickshell's NotificationDaemon (org.freedesktop.Notifications).
Singleton {
    function status(message) {
        if (!message) return;
        Quickshell.execDetached([
            "notify-send", "--app-name=Quickshell", "--expire-time=2000", String(message)
        ]);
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
