import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

WidgetFrame {
    id: root
    widgetId: "worldday"
    title: "TIMEZONE OVERLAP"
    icon: "󰖈"
    minWidth: 250; minHeight: 150; maxWidth: 480; maxHeight: 340
    compactWidth: 300; compactHeight: 176; expandedWidth: 396; expandedHeight: 260

    property date now: new Date()
    readonly property var cities: [
        { name: "Local",  tz: "",                 offset: -now.getTimezoneOffset() / 60 },
        { name: "UTC",    tz: "UTC",              offset: 0 },
        { name: "London", tz: "Europe/London",    offset: 0 },
        { name: "NY",     tz: "America/New_York", offset: -5 },
        { name: "Tokyo",  tz: "Asia/Tokyo",       offset: 9 }
    ]

    function cityTime(city) {
        if (!city.tz) {
            return {
                hr: now.getHours(),
                hm: String(now.getHours()).padStart(2, "0") + ":" + String(now.getMinutes()).padStart(2, "0")
            };
        }
        try {
            const hm = new Intl.DateTimeFormat("en-GB", {
                timeZone: city.tz, hour: "2-digit", minute: "2-digit", hour12: false
            }).format(now);
            return { hr: parseInt(hm.split(":")[0]) || 0, hm: hm };
        } catch (e) {
            const utcMs = now.getTime() + now.getTimezoneOffset() * 60000;
            const t = new Date(utcMs + (Number(city.offset) || 0) * 3600000);
            return {
                hr: t.getHours(),
                hm: String(t.getHours()).padStart(2, "0") + ":" + String(t.getMinutes()).padStart(2, "0")
            };
        }
    }

    Timer { interval: 60000; running: root.visible && root.isStackTop; repeat: true; onTriggered: root.now = new Date() }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 10
        spacing: 6

        Repeater {
            model: root.cities
            delegate: RowLayout {
                id: tzRow
                required property var modelData
                readonly property var ct: root.cityTime(modelData)
                readonly property int hr: ct.hr
                readonly property bool workHours: hr >= 9 && hr < 17
                Layout.fillWidth: true
                spacing: 6

                Text {
                    Layout.preferredWidth: 46
                    text: tzRow.modelData.name
                    color: tzRow.workHours ? Theme.foreground : Theme.on_surface_variant
                    font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: tzRow.workHours
                }

                // 24-hour visual strip (8 blocks of 3h)
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Repeater {
                        model: 8
                        delegate: Rectangle {
                            required property int index
                            readonly property int blockStart: index * 3
                            readonly property bool isCur: tzRow.hr >= blockStart && tzRow.hr < blockStart + 3
                            readonly property bool isWork: blockStart >= 9 && blockStart < 18
                            Layout.fillWidth: true
                            height: 12; radius: 2
                            color: isCur ? Theme.primary : (isWork ? Theme.alpha(Theme.success, 0.28) : Theme.alpha(Theme.surface_variant, 0.6))
                        }
                    }
                }

                Text {
                    Layout.preferredWidth: 36
                    horizontalAlignment: Text.AlignRight
                    text: tzRow.ct.hm
                    color: tzRow.workHours ? Theme.primary : Theme.outline
                    font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: tzRow.workHours
                }
            }
        }
    }
}
