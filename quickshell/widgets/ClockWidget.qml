import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import ".."

// Size-aware & expandable Time / Clock desktop widget with upcoming dsearch calendar events.
WidgetFrame {
    id: root

    widgetId: "clock"
    title: "TIME"
    icon: "󰥔"
    minWidth: 215
    minHeight: 112
    maxWidth: 520
    maxHeight: 420
    compactWidth: 292
    compactHeight: 132
    expandedWidth: 344
    expandedHeight: 276

    property date now: new Date()
    property string apiToken: ""
    property var upcomingEvents: []
    property bool loadingEvents: false

    readonly property bool showDetails: expanded || isTall
    readonly property int clockPixelSize: Math.max(24, Math.min(54, Math.round(contentWidth * (showDetails ? 0.145 : 0.17))))

    function isoWeekNumber(d) {
        const target = new Date(Date.UTC(d.getFullYear(), d.getMonth(), d.getDate()));
        const dayNum = target.getUTCDay() || 7;
        target.setUTCDate(target.getUTCDate() + 4 - dayNum);
        const yearStart = new Date(Date.UTC(target.getUTCFullYear(), 0, 1));
        return Math.ceil((((target - yearStart) / 86400000) + 1) / 7);
    }

    function fetchUpcomingEvents() {
        if (!visible || !showDetails) return;
        loadingEvents = true;
        const from = new Date();
        const to = new Date(from.getTime() + 14 * 86400000);
        const fmt = (d) => d.getFullYear() + "-"
            + String(d.getMonth() + 1).padStart(2, "0") + "-"
            + String(d.getDate()).padStart(2, "0");
        const xhr = new XMLHttpRequest();
        xhr.open("GET", "http://127.0.0.1:17891/api/calendar?from=" + fmt(from) + "&to=" + fmt(to));
        if (root.apiToken.length > 0) {
            xhr.setRequestHeader("Authorization", "Bearer " + root.apiToken);
        }
        xhr.onreadystatechange = function () {
            if (!root || xhr.readyState !== XMLHttpRequest.DONE) return;
            root.loadingEvents = false;
            if (xhr.status !== 200) return;
            try {
                const data = JSON.parse(xhr.responseText);
                const list = Array.isArray(data) ? data : (Array.isArray(data.events) ? data.events : []);
                const nowMs = Date.now();
                const filtered = list.filter(ev => {
                    const start = ev.start_ts ? Number(ev.start_ts) * 1000 : Date.parse(ev.start || ev.date || "");
                    return isNaN(start) || start >= nowMs - 3600000;
                });
                root.upcomingEvents = filtered.slice(0, 4);
            } catch (e) {
                root.upcomingEvents = [];
            }
        };
        xhr.send();
    }

    FileView {
        id: tokenFile
        path: Quickshell.env("HOME") + "/.local/state/dsearch/dsearch-api-token"
        printErrors: false
        onLoaded: {
            root.apiToken = String(text() || "").trim();
            if (root.showDetails) root.fetchUpcomingEvents();
        }
    }

    Timer {
        interval: 1000
        running: root.visible && !ShellState.screenLocked
        repeat: true
        onTriggered: root.now = new Date()
    }

    Timer {
        interval: 300000
        running: root.visible && root.showDetails && !ShellState.screenLocked
        repeat: true
        onTriggered: root.fetchUpcomingEvents()
    }

    onShowDetailsChanged: {
        if (showDetails) fetchUpcomingEvents();
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        anchors.topMargin: 10
        anchors.bottomMargin: 12
        spacing: root.showDetails ? 8 : 4

        // Main digital clock row
        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Text {
                text: Qt.formatTime(root.now, "HH:mm")
                color: Theme.foreground
                font.family: Theme.fontFamily
                font.pixelSize: root.clockPixelSize
                font.bold: true
            }

            Text {
                visible: root.contentWidth >= 225 || root.showDetails
                Layout.alignment: Qt.AlignBottom
                Layout.bottomMargin: Math.max(3, Math.round(root.clockPixelSize * 0.14))
                text: ":" + Qt.formatTime(root.now, "ss")
                color: Theme.primary
                font.family: Theme.fontFamily
                font.pixelSize: Math.max(12, Math.round(root.clockPixelSize * 0.36))
                font.bold: true
            }

            Item { Layout.fillWidth: true }

            // Week badge when wide/expanded
            Rectangle {
                visible: root.isWide || root.showDetails
                Layout.alignment: Qt.AlignTop
                Layout.topMargin: 4
                implicitWidth: wkText.implicitWidth + 12
                implicitHeight: 20
                radius: 3
                color: Theme.alpha(Theme.primary, 0.16)
                border.width: 1
                border.color: Theme.alpha(Theme.primary, 0.4)

                Text {
                    id: wkText
                    anchors.centerIn: parent
                    text: "W" + root.isoWeekNumber(root.now)
                    color: Theme.primary
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    font.bold: true
                }
            }
        }

        // Date subtitle
        Text {
            Layout.fillWidth: true
            text: root.contentWidth < 235
                ? Qt.formatDate(root.now, "ddd, d MMM")
                : Qt.formatDate(root.now, "dddd, d MMMM yyyy")
            elide: Text.ElideRight
            color: Theme.on_surface_variant
            font.family: Theme.fontFamily
            font.pixelSize: root.isCompact ? Theme.fontSizeSmall : Theme.fontSize
        }

        // Expanded upcoming calendar events section
        ColumnLayout {
            visible: root.showDetails
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.topMargin: 4
            spacing: 5

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: Theme.outline_variant
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                Text {
                    text: "󰃭"
                    color: Theme.secondary
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                }
                Text {
                    Layout.fillWidth: true
                    text: "UPCOMING"
                    color: Theme.on_surface_variant
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    font.bold: true
                    font.letterSpacing: 0.6
                }
                Text {
                    text: root.loadingEvents ? "Syncing…" : (root.upcomingEvents.length + " events")
                    color: Theme.outline
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                }
            }

            Repeater {
                model: root.upcomingEvents.slice(0, root.contentHeight > 260 ? 4 : 3)
                delegate: Rectangle {
                    required property var modelData
                    Layout.fillWidth: true
                    implicitHeight: 28
                    radius: 3
                    color: Theme.alpha(Theme.surface_variant, 0.72)
                    border.width: 1
                    border.color: Theme.alpha(Theme.outline_variant, 0.8)

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        spacing: 8

                        Rectangle {
                            width: 3
                            height: 14
                            radius: 1
                            color: Theme.primary
                        }

                        Text {
                            Layout.fillWidth: true
                            text: String(parent.parent.modelData.title || parent.parent.modelData.summary || "Event")
                            elide: Text.ElideRight
                            color: Theme.foreground
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                        }

                        Text {
                            text: {
                                const ev = parent.parent.modelData;
                                if (ev.date && ev.time) return String(ev.date).slice(5) + " " + String(ev.time);
                                if (ev.start) return String(ev.start).slice(5, 16).replace("T", " ");
                                return String(ev.date || "");
                            }
                            color: Theme.on_surface_variant
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                        }
                    }
                }
            }

            Text {
                visible: root.upcomingEvents.length === 0 && !root.loadingEvents
                text: "No upcoming calendar events"
                color: Theme.outline
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
            }

            Item { Layout.fillHeight: true }
        }
    }
}
