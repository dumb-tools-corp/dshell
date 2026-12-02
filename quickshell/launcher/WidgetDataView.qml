import QtQuick
import QtQuick.Layouts
import Quickshell
import "../widgets/WidgetCatalog.js" as Catalog
import ".."

// Agnostic Widget Data Inspector view inside the Widget Launcher.
// Dynamically discovers, groups, formats, copies, and clears data created by
// ANY current or future desktop widget in Config.desktopWidgetData & RuntimeState.
ColumnLayout {
    id: root

    property string searchQuery: ""
    property bool includeSettings: false
    property var expandedJson: ({})
    property string confirmClearGroup: ""

    signal contextRequested(string title, var actions)

    spacing: 8

    Timer {
        id: confirmResetTimer
        interval: 3500
        repeat: false
        onTriggered: root.confirmClearGroup = ""
    }

    function humanizeKey(rawKey) {
        const s = String(rawKey || "")
            .replace(/_(cfg|data|vals|val|days|slots|grid|best|text|page|items|names|goal|repo|state)$/i, "")
            .replace(/[_-]+/g, " ")
            .replace(/([a-z])([A-Z])/g, "$1 $2")
            .trim();
        if (!s) return String(rawKey || "Data");
        return s.split(/\s+/).map(w => w.charAt(0).toUpperCase() + w.slice(1)).join(" ");
    }

    function fieldLabel(rawKey, groupId) {
        let s = String(rawKey || "");
        if (groupId && s.toLowerCase().indexOf(groupId.toLowerCase() + "_") === 0) {
            s = s.slice(groupId.length + 1);
        } else if (groupId && s.toLowerCase() === groupId.toLowerCase()) {
            return "data";
        }
        return s.replace(/_/g, " ");
    }

    function resolveWidgetMeta(rawKey) {
        const k = String(rawKey || "").toLowerCase();
        const base = k.replace(/_(cfg|data|vals|val|days|slots|grid|best|text|page|items|names|goal|repo|state)$/, "");
        const aliases = {
            "todos": "todo",
            "matrix": "eisenhower",
            "sticky": "sticky",
            "tictactoe": "tictactoe"
        };
        const lookup = aliases[base] || base;
        let best = null;
        let bestLen = 0;
        for (let i = 0; i < Catalog.WIDGETS.length; i++) {
            const w = Catalog.WIDGETS[i];
            const wid = String(w.id).toLowerCase();
            if (wid === lookup || wid === k) return w;
            if (k.indexOf(wid + "_") === 0 && wid.length > bestLen) {
                best = w;
                bestLen = wid.length;
            }
        }
        return best;
    }

    function formatValueSummary(val) {
        if (val === null || val === undefined) return "—";
        if (typeof val === "boolean") return val ? "On" : "Off";
        if (typeof val === "number") return String(val);
        if (typeof val === "string") {
            const t = val.trim();
            if (!t) return "(empty)";
            return t.length > 220 ? (t.slice(0, 220) + "…") : t;
        }
        if (Array.isArray(val)) {
            if (val.length === 0) return "(empty list)";
            const lines = [];
            const lim = Math.min(val.length, 8);
            for (let i = 0; i < lim; i++) {
                const it = val[i];
                if (it && typeof it === "object") {
                    const done = it.done !== undefined ? (it.done ? "✓ " : "○ ") : "";
                    const lbl = it.text || it.title || it.name || it.label || it.q || JSON.stringify(it);
                    const tag = it.col !== undefined ? (" [" + it.col + "]") : (it.status ? (" [" + it.status + "]") : "");
                    lines.push(done + String(lbl) + tag);
                } else {
                    lines.push("• " + String(it));
                }
            }
            if (val.length > lim) lines.push("… +" + (val.length - lim) + " more");
            return lines.join("\n");
        }
        if (typeof val === "object") {
            const keys = Object.keys(val);
            if (keys.length === 0) return "(empty)";
            const lines = [];
            const lim = Math.min(keys.length, 8);
            for (let i = 0; i < lim; i++) {
                const k = keys[i];
                const v = val[k];
                let vStr = "";
                if (Array.isArray(v)) vStr = v.length + " item" + (v.length === 1 ? "" : "s");
                else if (v && typeof v === "object") vStr = JSON.stringify(v);
                else if (typeof v === "boolean") vStr = v ? "Yes" : "No";
                else vStr = String(v);
                if (vStr.length > 90) vStr = vStr.slice(0, 90) + "…";
                lines.push(k + ": " + vStr);
            }
            if (keys.length > lim) lines.push("… +" + (keys.length - lim) + " more fields");
            return lines.join("\n");
        }
        return String(val);
    }

    function isEmptyData(val) {
        if (val === null || val === undefined) return true;
        if (typeof val === "string") return val.trim().length === 0;
        if (Array.isArray(val)) return val.length === 0;
        if (typeof val === "object") return Object.keys(val).length === 0;
        return false;
    }

    readonly property var dataGroups: {
        const wData = (Config.desktopWidgetData && typeof Config.desktopWidgetData === "object") ? Config.desktopWidgetData : ({});
        const rData = (RuntimeState.data && typeof RuntimeState.data === "object") ? RuntimeState.data : ({});
        const q = String(root.searchQuery || "").trim().toLowerCase();
        const groupsMap = {};
        const groupOrder = [];

        function addEntry(storeName, key, val) {
            const isCfg = /_cfg$/i.test(key);
            if (!root.includeSettings && isCfg) return;
            if (!root.includeSettings && storeName === "runtime" && isEmptyData(val)) return;

            const meta = root.resolveWidgetMeta(key);
            const gid = meta ? meta.id : key.replace(/_(cfg|data|vals|val|days|slots|grid|best|text|page|items|names|goal|repo|state)$/i, "");
            if (!groupsMap[gid]) {
                groupsMap[gid] = {
                    id: gid,
                    name: meta ? meta.name : root.humanizeKey(gid),
                    icon: meta ? meta.icon : "󰆼",
                    category: meta ? meta.category : "Custom Data",
                    entries: []
                };
                groupOrder.push(gid);
            }
            groupsMap[gid].entries.push({
                store: storeName,
                key: key,
                label: root.fieldLabel(key, gid),
                isCfg: isCfg,
                value: val,
                summary: root.formatValueSummary(val)
            });
        }

        const wKeys = Object.keys(wData).sort();
        for (let i = 0; i < wKeys.length; i++) {
            addEntry("config", wKeys[i], wData[wKeys[i]]);
        }

        // Include widget runtime entries (excluding shell system keys & network caches)
        const systemRuntimeKeys = {
            "notifications": true,
            "focusModes": true,
            "focusTimer": true,
            "battery_critical_cancelled": true
        };
        const rKeys = Object.keys(rData).sort();
        for (let j = 0; j < rKeys.length; j++) {
            const rk = rKeys[j];
            if (systemRuntimeKeys[rk] || rk.indexOf("cache_") === 0) continue;
            addEntry("runtime", rk, rData[rk]);
        }

        const out = [];
        for (let g = 0; g < groupOrder.length; g++) {
            const grp = groupsMap[groupOrder[g]];
            if (q.length > 0) {
                let hay = (grp.name + " " + grp.category + " " + grp.id).toLowerCase();
                for (let e = 0; e < grp.entries.length; e++) {
                    hay += " " + grp.entries[e].key.toLowerCase() + " " + grp.entries[e].summary.toLowerCase();
                }
                if (hay.indexOf(q) < 0) continue;
            }
            out.push(grp);
        }
        out.sort((a, b) => a.name.localeCompare(b.name));
        return out;
    }

    function copyGroupJson(grp) {
        const obj = {};
        for (let i = 0; i < grp.entries.length; i++) {
            obj[grp.entries[i].key] = grp.entries[i].value;
        }
        Quickshell.execDetached(["wl-copy", "--", JSON.stringify(obj, null, 2)]);
        Notify.status("Copied " + grp.name + " data as JSON");
    }

    function clearGroupData(grp) {
        for (let i = 0; i < grp.entries.length; i++) {
            const e = grp.entries[i];
            if (e.store === "config") Config.removeWidgetData(e.key);
            else RuntimeState.set(e.key, null, true);
        }
        root.confirmClearGroup = "";
        Notify.status("Cleared data for " + grp.name);
    }

    function toggleJsonView(gid) {
        const next = Object.assign({}, root.expandedJson || ({}));
        next[gid] = !next[gid];
        root.expandedJson = next;
    }

    function exportAllJson() {
        const out = {};
        for (let i = 0; i < root.dataGroups.length; i++) {
            const g = root.dataGroups[i];
            out[g.id] = {};
            for (let j = 0; j < g.entries.length; j++) {
                out[g.id][g.entries[j].key] = g.entries[j].value;
            }
        }
        Quickshell.execDetached(["wl-copy", "--", JSON.stringify(out, null, 2)]);
        Notify.status("Copied all widget data (" + root.dataGroups.length + " widgets)");
    }

    // ---- Top Filter & Export Strip
    RowLayout {
        Layout.fillWidth: true
        spacing: 8

        Text {
            text: root.dataGroups.length + " widget" + (root.dataGroups.length === 1 ? "" : "s") + " with stored data"
            color: Theme.on_surface_variant
            font.family: Theme.fontFamily
            font.pixelSize: 10
        }

        Item { Layout.fillWidth: true }

        Rectangle {
            width: incLbl.implicitWidth + 14
            height: 24
            radius: Config.cornerRadius
            color: root.includeSettings ? Theme.alpha(Theme.primary, 0.18) : (incM.containsMouse ? Theme.surface_variant : "transparent")
            border.width: 1
            border.color: root.includeSettings ? Theme.primary : Theme.outline_variant
            Text {
                id: incLbl; anchors.centerIn: parent
                text: root.includeSettings ? "󰒓 Showing Settings + Data" : "󰆼 User Data Only"
                color: root.includeSettings ? Theme.primary : Theme.on_surface_variant
                font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: root.includeSettings
            }
            MouseArea {
                id: incM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                onClicked: root.includeSettings = !root.includeSettings
            }
        }

        Rectangle {
            visible: root.dataGroups.length > 0
            width: expAllLbl.implicitWidth + 14
            height: 24
            radius: Config.cornerRadius
            color: expAllM.containsMouse ? Theme.surface_variant : "transparent"
            border.width: 1
            border.color: Theme.outline_variant
            Text {
                id: expAllLbl; anchors.centerIn: parent
                text: "󰆏 Copy All JSON"
                color: Theme.foreground
                font.family: Theme.fontFamily; font.pixelSize: 10
            }
            MouseArea {
                id: expAllM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                onClicked: root.exportAllJson()
            }
        }
    }

    // ---- Agnostic Data Cards List
    ColumnLayout {
        visible: root.dataGroups.length > 0
        Layout.fillWidth: true
        spacing: 8

        Repeater {
            model: root.dataGroups
            delegate: Rectangle {
                id: dCard
                required property var modelData
                readonly property bool showJson: !!(root.expandedJson && root.expandedJson[modelData.id])
                readonly property bool confirming: root.confirmClearGroup === modelData.id

                Layout.fillWidth: true
                implicitHeight: cardCol.implicitHeight + 20
                radius: Config.cornerRadius
                color: Theme.alpha(Theme.surface_variant, 0.55)
                border.width: 1
                border.color: confirming ? Theme.error : Theme.outline_variant

                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.RightButton
                    onClicked: {
                        const grp = dCard.modelData;
                        root.contextRequested(grp.name + " Data", [
                            { label: dCard.showJson ? "Show Formatted View" : "Show Raw JSON", run: () => root.toggleJsonView(grp.id) },
                            { label: "Copy JSON", run: () => root.copyGroupJson(grp) },
                            { label: "Clear Stored Data", danger: true, run: () => root.clearGroupData(grp) }
                        ]);
                    }
                }

                ColumnLayout {
                    id: cardCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 10
                    spacing: 8

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Rectangle {
                            Layout.preferredWidth: 28; Layout.preferredHeight: 28
                            radius: Config.cornerRadius
                            color: Theme.alpha(Theme.primary, 0.16)
                            Text {
                                anchors.centerIn: parent
                                text: dCard.modelData.icon
                                color: Theme.primary
                                font.family: Theme.fontFamily; font.pixelSize: 14
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1
                            Text {
                                Layout.fillWidth: true
                                text: dCard.modelData.name
                                color: Theme.foreground
                                font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true
                                elide: Text.ElideRight
                            }
                            Text {
                                Layout.fillWidth: true
                                text: dCard.modelData.category + " · " + dCard.modelData.entries.length + " key" + (dCard.modelData.entries.length === 1 ? "" : "s")
                                color: Theme.outline
                                font.family: Theme.fontFamily; font.pixelSize: 9
                            }
                        }

                        Rectangle {
                            width: jsonLbl.implicitWidth + 10; height: 22; radius: Config.cornerRadius
                            color: dCard.showJson ? Theme.alpha(Theme.primary, 0.22) : (jsonM.containsMouse ? Theme.surface : "transparent")
                            border.width: 1; border.color: dCard.showJson ? Theme.primary : Theme.outline_variant
                            Text {
                                id: jsonLbl; anchors.centerIn: parent; text: "{ }"
                                color: dCard.showJson ? Theme.primary : Theme.on_surface_variant
                                font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true
                            }
                            MouseArea {
                                id: jsonM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: root.toggleJsonView(dCard.modelData.id)
                            }
                        }

                        Rectangle {
                            width: cpLbl.implicitWidth + 10; height: 22; radius: Config.cornerRadius
                            color: cpM.containsMouse ? Theme.surface : "transparent"
                            border.width: 1; border.color: Theme.outline_variant
                            Text {
                                id: cpLbl; anchors.centerIn: parent; text: "󰆏 Copy"
                                color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 9
                            }
                            MouseArea {
                                id: cpM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: root.copyGroupJson(dCard.modelData)
                            }
                        }

                        Rectangle {
                            width: clrLbl.implicitWidth + 10; height: 22; radius: Config.cornerRadius
                            color: dCard.confirming ? Theme.error : (clrM.containsMouse ? Theme.alpha(Theme.error, 0.20) : "transparent")
                            border.width: 1; border.color: dCard.confirming ? Theme.error : Theme.outline_variant
                            Text {
                                id: clrLbl; anchors.centerIn: parent
                                text: dCard.confirming ? "Confirm Clear" : "󰆴 Clear"
                                color: dCard.confirming ? Theme.on_primary : (clrM.containsMouse ? Theme.error : Theme.on_surface_variant)
                                font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: dCard.confirming
                            }
                            MouseArea {
                                id: clrM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (dCard.confirming) {
                                        root.clearGroupData(dCard.modelData);
                                    } else {
                                        root.confirmClearGroup = dCard.modelData.id;
                                        confirmResetTimer.restart();
                                    }
                                }
                            }
                        }
                    }

                    // Formatted key-value entries
                    ColumnLayout {
                        visible: !dCard.showJson
                        Layout.fillWidth: true
                        spacing: 6

                        Repeater {
                            model: dCard.modelData.entries
                            delegate: Rectangle {
                                id: eRow
                                required property var modelData
                                Layout.fillWidth: true
                                implicitHeight: eCol.implicitHeight + 12
                                radius: Config.cornerRadius
                                color: Theme.alpha(Theme.surface, 0.72)
                                border.width: 1
                                border.color: Theme.outline_variant

                                ColumnLayout {
                                    id: eCol
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.top: parent.top
                                    anchors.margins: 6
                                    spacing: 3

                                    RowLayout {
                                        Layout.fillWidth: true
                                        Text {
                                            text: eRow.modelData.label.toUpperCase()
                                            color: Theme.primary
                                            font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true
                                        }
                                        Text {
                                            text: "(" + eRow.modelData.key + (eRow.modelData.store === "runtime" ? " · live" : "") + ")"
                                            color: Theme.outline
                                            font.family: Theme.fontFamily; font.pixelSize: 9
                                            Layout.fillWidth: true
                                            elide: Text.ElideRight
                                        }
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: eRow.modelData.summary
                                        wrapMode: Text.Wrap
                                        color: Theme.foreground
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 10
                                    }
                                }
                            }
                        }
                    }

                    // Raw JSON view
                    Rectangle {
                        visible: dCard.showJson
                        Layout.fillWidth: true
                        implicitHeight: rawJsonTxt.implicitHeight + 14
                        radius: Config.cornerRadius
                        color: Theme.background
                        border.width: 1; border.color: Theme.outline_variant

                        Text {
                            id: rawJsonTxt
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: 7
                            wrapMode: Text.WrapAnywhere
                            color: Theme.on_surface
                            font.family: Theme.fontFamily
                            font.pixelSize: 9
                            text: {
                                if (!dCard.showJson) return "";
                                const obj = {};
                                for (let i = 0; i < dCard.modelData.entries.length; i++) {
                                    obj[dCard.modelData.entries[i].key] = dCard.modelData.entries[i].value;
                                }
                                const s = JSON.stringify(obj, null, 2);
                                return s.length > 1600 ? (s.slice(0, 1600) + "\n… (truncated)") : s;
                            }
                        }
                    }
                }
            }
        }
    }

    // Empty state
    Item {
        visible: root.dataGroups.length === 0
        Layout.fillWidth: true
        Layout.preferredHeight: 160
        Column {
            anchors.centerIn: parent
            spacing: 6
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "󰆼"
                color: Theme.outline; font.family: Theme.fontFamily; font.pixelSize: 28
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: root.searchQuery.trim().length > 0 ? "No widget data matches your search" : "No widget data recorded yet"
                color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall
            }
        }
    }
}
