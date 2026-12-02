import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Services.Notifications
import ".."
import "../popups"

// Desktop notification daemon (org.freedesktop.Notifications), replacing SwayNC.
//
// - Cards appear bottom-centre and look like the old SwayNC popups (see popups/NotificationCard.qml).
// - Timeouts follow the SwayNC config: normal 5s, low 3s, critical stays until dismissed,
//   and an app-supplied timeout (notify-send -t) always wins.
// - A notification carrying a synchronous hint (x-canonical-private-synchronous, as sent by
//   prgnotifier and sysnotifier) replaces the card that has the same key in place.
// - The `value` hint (0-100) draws the OSD progress bar used by volume / brightness / mic.
// - The popup window only exists while at least one card is showing, so an idle daemon
//   costs almost nothing.
//
// Control from the shell:
//   qs ipc call notifications toggleDnd | setDnd true|false | isDnd | clear
Scope {
    id: root

    // Behaviour (mirrors ~/.config/swaync/config.json).
    readonly property int timeoutNormal: 5000
    readonly property int timeoutLow: 3000
    readonly property int maxVisible: 5
    readonly property int bottomMargin: 15
    readonly property int cardSpacing: 8

    // Do Not Disturb hides ordinary notifications. OSD cards (volume etc.) and
    // critical notifications still show.
    property bool dnd: false
    property bool centerOpen: false
    property bool groupByApp: true
    property var collapsedApps: ({})
    property int historyRev: 0
    property int unreadCount: 0
    property int nextHid: 1
    property bool _restored: false
    readonly property int maxHistory: 50

    function persistNotifState(immediate) {
        if (!root._restored) return;
        const items = [];
        const lim = Math.min(historyModel.count, root.maxHistory);
        for (let i = 0; i < lim; i++) {
            const it = historyModel.get(i);
            items.push({
                key: String(it.key || ""),
                appName: String(it.appName || "System"),
                summary: String(it.summary || ""),
                body: String(it.body || ""),
                icon: String(it.icon || ""),
                glyph: String(it.glyph || ""),
                urgency: Number(it.urgency) || 1,
                ts: Number(it.ts) || Date.now()
            });
        }
        RuntimeState.set("notifications", {
            dnd: root.dnd,
            unreadCount: root.unreadCount,
            history: items
        }, !!immediate);
    }

    function restoreNotifState() {
        if (!RuntimeState.isLoaded || root._restored) return;
        const saved = RuntimeState.get("notifications", null);
        if (saved && typeof saved === "object") {
            root.dnd = !!saved.dnd;
            const arr = Array.isArray(saved.history) ? saved.history : [];
            historyModel.clear();
            for (let i = 0; i < Math.min(arr.length, root.maxHistory); i++) {
                const it = arr[i];
                if (!it || typeof it !== "object") continue;
                historyModel.append({
                    hid: root.nextHid++,
                    key: String(it.key || ""),
                    appName: String(it.appName || "System"),
                    summary: String(it.summary || ""),
                    body: String(it.body || ""),
                    icon: String(it.icon || ""),
                    glyph: String(it.glyph || ""),
                    urgency: Number(it.urgency) || 1,
                    ts: Number(it.ts) || Date.now()
                });
            }
            root.unreadCount = Math.min(historyModel.count, Math.max(0, Number(saved.unreadCount) || 0));
            root.historyRev += 1;
        }
        root._restored = true;
    }

    onDndChanged: persistNotifState(true)
    Component.onCompleted: restoreNotifState()
    Component.onDestruction: persistNotifState(true)

    Connections {
        target: RuntimeState
        function onIsLoadedChanged() { if (RuntimeState.isLoaded) root.restoreNotifState(); }
    }

    // Live Notification objects by entry id. Kept out of the ListModel on purpose: the model
    // holds plain copies for rendering, this map is only used to act on the real objects.
    property var live: ({})
    // Local (in-process) notification callbacks by entry id (e.g. BatteryMonitor countdown).
    property var localCallbacks: ({})
    property int nextEid: 1

    ListModel { id: entries }
    ListModel { id: historyModel }
    readonly property alias history: historyModel

    function openCenter() {
        root.centerOpen = true;
        root.unreadCount = 0;
        root.persistNotifState(false);
    }
    function closeCenter() { root.centerOpen = false; }
    function toggleCenter() {
        if (root.centerOpen) closeCenter();
        else openCenter();
    }

    function recordHistory(data, isOsd) {
        if (isOsd) return;
        const k = String(data.key || "");
        if (k === "dnd" || k === "battery-critical") return;
        if (!data.summary && !data.body) return;
        if (k.length > 0) {
            for (let i = 0; i < historyModel.count; i++) {
                if (historyModel.get(i).key === k) {
                    historyModel.remove(i);
                    break;
                }
            }
        }
        historyModel.insert(0, {
            hid: root.nextHid++,
            key: k,
            appName: String(data.appName || "System"),
            summary: String(data.summary || ""),
            body: String(data.body || ""),
            icon: String(data.icon || ""),
            glyph: String(data.glyph || ""),
            urgency: Number(data.urgency) || 1,
            ts: Date.now()
        });
        while (historyModel.count > root.maxHistory) {
            historyModel.remove(historyModel.count - 1);
        }
        if (!root.centerOpen) root.unreadCount++;
        root.historyRev += 1;
        root.persistNotifState(false);
    }

    function removeHistory(hid) {
        for (let i = 0; i < historyModel.count; i++) {
            if (historyModel.get(i).hid === hid) {
                historyModel.remove(i);
                root.historyRev += 1;
                root.persistNotifState(false);
                return;
            }
        }
    }

    function removeAppHistory(appName) {
        const target = String(appName || "");
        let removed = false;
        for (let i = historyModel.count - 1; i >= 0; i--) {
            if (String(historyModel.get(i).appName || "System") === target) {
                historyModel.remove(i);
                removed = true;
            }
        }
        if (removed) {
            root.historyRev += 1;
            root.persistNotifState(false);
        }
    }

    function toggleAppCollapsed(appName) {
        const key = String(appName || "System");
        const next = Object.assign({}, root.collapsedApps || {});
        next[key] = !next[key];
        root.collapsedApps = next;
    }

    function buildGroupedHistory() {
        const _r = root.historyRev;
        const map = {};
        const order = [];
        for (let i = 0; i < historyModel.count; i++) {
            const it = historyModel.get(i);
            const app = String(it.appName || "System");
            const copy = {
                hid: it.hid,
                appName: app,
                summary: String(it.summary || ""),
                body: String(it.body || ""),
                icon: String(it.icon || ""),
                glyph: String(it.glyph || ""),
                urgency: Number(it.urgency) || 1,
                ts: Number(it.ts) || 0
            };
            if (!map[app]) {
                map[app] = { appName: app, icon: copy.icon, glyph: copy.glyph, latestTs: copy.ts, maxUrgency: copy.urgency, items: [] };
                order.push(app);
            } else if (!map[app].icon && copy.icon) {
                map[app].icon = copy.icon;
            }
            map[app].items.push(copy);
            if (copy.urgency > map[app].maxUrgency) map[app].maxUrgency = copy.urgency;
        }
        return order.map(k => map[k]);
    }

    function clearHistory() {
        historyModel.clear();
        root.unreadCount = 0;
        root.historyRev += 1;
        root.persistNotifState(true);
    }

    function formatAge(ts) {
        const diff = Math.max(0, Math.floor((Date.now() - Number(ts || 0)) / 1000));
        if (diff < 60) return "just now";
        if (diff < 3600) return Math.floor(diff / 60) + "m ago";
        if (diff < 86400) return Math.floor(diff / 3600) + "h ago";
        return Math.floor(diff / 86400) + "d ago";
    }

    // ---------------------------------------------------------------- helpers

    function indexOfEid(eid) {
        for (let i = 0; i < entries.count; i++)
            if (entries.get(i).eid === eid) return i;
        return -1;
    }

    function indexOfKey(key) {
        if (!key) return -1;
        for (let i = 0; i < entries.count; i++)
            if (entries.get(i).key === key) return i;
        return -1;
    }

    // Icon string for the card: embedded image, absolute path, or themed icon name.
    // Status notifications often come from small shell scripts without an app icon,
    // so infer a useful symbolic icon from their title/body as a fallback.
    function statusGlyph(n) {
        const summary = (n.summary || "").toLowerCase();
        const body = (n.body || "").toLowerCase();
        const text = summary + " " + body;

        if (text.includes("airplane") || text.includes("flight mode")) return "󰀝";
        if (text.includes("caffeine") || text.includes("keep awake")) return "󰅶";

        // Volume OSD: select the speaker glyph from the actual mute state or
        // percentage, rather than assigning the mute glyph to every volume toast.
        if (summary.includes("volume")) {
            if (body.includes("muted")) return "";
            const match = body.match(/(\d+)\s*%/);
            const rawHint = n.hints ? n.hints["value"] : undefined;
            const level = match ? Number(match[1]) : (rawHint !== undefined ? Number(rawHint) : NaN);
            if (Number.isFinite(level)) {
                if (level <= 0) return "";
                if (level <= 30) return "";
                if (level <= 70) return "";
                return "";
            }
            return "";
        }

        // Brightness OSD: crisp Nerd Font sun glyph matching the current level.
        if (summary.includes("brightness") || summary.includes("backlight")) {
            const match = body.match(/(\d+)\s*%/);
            const rawHint = n.hints ? n.hints["value"] : undefined;
            const level = match ? Number(match[1]) : (rawHint !== undefined ? Number(rawHint) : NaN);
            if (Number.isFinite(level)) {
                if (level <= 30) return "󰃞";
                if (level <= 70) return "󰃟";
                return "󰃠";
            }
            return "󰃠";
        }

        if (summary.includes("microphone") || summary === "mic") {
            return body.includes("muted") ? "󰍭" : "󰍬";
        }

        if (text.includes("mute")) return "";
        if (text.includes("caps lock") || text.includes("capslock")) return "󰪛";
        if (text.includes("mouse") || text.includes("touchpad") || text.includes("pointer")) return "󰍽";
        if (text.includes("inotify")) return "󰀦";
        if (text.includes("ocr")) return "󰋩";
        if (text.includes("browser page indexed") || text.includes("conversation captured")) return "󰖟";
        if (text.includes("battery") || text.includes("charger")) {
            if (text.includes("critical") || text.includes("sleeping")) return "󰂃";
            if (text.includes("charger") || text.includes("charging")) return "󰂄";
            return "󰁺";
        }
        if ((n.appName || "").toLowerCase() === "dsearch") return "󰍉";
        return "";
    }

    function iconSource(n) {
        // Prefer semantic Nerd Font glyphs for status notifications, even when
        // notify-send supplied an icon name in the notification image field.
        if (root.statusGlyph(n).length > 0) return "";
        if (n.image && n.image.length > 0) return n.image;
        const ic = n.appIcon || "";
        if (ic.length === 0) {
            return "";
        }
        if (ic.startsWith("/")) return "file://" + ic;
        if (ic.startsWith("file:") || ic.startsWith("image:")) return ic;
        return Quickshell.iconPath(ic, true);
    }

    // Milliseconds; 0 = never expires. Explicit app timeouts win.
    function timeoutFor(n, urgency) {
        const t = Number(n.expireTimeout);
        if (t === 0) return 0;
        if (t > 0) return t >= 100 ? Math.round(t) : Math.round(t * 1000);   // ms (or seconds, defensively)
        if (urgency === NotificationUrgency.Critical) return 0;
        return urgency === NotificationUrgency.Low ? root.timeoutLow : root.timeoutNormal;
    }

    function wire(n, eid) {
        // Fires when the client retracts the notification (CloseNotification) or we close it.
        // Ignore it if this object no longer owns the entry (replaced by a newer one).
        n.closed.connect(function () {
            if (root.live[eid] !== n) return;
            delete root.live[eid];
            root.removeEid(eid);
        });
    }

    function removeEid(eid) {
        const i = root.indexOfEid(eid);
        if (i >= 0) entries.remove(i);
    }

    function dismissEid(eid) {
        const n = root.live[eid];
        const cb = root.localCallbacks[eid];
        delete root.live[eid];
        delete root.localCallbacks[eid];
        root.removeEid(eid);
        if (n) n.dismiss();
        if (cb && cb.onDismiss) cb.onDismiss();
    }

    function expireEid(eid) {
        const n = root.live[eid];
        const cb = root.localCallbacks[eid];
        delete root.live[eid];
        delete root.localCallbacks[eid];
        root.removeEid(eid);
        if (n) n.expire();
        if (cb && cb.onExpire) cb.onExpire();
    }

    // Invoke an action by identifier, then close the card. "default" is the click action.
    function invoke(eid, identifier) {
        const cb = root.localCallbacks[eid];
        if (cb) {
            if (identifier === "default" && cb.ignoreDefaultClick) return;
            delete root.localCallbacks[eid];
            root.removeEid(eid);
            if (cb.onAction) cb.onAction(identifier);
            return;
        }
        const n = root.live[eid];
        if (n) {
            for (let i = 0; i < n.actions.length; i++) {
                if (n.actions[i].identifier === identifier) {
                    n.actions[i].invoke();
                    break;
                }
            }
        }
        root.dismissEid(eid);
    }

    // Create or replace an in-process notification card (no D-Bus/notify-send subprocess).
    function upsertLocal(spec) {
        const s = spec || ({});
        const key = String(s.key || "");
        const urgency = (s.urgency === undefined || s.urgency === null) ? NotificationUrgency.Normal : Math.round(Number(s.urgency));
        const hasVal = s.value !== undefined && s.value !== null && Number(s.value) >= 0;
        const value = hasVal ? Math.max(0, Math.min(100, Number(s.value))) : -1;
        const isOsd = value >= 0 || key.length > 0;

        if (root.dnd && !s.bypassDnd && !isOsd && urgency !== NotificationUrgency.Critical) return -1;

        const acts = Array.isArray(s.actions) ? s.actions : [];
        const timeout = (s.timeout !== undefined && s.timeout !== null)
                        ? Math.max(0, Math.round(Number(s.timeout)))
                        : (urgency === NotificationUrgency.Critical ? 0 : (urgency === NotificationUrgency.Low ? root.timeoutLow : root.timeoutNormal));

        const data = {
            key: key,
            appName: String(s.appName || "Quickshell"),
            summary: String(s.summary || ""),
            body: String(s.body || ""),
            icon: String(s.icon || ""),
            glyph: String(s.glyph || ""),
            urgency: urgency,
            value: value,
            timeout: timeout,
            actions: JSON.stringify(acts)
        };

        const cb = {
            ignoreDefaultClick: !!s.ignoreDefaultClick,
            onDismiss: s.onDismiss || null,
            onExpire: s.onExpire || null,
            onAction: s.onAction || null
        };

        const idx = root.indexOfKey(key);
        if (idx >= 0) {
            const eid = entries.get(idx).eid;
            const rev = entries.get(idx).rev + (s.preserveTimer ? 0 : 1);
            const old = root.live[eid];
            delete root.live[eid];
            if (old) old.dismiss();
            root.localCallbacks[eid] = cb;
            entries.set(idx, Object.assign({}, data, { rev: rev }));
            return eid;
        }

        const eid = root.nextEid++;
        root.localCallbacks[eid] = cb;
        entries.append(Object.assign({ eid: eid, rev: 0 }, data));

        while (entries.count > root.maxVisible) root.dismissEid(entries.get(0).eid);
        return eid;
    }

    // Fast in-place update for an existing local card (e.g. smooth countdown progress).
    function updateLocal(key, patch) {
        const idx = root.indexOfKey(key);
        if (idx < 0 || !patch) return false;
        for (const k in patch) {
            if (!patch.hasOwnProperty(k)) continue;
            if (k === "actions" && Array.isArray(patch[k])) {
                entries.setProperty(idx, "actions", JSON.stringify(patch[k]));
            } else {
                entries.setProperty(idx, k, patch[k]);
            }
        }
        return true;
    }

    // Programmatically remove a card by sync key without firing onDismiss.
    function closeLocal(key) {
        const idx = root.indexOfKey(key);
        if (idx < 0) return;
        const eid = entries.get(idx).eid;
        const n = root.live[eid];
        delete root.live[eid];
        delete root.localCallbacks[eid];
        entries.remove(idx);
        if (n) n.dismiss();
    }

    function clearAll() {
        while (entries.count > 0) root.dismissEid(entries.get(0).eid);
    }

    function announce(title, message) {
        if (Config.nativeOsdEnabled) {
            const lbl = message ? (String(title) + ": " + String(message)) : String(title);
            const ic = root.dnd ? "󰂛" : "󰂚";
            ShellState.osdRequested(ic, lbl, -1, root.dnd ? "warning" : "primary");
            return;
        }
        Quickshell.execDetached([
            "notify-send", "--app-name=Quickshell", "--expire-time=1500",
            "-h", "string:x-canonical-private-synchronous:dnd", title, message
        ]);
    }

    function isNativeOsdInterceptKey(key, summary, value) {
        if (value >= 0) return true;
        const k = String(key || "").trim().toLowerCase();
        if (k === "volume" || k === "brightness" || k === "light" || k === "mic" || k === "microphone"
                || k === "dnd" || k === "airplane" || k === "touchpad" || k === "display"
                || k === "reload" || k === "caffeine") {
            return true;
        }
        return false;
    }

    function add(n) {
        const h = n.hints || ({});
        const key = String(h["x-canonical-private-synchronous"] || h["synchronous"] || h["x-dunst-stack-tag"] || "");
        const rawValue = h["value"];
        const value = (rawValue === undefined || rawValue === null || rawValue === "")
                      ? -1 : Math.round(Math.max(0, Math.min(100, Number(rawValue))));
        const urgency = Math.round(Number(n.urgency));
        const isOsd = value >= 0 || key.length > 0;
        const isTransientOsd = value >= 0 || key === "dnd" || key === "volume" || key === "brightness" || key === "mic";

        // When native shell OSD is enabled, intercept legacy OSD / hardware toggle notifications
        // (e.g. prgnotifier, sysnotifier, value-bar hints) and route them cleanly to OsdOverlay
        // so there are never duplicate OSD cards.
        if (Config.nativeOsdEnabled && urgency !== NotificationUrgency.Critical
                && root.isNativeOsdInterceptKey(key, n.summary, value)) {
            const glyph = root.statusGlyph(n) || "󰕾";
            const s = String(n.summary || "").trim();
            const b = String(n.body || "").trim();
            const label = (s && b && b !== (value + "%")) ? (s + " · " + b) : (s || b);
            const low = (s + " " + b).toLowerCase();
            const tone = (low.indexOf("muted") >= 0 || low.indexOf("disabled") >= 0) ? "error"
                       : (low.indexOf("brightness") >= 0 || low.indexOf("light") >= 0) ? "warning"
                       : "primary";
            ShellState.osdRequested(glyph, label, value, tone);
            return;
        }

        const acts = [];
        for (let i = 0; i < n.actions.length; i++) {
            const a = n.actions[i];
            if (a.identifier !== "default") acts.push({ id: a.identifier, text: a.text });
        }

        const data = {
            key: key,
            appName: n.appName || "",
            summary: n.summary || "",
            body: n.body || "",
            icon: root.iconSource(n),
            glyph: root.statusGlyph(n),
            urgency: urgency,
            value: value,
            timeout: root.timeoutFor(n, urgency),
            actions: JSON.stringify(acts)
        };

        // Muted apps (non-critical, non-OSD) are dropped before history so they never pollute history or unreadCount.
        if (urgency !== NotificationUrgency.Critical && !isOsd && data.appName && Config.isNotificationAppMuted(data.appName)) {
            return;
        }

        root.recordHistory(data, isTransientOsd);

        // Not tracking a notification makes Quickshell drop it, so DND needs nothing more.
        if (urgency !== NotificationUrgency.Critical && root.dnd && !isOsd) return;

        n.tracked = true;

        // Same sync key as a card already on screen: update it in place, no flicker.
        const idx = root.indexOfKey(key);
        if (idx >= 0) {
            const eid = entries.get(idx).eid;
            const rev = entries.get(idx).rev + 1;
            const old = root.live[eid];
            delete root.localCallbacks[eid];
            root.live[eid] = n;                       // old object's closed handler now ignores itself
            if (old && old !== n) old.dismiss();
            root.wire(n, eid);
            entries.set(idx, Object.assign({}, data, { rev: rev }));
            return;
        }

        const eid = root.nextEid++;
        root.live[eid] = n;
        root.wire(n, eid);
        entries.append(Object.assign({ eid: eid, rev: 0 }, data));

        while (entries.count > root.maxVisible) root.dismissEid(entries.get(0).eid);
    }

    // ---------------------------------------------------------------- dsearch daemon events
    // Watches ~/.local/state/dsearch/events.jsonl with zero polling overhead to
    // surface browser captures, OCR batch completions, and inotify watch limits.
    property double lastDsearchEventId: -1
    property int _lastDsearchEventCount: -1

    function processDsearchEvents(raw) {
        const rawLines = String(raw || "").split("\n");
        const lines = [];
        for (let i = 0; i < rawLines.length; i++) {
            const trimmed = rawLines[i].trim();
            if (trimmed.length > 0) lines.push(trimmed);
        }
        if (lines.length === 0) {
            if (lastDsearchEventId < 0) lastDsearchEventId = 0;
            _lastDsearchEventCount = 0;
            return;
        }
        // On first load, jump cursor to the latest existing event so shell reloads
        // do not replay historical toasts.
        if (lastDsearchEventId < 0) {
            try {
                const last = JSON.parse(lines[lines.length - 1]);
                lastDsearchEventId = Number(last.id) || 0;
            } catch (e) {
                lastDsearchEventId = 0;
            }
            _lastDsearchEventCount = lines.length;
            return;
        }
        // Only parse newly appended lines; if the file was rotated/truncated, scan from 0.
        const startIdx = (_lastDsearchEventCount >= 0 && lines.length >= _lastDsearchEventCount)
            ? _lastDsearchEventCount
            : 0;
        _lastDsearchEventCount = lines.length;
        for (let i = startIdx; i < lines.length; i++) {
            try {
                const ev = JSON.parse(lines[i]);
                const id = Number(ev.id) || 0;
                if (id <= lastDsearchEventId) continue;
                lastDsearchEventId = id;
                const kind = String(ev.kind || "dsearch");
                if (kind === "ocr_complete") continue;
                const syncKey = kind === "inotify_limit" ? "dsearch-inotify" : "";
                Notify.dsearch(ev.title || "dsearch", ev.body || "", ev.urgency || "low", syncKey);
            } catch (e) {}
        }
    }

    FileView {
        id: dsearchEventsFile
        path: Quickshell.env("HOME") + "/.local/state/dsearch/events.jsonl"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.processDsearchEvents(text())
        onLoadFailed: {
            if (root.lastDsearchEventId < 0) root.lastDsearchEventId = 0;
            root._lastDsearchEventCount = 0;
        }
    }

    // ---------------------------------------------------------------- server

    NotificationServer {
        id: server
        keepOnReload: false
        actionsSupported: true
        bodySupported: true
        bodyMarkupSupported: false
        imageSupported: true
        persistenceSupported: false
        onNotification: (n) => root.add(n)
    }

    IpcHandler {
        target: "notifications"
        function toggleDnd(): void {
            root.dnd = !root.dnd;
            root.announce("Do Not Disturb", root.dnd ? "On" : "Off");
        }
        function setDnd(enabled: bool): void {
            root.dnd = enabled;
            root.announce("Do Not Disturb", root.dnd ? "On" : "Off");
        }
        function isDnd(): bool { return root.dnd; }
        function clear(): void { root.clearAll(); }
        function clearHistory(): void { root.clearHistory(); }
        function toggleCenter(): void { root.toggleCenter(); }
        function openCenter(): void { root.openCenter(); }
        function closeCenter(): void { root.closeCenter(); }
        function unread(): int { return root.unreadCount; }
    }

    // ---------------------------------------------------------------- window

    readonly property var targetScreen: {
        const fm = Hyprland.focusedMonitor;
        if (fm) {
            for (let i = 0; i < Quickshell.screens.length; i++)
                if (Quickshell.screens[i].name === fm.name) return Quickshell.screens[i];
        }
        return Quickshell.screens.length > 0 ? Quickshell.screens[0] : null;
    }

    LazyLoader {
        active: entries.count > 0

        PanelWindow {
            screen: root.targetScreen
            readonly property int baseBottomMargin: (Config.barPosition === "bottom" && !Config.autoHideBar)
                ? (Theme.barHeight + Theme.barMargin + Theme.popupGapBottom)
                : root.bottomMargin
            anchors.bottom: true
            margins.bottom: ShellState.osdVisible ? (baseBottomMargin + 60) : baseBottomMargin
            implicitWidth: Math.max(256, stack.implicitWidth)
            implicitHeight: stack.implicitHeight
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore

            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-notifications"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            Column {
                id: stack
                anchors.bottom: parent.bottom
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: root.cardSpacing

                Repeater {
                    model: entries
                    delegate: NotificationCard {
                        anchors.horizontalCenter: parent ? parent.horizontalCenter : undefined
                        onExpired: root.expireEid(eid)
                        onDismissed: root.dismissEid(eid)
                        onActivated: root.invoke(eid, "default")
                        onActionInvoked: (identifier) => root.invoke(eid, identifier)
                    }
                }
            }
        }
    }

    // ---------------------------------------------------------------- Notification Center Drawer
    // Lazy-loaded on demand and unloaded after its close animation finishes.
    property bool _centerClosing: false

    Timer {
        id: centerUnloadTimer
        interval: 180
        repeat: false
        onTriggered: root._centerClosing = false
    }

    onCenterOpenChanged: {
        if (centerOpen) {
            centerUnloadTimer.stop();
            _centerClosing = false;
        } else {
            _centerClosing = true;
            centerUnloadTimer.restart();
        }
    }

    LazyLoader {
        activeAsync: root.centerOpen || root._centerClosing

        PanelWindow {
            id: centerWin
            property bool _animShown: false
            property bool _closing: false
            property int selectedIndex: -1
            property int ageTick: 0
            readonly property bool open: root.centerOpen
            readonly property bool isBottomBar: Config.barPosition === "bottom"

            // Ordered list of currently visible notification HIDs across Flat or Grouped views.
            readonly property var visibleNavHids: {
                const _rev = root.historyRev;
                const _col = root.collapsedApps;
                const out = [];
                if (!root.groupByApp) {
                    for (let i = 0; i < historyModel.count; i++) {
                        out.push(historyModel.get(i).hid);
                    }
                    return out;
                }
                const groups = root.buildGroupedHistory();
                for (let g = 0; g < groups.length; g++) {
                    const grp = groups[g];
                    const collapsed = grp.items.length > 1 && !!(_col && _col[grp.appName]);
                    if (collapsed) continue;
                    for (let j = 0; j < grp.items.length; j++) {
                        out.push(grp.items[j].hid);
                    }
                }
                return out;
            }
            readonly property int selectedHid: (selectedIndex >= 0 && selectedIndex < visibleNavHids.length)
                ? visibleNavHids[selectedIndex]
                : -1

            Timer {
                interval: 60000
                running: centerWin.open && centerWin.visible
                repeat: true
                onTriggered: centerWin.ageTick++
            }

            function clampSelection() {
                const len = visibleNavHids.length;
                if (len === 0) selectedIndex = -1;
                else if (selectedIndex >= len) selectedIndex = len - 1;
                else if (selectedIndex < 0 && len > 0) selectedIndex = 0;
            }

            onVisibleNavHidsChanged: clampSelection()

            visible: open || _closing
            screen: root.targetScreen
            anchors.top: !isBottomBar
            anchors.bottom: isBottomBar
            anchors.right: true
            margins.top: isBottomBar ? 0 : (Theme.barHeight + Theme.barMargin + Theme.popupGapTop)
            margins.bottom: isBottomBar ? (Theme.barHeight + Theme.barMargin + Theme.popupGapBottom) : 0
            margins.right: Theme.popupGapRight
            implicitWidth: 364
            implicitHeight: Math.min(620, Math.max(220, centerCol.implicitHeight + 28))
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore

            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-notif-center"
            WlrLayershell.keyboardFocus: (open && visible) ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

            Timer {
                id: centerCloseTimer
                interval: 145
                repeat: false
                onTriggered: centerWin._closing = false
            }

            Component.onCompleted: {
                if (open) {
                    centerWin.selectedIndex = historyModel.count > 0 ? 0 : -1;
                    Qt.callLater(() => {
                        if (centerWin.open) {
                            centerWin._animShown = true;
                            centerKeyScope.forceActiveFocus();
                        }
                    });
                }
            }

            onOpenChanged: {
                if (open) {
                    centerCloseTimer.stop();
                    _closing = false;
                    centerWin.selectedIndex = historyModel.count > 0 ? 0 : -1;
                    Qt.callLater(() => {
                        if (centerWin.open) {
                            centerWin._animShown = true;
                            centerKeyScope.forceActiveFocus();
                        }
                    });
                } else {
                    _animShown = false;
                    _closing = true;
                    centerCloseTimer.restart();
                }
            }

            Connections {
                target: historyModel
                function onCountChanged() { centerWin.clampSelection(); }
            }

            Item {
                id: centerKeyScope
                focus: true
                Keys.onPressed: (ev) => {
                    const navLen = centerWin.visibleNavHids.length;
                    if (ev.key === Qt.Key_Down || ev.key === Qt.Key_J) {
                        if (navLen > 0) {
                            centerWin.selectedIndex = (centerWin.selectedIndex + 1) % navLen;
                            if (!root.groupByApp) historyList.positionViewAtIndex(centerWin.selectedIndex, ListView.Contain);
                        }
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_Up || ev.key === Qt.Key_K) {
                        if (navLen > 0) {
                            centerWin.selectedIndex = centerWin.selectedIndex <= 0 ? (navLen - 1) : (centerWin.selectedIndex - 1);
                            if (!root.groupByApp) historyList.positionViewAtIndex(centerWin.selectedIndex, ListView.Contain);
                        }
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_Delete || ev.key === Qt.Key_Backspace
                               || (ev.key === Qt.Key_D && !(ev.modifiers & Qt.ShiftModifier))) {
                        if (centerWin.selectedHid >= 0) {
                            root.removeHistory(centerWin.selectedHid);
                            centerWin.clampSelection();
                        }
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_M || (ev.key === Qt.Key_D && (ev.modifiers & Qt.ShiftModifier))) {
                        root.dnd = !root.dnd;
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_C && (ev.modifiers & Qt.ShiftModifier)) {
                        root.clearHistory();
                        ev.accepted = true;
                    }
                }
            }

        Shortcut {
            sequence: "Escape"
            enabled: centerWin.open && centerWin.visible
            onActivated: root.closeCenter()
        }

        HyprlandFocusGrab {
            windows: [centerWin]
            active: centerWin.open && centerWin.visible
            onCleared: root.closeCenter()
        }

        Rectangle {
            id: centerFrame
            width: parent.width
            height: parent.height
            y: 0
            opacity: centerWin._animShown ? 1.0 : 0.0
            scale: centerWin._animShown ? 1.0 : 0.975
            transformOrigin: centerWin.isBottomBar ? Item.BottomRight : Item.TopRight
            Behavior on y { NumberAnimation { duration: centerWin._animShown ? 175 : 130; easing.type: centerWin._animShown ? Easing.OutCubic : Easing.InCubic } }
            Behavior on opacity { NumberAnimation { duration: centerWin._animShown ? 160 : 120; easing.type: centerWin._animShown ? Easing.OutCubic : Easing.InCubic } }
            Behavior on scale { NumberAnimation { duration: centerWin._animShown ? 175 : 130; easing.type: centerWin._animShown ? Easing.OutCubic : Easing.InCubic } }
            color: Theme.surface
            border.width: Theme.popupBorderWidth
            border.color: Theme.popupBorderColor
            radius: Theme.popupRadius

                Column {
                    id: centerCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 14
                    spacing: 10

                    // Header
                    Item {
                        width: parent.width
                        height: 28

                        Row {
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 8
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: root.dnd ? "󰂛" : "󰂚"
                                font.family: Theme.fontFamily; font.pixelSize: 16
                                color: root.dnd ? Theme.warning : Theme.primary
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "Notifications"
                                font.family: Theme.fontFamily; font.pixelSize: Theme.fontSize; font.bold: true
                                color: Theme.foreground
                            }
                            Text {
                                visible: historyModel.count > 0
                                anchors.verticalCenter: parent.verticalCenter
                                text: "(" + historyModel.count + ")"
                                font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall
                                color: Theme.on_surface_variant
                            }
                        }

                        Row {
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 8

                            Rectangle {
                                visible: historyModel.count > 1
                                width: grpLbl.implicitWidth + 12
                                height: 24; radius: Config.cornerRadius
                                color: root.groupByApp ? Theme.alpha(Theme.primary, 0.18) : Theme.surface_variant
                                border.width: 1; border.color: root.groupByApp ? Theme.primary : Theme.outline_variant
                                Text {
                                    id: grpLbl; anchors.centerIn: parent
                                    text: root.groupByApp ? "Grouped" : "Flat"
                                    font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: root.groupByApp
                                    color: root.groupByApp ? Theme.primary : Theme.on_surface_variant
                                }
                                MouseArea {
                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: root.groupByApp = !root.groupByApp
                                }
                            }

                            Rectangle {
                                width: dndLbl.implicitWidth + 14
                                height: 24; radius: Config.cornerRadius
                                color: root.dnd ? Theme.alpha(Theme.warning, 0.2) : Theme.surface_variant
                                border.width: 1; border.color: root.dnd ? Theme.warning : Theme.outline_variant
                                Text {
                                    id: dndLbl; anchors.centerIn: parent
                                    text: root.dnd ? "DND On" : "DND Off"
                                    font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: root.dnd
                                    color: root.dnd ? Theme.warning : Theme.on_surface_variant
                                }
                                MouseArea {
                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: root.dnd = !root.dnd
                                }
                            }

                            Rectangle {
                                visible: historyModel.count > 0
                                width: clrLbl.implicitWidth + 14
                                height: 24; radius: Config.cornerRadius
                                color: clrM.containsMouse ? Theme.alpha(Theme.error, 0.2) : "transparent"
                                border.width: 1; border.color: Theme.outline_variant
                                Text {
                                    id: clrLbl; anchors.centerIn: parent
                                    text: "Clear"
                                    font.family: Theme.fontFamily; font.pixelSize: 10
                                    color: clrM.containsMouse ? Theme.error : Theme.on_surface_variant
                                }
                                MouseArea {
                                    id: clrM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: root.clearHistory()
                                }
                            }
                        }
                    }

                    Rectangle { width: parent.width; height: 1; color: Theme.outline_variant }

                    // Muted Apps strip (shown when any app is muted, 1-click unmute)
                    Flow {
                        visible: Array.isArray(Config.mutedNotificationApps) && Config.mutedNotificationApps.length > 0
                        width: parent.width
                        spacing: 5

                        Text {
                            height: 22
                            verticalAlignment: Text.AlignVCenter
                            text: "Muted:"
                            font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true
                            color: Theme.warning
                        }

                        Repeater {
                            model: Array.isArray(Config.mutedNotificationApps) ? Config.mutedNotificationApps : []
                            delegate: Rectangle {
                                id: mChip
                                required property string modelData
                                width: mLbl.implicitWidth + 14; height: 22; radius: Config.cornerRadius
                                color: mChipM.containsMouse ? Theme.alpha(Theme.warning, 0.28) : Theme.alpha(Theme.warning, 0.14)
                                border.width: 1; border.color: Theme.alpha(Theme.warning, 0.55)
                                Text {
                                    id: mLbl; anchors.centerIn: parent
                                    text: "󰂛 " + mChip.modelData + " ×"
                                    font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true
                                    color: Theme.warning
                                }
                                MouseArea {
                                    id: mChipM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: Config.toggleMutedNotificationApp(mChip.modelData)
                                }
                            }
                        }
                    }

                    // Empty state
                    Item {
                        visible: historyModel.count === 0
                        width: parent.width
                        height: 136

                        Column {
                            anchors.centerIn: parent
                            spacing: 6
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: root.dnd ? "󰂛" : "󰂜"
                                font.family: Theme.fontFamily; font.pixelSize: 30
                                color: Theme.outline
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: "All caught up"
                                font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true
                                color: Theme.on_surface_variant
                            }
                        }
                    }

                    // Grouped-by-app collapsible history view
                    Flickable {
                        id: groupedFlick
                        visible: historyModel.count > 0 && root.groupByApp
                        width: parent.width
                        height: Math.min(480, groupedCol.implicitHeight)
                        contentWidth: width
                        contentHeight: groupedCol.implicitHeight
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds

                        Column {
                            id: groupedCol
                            width: parent.width
                            spacing: 6

                            Repeater {
                                model: (root.centerOpen && root.groupByApp) ? root.buildGroupedHistory() : []
                                delegate: Column {
                                    id: grpSec
                                    required property var modelData
                                    readonly property bool multi: modelData.items.length > 1
                                    readonly property bool collapsed: multi && !!root.collapsedApps[modelData.appName]
                                    width: groupedCol.width
                                    spacing: 4

                                    // Collapsible App Group Header (shown when an app has 2+ notifications)
                                    Rectangle {
                                        visible: grpSec.multi
                                        width: parent.width
                                        height: 28
                                        radius: Config.cornerRadius
                                        color: grpHdrM.containsMouse ? Theme.surface_variant : Theme.alpha(Theme.surface_variant, 0.45)
                                        border.width: 1
                                        border.color: grpSec.modelData.maxUrgency === 2 ? Theme.alpha(Theme.error, 0.55) : Theme.outline_variant

                                        MouseArea {
                                            id: grpHdrM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onClicked: root.toggleAppCollapsed(grpSec.modelData.appName)
                                        }

                                        Row {
                                            anchors.left: parent.left; anchors.leftMargin: 10
                                            anchors.verticalCenter: parent.verticalCenter
                                            spacing: 6
                                            Text {
                                                text: grpSec.collapsed ? "▸" : "▾"
                                                color: Theme.primary; font.family: Theme.fontFamily; font.pixelSize: 11; font.bold: true
                                            }
                                            Image {
                                                id: grpHdrIcon
                                                visible: grpSec.modelData.icon.length > 0 && status === Image.Ready
                                                anchors.verticalCenter: parent.verticalCenter
                                                width: 14; height: 14
                                                source: grpSec.modelData.icon
                                                sourceSize: Qt.size(28, 28)
                                                fillMode: Image.PreserveAspectFit
                                                asynchronous: true
                                            }
                                            Text {
                                                visible: grpSec.modelData.glyph.length > 0 && !grpHdrIcon.visible
                                                text: grpSec.modelData.glyph
                                                color: grpSec.modelData.maxUrgency === 2 ? Theme.error : Theme.primary
                                                font.family: Theme.fontFamily; font.pixelSize: 11
                                            }
                                            Text {
                                                text: grpSec.modelData.appName
                                                color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true
                                            }
                                            Rectangle {
                                                anchors.verticalCenter: parent.verticalCenter
                                                width: cntG.implicitWidth + 8; height: 16; radius: Config.cornerRadius
                                                color: Theme.alpha(Theme.primary, 0.18)
                                                Text { id: cntG; anchors.centerIn: parent; text: String(grpSec.modelData.items.length); color: Theme.primary; font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true }
                                            }
                                            Text {
                                                visible: grpSec.collapsed && grpSec.modelData.items.length > 0
                                                width: Math.max(40, grpSec.width - 190)
                                                elide: Text.ElideRight
                                                text: "· " + grpSec.modelData.items[0].summary
                                                color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 10
                                            }
                                        }

                                        Row {
                                            anchors.right: parent.right; anchors.rightMargin: 8
                                            anchors.verticalCenter: parent.verticalCenter
                                            spacing: 8

                                            Text {
                                                visible: grpSec.modelData.appName !== "System" && grpSec.modelData.appName !== "Quickshell"
                                                readonly property bool appMuted: Config.isNotificationAppMuted(grpSec.modelData.appName)
                                                text: appMuted ? "󰂛" : "󰂚"
                                                font.family: Theme.fontFamily; font.pixelSize: 11
                                                color: appMuted ? Theme.warning : (gMuteM.containsMouse ? Theme.primary : Theme.outline)
                                                MouseArea {
                                                    id: gMuteM; anchors.fill: parent; anchors.margins: -3; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                    onClicked: Config.toggleMutedNotificationApp(grpSec.modelData.appName)
                                                }
                                            }

                                            Text {
                                                text: "×"
                                                font.family: Theme.fontFamily; font.pixelSize: 14
                                                color: gClrM.containsMouse ? Theme.error : Theme.outline
                                                MouseArea {
                                                    id: gClrM; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                    onClicked: root.removeAppHistory(grpSec.modelData.appName)
                                                }
                                            }
                                        }
                                    }

                                    // Notifications inside this app group
                                    Repeater {
                                        model: grpSec.collapsed ? [] : grpSec.modelData.items
                                        delegate: Rectangle {
                                            id: gCard
                                            required property var modelData
                                            readonly property bool isSelected: centerWin.selectedHid === modelData.hid
                                            width: grpSec.width
                                            implicitHeight: gBodyCol.implicitHeight + 14
                                            height: implicitHeight
                                            radius: Config.cornerRadius
                                            color: isSelected ? Theme.surface_variant : Theme.alpha(Theme.surface_variant, 0.62)
                                            border.width: isSelected ? 2 : 1
                                            border.color: isSelected ? Theme.primary : (gCard.modelData.urgency === 2 ? Theme.alpha(Theme.error, 0.65) : Theme.outline_variant)

                                            Rectangle {
                                                width: 3; height: parent.height; radius: Config.cornerRadius
                                                color: gCard.modelData.urgency === 2 ? Theme.error : (gCard.modelData.urgency === 0 ? Theme.outline : Theme.primary)
                                            }

                                            Column {
                                                id: gBodyCol
                                                anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                                                anchors.leftMargin: 12; anchors.rightMargin: (!grpSec.multi) ? 44 : 28; anchors.topMargin: 7
                                                spacing: 2

                                                Row {
                                                    spacing: 6
                                                    Image {
                                                        id: gCardIcon
                                                        visible: !grpSec.multi && gCard.modelData.icon.length > 0 && status === Image.Ready
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        width: 14; height: 14
                                                        source: gCard.modelData.icon
                                                        sourceSize: Qt.size(28, 28)
                                                        fillMode: Image.PreserveAspectFit
                                                        asynchronous: true
                                                    }
                                                    Text {
                                                        visible: !grpSec.multi && gCard.modelData.glyph.length > 0 && !gCardIcon.visible
                                                        text: gCard.modelData.glyph
                                                        font.family: Theme.fontFamily; font.pixelSize: 11
                                                        color: gCard.modelData.urgency === 2 ? Theme.error : Theme.primary
                                                    }
                                                    Text {
                                                        visible: !grpSec.multi
                                                        text: gCard.modelData.appName
                                                        font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true
                                                        color: Theme.on_surface_variant
                                                    }
                                                    Text {
                                                        text: (grpSec.multi ? "" : "· ") + (centerWin.ageTick >= 0 ? root.formatAge(gCard.modelData.ts) : "")
                                                        font.family: Theme.fontFamily; font.pixelSize: 9
                                                        color: Theme.outline
                                                    }
                                                }

                                                Text {
                                                    width: parent.width
                                                    visible: gCard.modelData.summary.length > 0
                                                    text: gCard.modelData.summary
                                                    elide: Text.ElideRight
                                                    font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true
                                                    color: Theme.foreground
                                                }

                                                Text {
                                                    width: parent.width
                                                    visible: gCard.modelData.body.length > 0
                                                    text: gCard.modelData.body
                                                    wrapMode: Text.Wrap
                                                    maximumLineCount: 3
                                                    elide: Text.ElideRight
                                                    font.family: Theme.fontFamily; font.pixelSize: 10
                                                    color: Theme.alpha(Theme.foreground, 0.8)
                                                }
                                            }

                                            Row {
                                                anchors.top: parent.top; anchors.right: parent.right
                                                anchors.topMargin: 5; anchors.rightMargin: 8
                                                spacing: 8

                                                Text {
                                                    visible: !grpSec.multi && gCard.modelData.appName.length > 0
                                                             && gCard.modelData.appName !== "System" && gCard.modelData.appName !== "Quickshell"
                                                    readonly property bool appMuted: Config.isNotificationAppMuted(gCard.modelData.appName)
                                                    text: appMuted ? "󰂛" : "󰂚"
                                                    font.family: Theme.fontFamily; font.pixelSize: 11
                                                    color: appMuted ? Theme.warning : (gSingleMuteM.containsMouse ? Theme.primary : Theme.outline)
                                                    MouseArea {
                                                        id: gSingleMuteM; anchors.fill: parent; anchors.margins: -3; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                        onClicked: Config.toggleMutedNotificationApp(gCard.modelData.appName)
                                                    }
                                                }

                                                Text {
                                                    text: "×"
                                                    font.family: Theme.fontFamily; font.pixelSize: 14
                                                    color: gRmM.containsMouse ? Theme.error : Theme.outline
                                                    MouseArea {
                                                        id: gRmM; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                        onClicked: root.removeHistory(gCard.modelData.hid)
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Flat History list (when Grouped toggle is off)
                    ListView {
                        id: historyList
                        visible: historyModel.count > 0 && !root.groupByApp
                        width: parent.width
                        height: Math.min(480, contentHeight)
                        clip: true
                        spacing: 6
                        model: historyModel
                        boundsBehavior: Flickable.StopAtBounds

                        delegate: Rectangle {
                            id: hCard
                            required property int index
                            required property int hid
                            required property string appName
                            required property string summary
                            required property string body
                            required property string icon
                            required property string glyph
                            required property int urgency
                            required property double ts
                            readonly property bool isSelected: centerWin.selectedIndex === index

                            width: ListView.view.width
                            implicitHeight: hBodyCol.implicitHeight + 16
                            height: implicitHeight
                            radius: Config.cornerRadius
                            color: isSelected ? Theme.surface_variant : Theme.alpha(Theme.surface_variant, 0.62)
                            border.width: isSelected ? 2 : 1
                            border.color: isSelected ? Theme.primary : (hCard.urgency === 2 ? Theme.alpha(Theme.error, 0.65) : Theme.outline_variant)

                            Rectangle {
                                width: 3; height: parent.height; radius: Config.cornerRadius
                                color: hCard.urgency === 2 ? Theme.error : (hCard.urgency === 0 ? Theme.outline : Theme.primary)
                            }

                            Column {
                                id: hBodyCol
                                anchors.left: parent.left; anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.leftMargin: 12; anchors.rightMargin: 44; anchors.topMargin: 8
                                spacing: 3

                                Row {
                                    spacing: 6
                                    Image {
                                        id: hCardIcon
                                        visible: hCard.icon.length > 0 && status === Image.Ready
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 14; height: 14
                                        source: hCard.icon
                                        sourceSize: Qt.size(28, 28)
                                        fillMode: Image.PreserveAspectFit
                                        asynchronous: true
                                    }
                                    Text {
                                        visible: hCard.glyph.length > 0 && !hCardIcon.visible
                                        text: hCard.glyph
                                        font.family: Theme.fontFamily; font.pixelSize: 11
                                        color: hCard.urgency === 2 ? Theme.error : Theme.primary
                                    }
                                    Text {
                                        text: hCard.appName
                                        font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true
                                        color: Theme.on_surface_variant
                                    }
                                    Text {
                                        text: "· " + (centerWin.ageTick >= 0 ? root.formatAge(hCard.ts) : "")
                                        font.family: Theme.fontFamily; font.pixelSize: 9
                                        color: Theme.outline
                                    }
                                }

                                Text {
                                    width: parent.width
                                    visible: hCard.summary.length > 0
                                    text: hCard.summary
                                    elide: Text.ElideRight
                                    font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true
                                    color: Theme.foreground
                                }

                                Text {
                                    width: parent.width
                                    visible: hCard.body.length > 0
                                    text: hCard.body
                                    wrapMode: Text.Wrap
                                    maximumLineCount: 3
                                    elide: Text.ElideRight
                                    font.family: Theme.fontFamily; font.pixelSize: 10
                                    color: Theme.alpha(Theme.foreground, 0.8)
                                }
                            }

                            Row {
                                anchors.top: parent.top; anchors.right: parent.right
                                anchors.topMargin: 6; anchors.rightMargin: 8
                                spacing: 8

                                Text {
                                    visible: hCard.appName.length > 0 && hCard.appName !== "System" && hCard.appName !== "Quickshell"
                                    readonly property bool appMuted: Config.isNotificationAppMuted(hCard.appName)
                                    text: appMuted ? "󰂛" : "󰂚"
                                    font.family: Theme.fontFamily; font.pixelSize: 11
                                    color: appMuted ? Theme.warning : (muteAppM.containsMouse ? Theme.primary : Theme.outline)
                                    MouseArea {
                                        id: muteAppM; anchors.fill: parent; anchors.margins: -3; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                        onClicked: Config.toggleMutedNotificationApp(hCard.appName)
                                    }
                                }

                                Text {
                                    text: "×"
                                    font.family: Theme.fontFamily; font.pixelSize: 14
                                    color: rmHM.containsMouse ? Theme.error : Theme.outline
                                    MouseArea {
                                        id: rmHM; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                        onClicked: root.removeHistory(hCard.hid)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
