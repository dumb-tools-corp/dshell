import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import ".."

WidgetFrame {
    id: root
    widgetId: "github"
    title: "GITHUB PULSE"
    icon: "󰊤"
    minWidth: 235; minHeight: 152; maxWidth: 480; maxHeight: 360
    compactWidth: 296; compactHeight: 176; expandedWidth: 392; expandedHeight: 286

    readonly property string username: {
        const d = Config.desktopWidgetData && Config.desktopWidgetData["github_cfg"];
        return String((d && d.username) || "oarabilekoore").trim() || "oarabilekoore";
    }

    property int reposCount: 0
    property int followers: 0
    property int following: 0
    property var topRepos: []
    property bool loaded: false
    property bool loading: false
    property string errorText: ""
    property bool _hydrated: false
    isAsyncWidget: true
    hasData: loaded || reposCount > 0 || topRepos.length > 0
    readonly property int cacheTtlMs: 600000 // 10 min

    function hydrateAndMaybeFetch(force) {
        if (!visible) return;
        if (!RuntimeState.isLoaded && !force) return;
        const entry = RuntimeState.getCache("github", root.cacheTtlMs, root.username.toLowerCase());
        if (entry.hit && entry.data) {
            root.reposCount = Number(entry.data.reposCount) || 0;
            root.followers = Number(entry.data.followers) || 0;
            root.following = Number(entry.data.following) || 0;
            root.topRepos = Array.isArray(entry.data.topRepos) ? entry.data.topRepos : [];
            root.loaded = true;
            root.errorText = "";
            root._hydrated = true;
        }
        if (force || !entry.hit || entry.stale) refresh();
    }

    function refresh() {
        if (ghProc.running) return;
        loading = true;
        errorText = "";
        const u = root.username.replace(/[^a-zA-Z0-9_-]/g, "");
        ghProc.command = ["sh", "-c", "curl -sf -m 6 'https://api.github.com/users/" + u + "' 2>/dev/null; echo '---SPLIT---'; curl -sf -m 6 'https://api.github.com/users/" + u + "/repos?sort=updated&per_page=5' 2>/dev/null"];
        ghProc.running = true;
    }

    Process {
        id: ghProc
        stdout: StdioCollector {
            onStreamFinished: {
                root.loading = false;
                const parts = text.split("---SPLIT---");
                let gotUser = false;
                try {
                    if (parts[0] && parts[0].trim().length > 0) {
                        const u = JSON.parse(parts[0]);
                        if (u && u.login) {
                            root.reposCount = Number(u.public_repos) || 0;
                            root.followers = Number(u.followers) || 0;
                            root.following = Number(u.following) || 0;
                            root.loaded = true;
                            root.errorText = "";
                            gotUser = true;
                        }
                    }
                    if (parts[1] && parts[1].trim().length > 0) {
                        const arr = JSON.parse(parts[1]);
                        if (Array.isArray(arr)) {
                            root.topRepos = arr.map(r => ({
                                name: String(r.name || ""),
                                stars: Number(r.stargazers_count) || 0,
                                lang: String(r.language || ""),
                                url: String(r.html_url || "")
                            }));
                        }
                    }
                    if (gotUser) {
                        RuntimeState.setCache("github", {
                            reposCount: root.reposCount,
                            followers: root.followers,
                            following: root.following,
                            topRepos: root.topRepos
                        }, root.username.toLowerCase());
                    } else if (!root.loaded) {
                        root.errorText = "Offline / rate-limited";
                    }
                } catch (e) {
                    if (!root.loaded) root.errorText = "Unable to load profile";
                }
            }
        }
        onExited: root.loading = false
    }

    Connections {
        target: RuntimeState
        function onIsLoadedChanged() { if (RuntimeState.isLoaded && !root._hydrated) root.hydrateAndMaybeFetch(false); }
    }

    onUsernameChanged: {
        loaded = false;
        topRepos = [];
        errorText = "";
        hydrateAndMaybeFetch(true);
    }
    Timer { interval: 60000; running: root.visible && root.isStackTop; repeat: true; onTriggered: root.hydrateAndMaybeFetch(false) }
    Component.onCompleted: hydrateAndMaybeFetch(false)

    headerActions: [
        Rectangle {
            width: 20; height: 20; radius: 3; anchors.verticalCenter: parent.verticalCenter
            color: gRfM.containsMouse ? Theme.surface_variant : "transparent"
            Text { anchors.centerIn: parent; text: "󰑐"; color: root.loading ? Theme.primary : Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 11 }
            MouseArea { id: gRfM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.refresh() }
        }
    ]

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            Text { text: "@" + root.username; color: Theme.primary; font.family: Theme.fontFamily; font.pixelSize: 13; font.bold: true }
            Item { Layout.fillWidth: true }
            Text {
                text: root.loaded
                    ? (root.reposCount + " repos · " + root.followers + " followers")
                    : (root.loading ? "Loading…" : (root.errorText || "Unavailable"))
                color: (!root.loaded && root.errorText.length > 0) ? Theme.warning : Theme.on_surface_variant
                font.family: Theme.fontFamily; font.pixelSize: 9
            }
        }

        ListView {
            Layout.fillWidth: true; Layout.fillHeight: true
            clip: true; spacing: 4
            model: root.topRepos
            delegate: Rectangle {
                id: rRow
                required property var modelData
                width: ListView.view.width; height: 28; radius: 3
                color: rM.containsMouse ? Theme.alpha(Theme.primary, 0.16) : Theme.alpha(Theme.surface_variant, 0.52)
                border.width: 1; border.color: Theme.outline_variant
                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8; spacing: 6
                    Text { Layout.fillWidth: true; text: rRow.modelData.name; elide: Text.ElideRight; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true }
                    Text { visible: rRow.modelData.lang.length > 0; text: rRow.modelData.lang; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 9 }
                    Text { text: "★ " + rRow.modelData.stars; color: Theme.warning; font.family: Theme.fontFamily; font.pixelSize: 9 }
                }
                MouseArea { id: rM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: if (rRow.modelData.url) Quickshell.execDetached(["xdg-open", rRow.modelData.url]) }
            }
        }
    }
}
