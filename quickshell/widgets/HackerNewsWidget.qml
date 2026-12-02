import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

WidgetFrame {
    id: root

    widgetId: "hackernews"
    title: "HACKER NEWS"
    icon: "󰎕"
    minWidth: 250
    minHeight: 168
    maxWidth: 580
    maxHeight: 500
    compactWidth: 316
    compactHeight: 210
    expandedWidth: 430
    expandedHeight: 356

    property var stories: []
    property bool loading: false
    property string err: ""
    property bool _hydrated: false
    isAsyncWidget: true
    hasData: stories.length > 0
    readonly property int cacheTtlMs: 1800000 // 30 min

    function hydrateAndMaybeFetch(force) {
        if (!visible) return;
        if (!RuntimeState.isLoaded && !force) return;
        const entry = RuntimeState.getCache("hackernews", root.cacheTtlMs);
        if (entry.hit && Array.isArray(entry.data)) {
            root.stories = entry.data;
            root._hydrated = true;
        }
        if (force || !entry.hit || entry.stale) fetchStories();
    }

    function fetchStories() {
        if (!visible) return;
        loading = true;
        err = "";
        const xhr = new XMLHttpRequest();
        xhr.open("GET", "https://hn.algolia.com/api/v1/search?tags=front_page&hitsPerPage=10");
        xhr.timeout = 10000;
        xhr.onreadystatechange = function () {
            if (!root || xhr.readyState !== XMLHttpRequest.DONE) return;
            root.loading = false;
            if (xhr.status !== 200) { root.err = "Offline"; return; }
            try {
                const data = JSON.parse(xhr.responseText);
                const hits = Array.isArray(data.hits) ? data.hits : [];
                root.stories = hits.map(h => ({
                    title: String(h.title || ""),
                    url: String(h.url || ("https://news.ycombinator.com/item?id=" + h.objectID)),
                    pts: Number(h.points) || 0,
                    comments: Number(h.num_comments) || 0
                }));
                RuntimeState.setCache("hackernews", root.stories);
            } catch (e) {
                root.err = "Parse error";
            }
        };
        xhr.onerror = function () { root.loading = false; root.err = "Offline"; };
        xhr.send();
    }

    Connections {
        target: RuntimeState
        function onIsLoadedChanged() { if (RuntimeState.isLoaded && !root._hydrated) root.hydrateAndMaybeFetch(false); }
    }

    Timer { interval: 60000; running: root.visible && !ShellState.screenLocked; repeat: true; onTriggered: root.hydrateAndMaybeFetch(false) }
    Component.onCompleted: hydrateAndMaybeFetch(false)

    headerActions: [
        Rectangle {
            width: 20; height: 20; radius: 3; anchors.verticalCenter: parent.verticalCenter
            color: rM.containsMouse ? Theme.alpha(Theme.primary, 0.2) : "transparent"
            Text { anchors.centerIn: parent; text: "󰑐"; color: root.loading ? Theme.primary : Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 11 }
            MouseArea { id: rM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.fetchStories() }
        }
    ]

    Item {
        anchors.fill: parent

        Text {
            anchors.centerIn: parent
            visible: root.stories.length === 0
            text: root.err.length > 0 ? root.err : (root.loading ? "Loading stories…" : "No stories")
            color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall
        }

        ListView {
            anchors.fill: parent
            anchors.margins: 10
            spacing: 5
            clip: true
            model: root.stories.slice(0, (root.expanded || root.isTall) ? 10 : 4)
            delegate: Rectangle {
                id: hRow
                required property var modelData
                width: ListView.view.width
                height: root.expanded ? 34 : 30
                radius: 3
                color: hM.containsMouse ? Theme.alpha(Theme.primary, 0.14) : Theme.alpha(Theme.surface_variant, 0.52)
                border.width: 1; border.color: hM.containsMouse ? Theme.primary : Theme.alpha(Theme.outline_variant, 0.65)

                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8; spacing: 8
                    Text { text: "▲" + hRow.modelData.pts; color: Theme.secondary; font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true }
                    Text { Layout.fillWidth: true; text: hRow.modelData.title; elide: Text.ElideRight; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10 }
                    Text { visible: root.isWide; text: "󰆈" + hRow.modelData.comments; color: Theme.outline; font.family: Theme.fontFamily; font.pixelSize: 9 }
                }

                MouseArea {
                    id: hM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: Quickshell.execDetached(["xdg-open", hRow.modelData.url])
                }
            }
        }
    }
}
