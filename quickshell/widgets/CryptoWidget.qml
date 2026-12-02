import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import ".."

WidgetFrame {
    id: root
    widgetId: "crypto"
    title: "CRYPTO TICKER"
    icon: "󰠓"
    minWidth: 230; minHeight: 146; maxWidth: 440; maxHeight: 340
    compactWidth: 284; compactHeight: 168; expandedWidth: 368; expandedHeight: 260

    readonly property var coinIds: {
        const d = Config.desktopWidgetData && Config.desktopWidgetData["crypto_cfg"];
        const raw = (d && d.coins) ? String(d.coins) : "bitcoin, ethereum, solana";
        return raw.split(",").map(s => s.trim().toLowerCase()).filter(s => s.length > 0).slice(0, 6);
    }

    property var rows: []
    property bool loading: false
    property bool _hydrated: false
    isAsyncWidget: true
    hasData: rows.length > 0
    readonly property int cacheTtlMs: 180000 // 3 min
    readonly property string cacheSig: coinIds.join(",")

    function hydrateAndMaybeFetch(force) {
        if (!visible) return;
        if (!RuntimeState.isLoaded && !force) return;
        const entry = RuntimeState.getCache("crypto", root.cacheTtlMs, root.cacheSig);
        if (entry.hit && Array.isArray(entry.data)) {
            root.rows = entry.data;
            root._hydrated = true;
        }
        if (force || !entry.hit || entry.stale) refresh();
    }

    function refresh() {
        if (fxProc.running || coinIds.length === 0) return;
        loading = true;
        const ids = coinIds.join(",").replace(/[^a-z0-9,-]/g, "");
        fxProc.command = ["curl", "-sf", "-m", "6", "https://api.coingecko.com/api/v3/simple/price?ids=" + ids + "&vs_currencies=usd&include_24hr_change=true"];
        fxProc.running = true;
    }

    Process {
        id: fxProc
        stdout: StdioCollector {
            onStreamFinished: {
                root.loading = false;
                try {
                    const obj = JSON.parse(text);
                    const out = [];
                    for (let i = 0; i < root.coinIds.length; i++) {
                        const id = root.coinIds[i];
                        if (obj[id]) {
                            out.push({
                                name: id.toUpperCase(),
                                price: Number(obj[id].usd) || 0,
                                chg: Number(obj[id].usd_24h_change) || 0
                            });
                        }
                    }
                    root.rows = out;
                    if (out.length > 0) RuntimeState.setCache("crypto", out, root.cacheSig);
                } catch (e) {}
            }
        }
        onExited: root.loading = false
    }

    Connections {
        target: RuntimeState
        function onIsLoadedChanged() { if (RuntimeState.isLoaded && !root._hydrated) root.hydrateAndMaybeFetch(false); }
    }

    onCoinIdsChanged: hydrateAndMaybeFetch(true)
    Timer { interval: 30000; running: root.visible && root.isStackTop; repeat: true; onTriggered: root.hydrateAndMaybeFetch(false) }
    Component.onCompleted: hydrateAndMaybeFetch(false)

    headerActions: [
        Rectangle {
            width: 20; height: 20; radius: 3; anchors.verticalCenter: parent.verticalCenter
            color: rfM.containsMouse ? Theme.surface_variant : "transparent"
            Text { anchors.centerIn: parent; text: "󰑐"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 11 }
            MouseArea { id: rfM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.refresh() }
        }
    ]

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 10
        spacing: 5

        Text {
            visible: root.rows.length === 0
            Layout.fillWidth: true; Layout.fillHeight: true
            horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
            text: root.loading ? "Fetching prices…" : "Offline / rate-limited"
            color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall
        }

        ListView {
            visible: root.rows.length > 0
            Layout.fillWidth: true; Layout.fillHeight: true
            clip: true; spacing: 5
            model: root.rows
            delegate: Rectangle {
                id: cRow
                required property var modelData
                readonly property bool up: modelData.chg >= 0
                width: ListView.view.width; height: 34; radius: 4
                color: Theme.alpha(Theme.surface_variant, 0.55)
                border.width: 1; border.color: Theme.outline_variant

                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10; spacing: 8
                    Text { Layout.fillWidth: true; text: cRow.modelData.name; elide: Text.ElideRight; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true }
                    Text {
                        readonly property real p: Number(cRow.modelData.price) || 0
                        text: "$" + (p >= 100 ? p.toFixed(0) : (p >= 1 ? p.toFixed(2) : (p >= 0.01 ? p.toFixed(4) : p.toFixed(6))))
                        color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 11; font.bold: true
                    }
                    Text {
                        text: (cRow.up ? "+" : "") + cRow.modelData.chg.toFixed(1) + "%"
                        color: cRow.up ? Theme.success : Theme.error
                        font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true
                    }
                }
            }
        }
    }
}
