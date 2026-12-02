import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

WidgetFrame {
    id: root

    widgetId: "worldclock"
    title: "WORLD CLOCKS"
    icon: "󰥔"
    minWidth: 230
    minHeight: 146
    maxWidth: 480
    maxHeight: 360
    compactWidth: 280
    compactHeight: 168
    expandedWidth: 360
    expandedHeight: 274

    property date now: new Date()
    readonly property var zones: {
        const d = Config.desktopWidgetData && Config.desktopWidgetData["worldclock_cfg"];
        const raw = (d && typeof d.zones === "string" && d.zones.trim().length > 0)
            ? d.zones
            : "UTC|UTC, London|Europe/London, New York|America/New_York, Tokyo|Asia/Tokyo, Sydney|Australia/Sydney, San Fran|America/Los_Angeles";
        const fallbacks = {
            "UTC": 0, "Europe/London": 0, "America/New_York": -5,
            "Asia/Tokyo": 9, "Australia/Sydney": 10, "America/Los_Angeles": -8
        };
        return raw.split(",").map(s => s.trim()).filter(s => s.length > 0).slice(0, 6).map(item => {
            const p = item.split("|");
            const city = (p[0] || "").trim();
            const tz = (p[1] || city).trim();
            return { city: city || tz, tz: tz, offset: fallbacks[tz] !== undefined ? fallbacks[tz] : 0 };
        });
    }

    function timeInZone(d, zone) {
        try {
            const fmt = new Intl.DateTimeFormat("en-GB", {
                timeZone: zone.tz, hour: "2-digit", minute: "2-digit", hour12: false
            });
            const hm = fmt.format(d);
            const parts = hm.split(":");
            const hr = parseInt(parts[0]) || 0;
            let offLbl = "";
            try {
                const tzFmt = new Intl.DateTimeFormat("en-GB", { timeZone: zone.tz, timeZoneName: "shortOffset" });
                const tzParts = tzFmt.formatToParts(d);
                for (let i = 0; i < tzParts.length; i++) {
                    if (tzParts[i].type === "timeZoneName") {
                        offLbl = String(tzParts[i].value || "").replace("GMT", "UTC");
                        break;
                    }
                }
            } catch (e2) {}
            return { hm: hm, isDay: hr >= 6 && hr < 19, off: offLbl || zone.tz };
        } catch (e) {
            const utcMs = d.getTime() + d.getTimezoneOffset() * 60000;
            const hrs = Number(zone.offset) || 0;
            const t = new Date(utcMs + hrs * 3600000);
            return {
                hm: String(t.getHours()).padStart(2, "0") + ":" + String(t.getMinutes()).padStart(2, "0"),
                isDay: t.getHours() >= 6 && t.getHours() < 19,
                off: "UTC" + (hrs >= 0 ? "+" : "") + hrs
            };
        }
    }

    Timer { interval: 15000; running: root.visible && root.isStackTop; repeat: true; onTriggered: root.now = new Date() }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 10
        spacing: 5

        Repeater {
            model: root.zones.slice(0, (root.expanded || root.isTall) ? 6 : 3)
            delegate: Rectangle {
                required property var modelData
                readonly property var info: root.timeInZone(root.now, modelData)
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 3
                color: Theme.alpha(Theme.surface_variant, 0.58)
                border.width: 1; border.color: Theme.alpha(Theme.outline_variant, 0.7)

                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10; spacing: 8
                    Text {
                        text: parent.parent.info.isDay ? "󰖙" : "󰖔"
                        color: parent.parent.info.isDay ? Theme.warning : Theme.primary
                        font.family: Theme.fontFamily; font.pixelSize: 13
                    }
                    Text {
                        Layout.fillWidth: true
                        text: parent.parent.modelData.city
                        color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall
                    }
                    Text {
                        visible: root.isWide
                        text: parent.parent.info.off
                        color: Theme.outline; font.family: Theme.fontFamily; font.pixelSize: 9
                    }
                    Text {
                        text: parent.parent.info.hm
                        color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSize; font.bold: true
                    }
                }
            }
        }
    }
}
