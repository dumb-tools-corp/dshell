import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import ".."

// Size-aware & expandable Stocks Watchlist desktop widget with 5-day sparklines,
// stale-while-revalidate caching via RuntimeState, and hydration tracking for Widget Stacks.
WidgetFrame {
    id: root

    widgetId: "stocks"
    title: "STOCKS"
    icon: "󰄪"
    minWidth: 215
    minHeight: 112
    maxWidth: 480
    maxHeight: 380
    compactWidth: 215
    compactHeight: 112
    expandedWidth: 380
    expandedHeight: 280

    readonly property var symbols: {
        const d = Config.desktopWidgetData && Config.desktopWidgetData["stocks_cfg"];
        const raw = (d && d.symbols) ? String(d.symbols) : "AAPL, NVDA, MSFT, TSLA, SPY";
        return raw.split(/[\s,;]+/)
            .map(s => s.trim().toUpperCase().replace(/[^A-Z0-9.\-^=]/g, ""))
            .filter(s => s.length > 0)
            .slice(0, 8);
    }

    property var rows: []
    property bool loading: false
    property string errorText: ""
    property string updatedAt: ""
    property bool _hydrated: false

    readonly property bool showDetails: expanded || isTall
    readonly property int cacheTtlMs: 300000 // 5 min
    readonly property string cacheSig: symbols.join(",")

    isAsyncWidget: true
    hasData: rows.length > 0
    wantsKeyboardFocus: addTickerIn.activeFocus || tickerHover.hovered

    function releaseFocus() {
        addTickerIn.focus = false;
    }

    function saveSymbols(list) {
        const clean = [];
        for (let i = 0; i < list.length; i++) {
            const s = String(list[i] || "").trim().toUpperCase().replace(/[^A-Z0-9.\-^=]/g, "");
            if (s && clean.indexOf(s) < 0) clean.push(s);
        }
        const cur = Object.assign({}, (Config.desktopWidgetData && Config.desktopWidgetData["stocks_cfg"]) || {});
        cur.symbols = clean.slice(0, 8).join(", ");
        Config.setWidgetData("stocks_cfg", cur);
    }

    function addSymbol(raw) {
        const sym = String(raw || "").trim().toUpperCase().replace(/[^A-Z0-9.\-^=]/g, "");
        if (!sym) return;
        const next = symbols.slice();
        if (next.indexOf(sym) < 0) {
            next.push(sym);
            saveSymbols(next);
        }
        addTickerIn.text = "";
    }

    function removeSymbol(sym) {
        const next = symbols.filter(s => s !== sym);
        if (next.length > 0) saveSymbols(next);
    }

    function formatPrice(p, currency) {
        const n = Number(p) || 0;
        const prefix = (currency === "EUR") ? "€" : (currency === "GBP" ? "£" : "$");
        return prefix + (n >= 1000 ? n.toFixed(0) : n.toFixed(2));
    }

    function hydrateAndMaybeFetch(force) {
        if (!visible) return;
        if (!RuntimeState.isLoaded && !force) return;
        const entry = RuntimeState.getCache("stocks", root.cacheTtlMs, root.cacheSig);
        if (entry.hit && Array.isArray(entry.data) && entry.data.length > 0) {
            root.rows = entry.data;
            root.updatedAt = entry.updatedAtMs > 0 ? Qt.formatTime(new Date(entry.updatedAtMs), "HH:mm") : "";
            root._hydrated = true;
            root.errorText = "";
        }
        if (force || !entry.hit || entry.stale) refresh();
    }

    function refresh() {
        if (stockProc.running || symbols.length === 0) return;
        loading = true;
        errorText = "";
        stockProc.command = ["python3", Quickshell.shellPath("scripts/fetch_stocks.py")].concat(symbols);
        stockProc.running = true;
    }

    Process {
        id: stockProc
        stdout: StdioCollector {
            onStreamFinished: {
                root.loading = false;
                try {
                    const obj = JSON.parse(String(text || "{}"));
                    if (obj && obj.ok && Array.isArray(obj.rows) && obj.rows.length > 0) {
                        root.rows = obj.rows;
                        root.updatedAt = Qt.formatTime(new Date(), "HH:mm");
                        root.errorText = "";
                        root._hydrated = true;
                        RuntimeState.setCache("stocks", obj.rows, root.cacheSig);
                    } else if (root.rows.length === 0) {
                        root.errorText = "Unable to load quotes";
                    }
                } catch (e) {
                    if (root.rows.length === 0) root.errorText = "Quote fetch failed";
                }
            }
        }
    }

    Connections {
        target: RuntimeState
        function onIsLoadedChanged() {
            if (RuntimeState.isLoaded && !root._hydrated) root.hydrateAndMaybeFetch(false);
        }
    }

    onSymbolsChanged: hydrateAndMaybeFetch(true)

    Timer {
        interval: 60000
        running: root.visible && root.isStackTop
        repeat: true
        onTriggered: root.hydrateAndMaybeFetch(false)
    }

    Component.onCompleted: hydrateAndMaybeFetch(false)

    headerActions: [
        Rectangle {
            width: 20; height: 20; radius: Config.cornerRadius
            anchors.verticalCenter: parent.verticalCenter
            color: rfM.containsMouse ? Theme.surface_variant : "transparent"
            Text {
                anchors.centerIn: parent
                text: root.loading ? "󰔟" : "󰑐"
                color: rfM.containsMouse ? Theme.primary : Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: 11
            }
            MouseArea {
                id: rfM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                onClicked: root.refresh()
            }
        }
    ]

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: root.isCompact ? 8 : 10
        spacing: root.isCompact ? 4 : 6

        // Loading / empty state
        Item {
            visible: root.rows.length === 0
            Layout.fillWidth: true
            Layout.fillHeight: true

            Text {
                anchors.centerIn: parent
                text: root.loading ? "Loading quotes…" : (root.errorText || "No symbols configured")
                color: Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: 11
            }
        }

        // Stock rows (scrollable when expanded)
        ListView {
            visible: root.rows.length > 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: root.isCompact ? 4 : 6
            interactive: root.showDetails
            model: root.showDetails ? root.rows : root.rows.slice(0, root.height < 130 ? 3 : 4)
            delegate: RowLayout {
                id: qRow
                required property var modelData
                readonly property bool up: Number(modelData.pct || 0) >= 0
                readonly property color trendColor: up ? Theme.success : Theme.error

                width: ListView.view.width
                height: root.showDetails ? 28 : 20
                spacing: 6

                // Symbol & optional name when expanded
                ColumnLayout {
                    Layout.preferredWidth: root.showDetails ? 96 : 52
                    spacing: 0
                    Text {
                        Layout.fillWidth: true
                        text: qRow.modelData.symbol
                        elide: Text.ElideRight
                        color: Theme.foreground
                        font.family: Theme.fontFamily
                        font.pixelSize: root.isCompact ? 11 : 12
                        font.bold: true
                    }
                    Text {
                        visible: root.showDetails
                        Layout.fillWidth: true
                        text: qRow.modelData.name || ""
                        elide: Text.ElideRight
                        color: Theme.outline
                        font.family: Theme.fontFamily
                        font.pixelSize: 9
                    }
                }

                // 5-day mini sparkline (shown when expanded / wide)
                Canvas {
                    id: sparkCanvas
                    visible: root.showDetails && Array.isArray(qRow.modelData.spark) && qRow.modelData.spark.length >= 2
                    Layout.fillWidth: true
                    Layout.preferredHeight: 18
                    property var pts: qRow.modelData.spark || []
                    property color strokeCol: qRow.trendColor
                    onPtsChanged: requestPaint()
                    onStrokeColChanged: requestPaint()
                    onPaint: {
                        const ctx = getContext("2d");
                        ctx.reset();
                        if (!pts || pts.length < 2) return;
                        let lo = pts[0], hi = pts[0];
                        for (let i = 1; i < pts.length; i++) {
                            if (pts[i] < lo) lo = pts[i];
                            if (pts[i] > hi) hi = pts[i];
                        }
                        const span = Math.max(0.001, hi - lo);
                        ctx.strokeStyle = String(strokeCol);
                        ctx.lineWidth = 1.6;
                        ctx.beginPath();
                        for (let i = 0; i < pts.length; i++) {
                            const x = (i / (pts.length - 1)) * (width - 4) + 2;
                            const y = (height - 3) - ((pts[i] - lo) / span) * (height - 6);
                            if (i === 0) ctx.moveTo(x, y);
                            else ctx.lineTo(x, y);
                        }
                        ctx.stroke();
                    }
                }

                Item {
                    visible: !sparkCanvas.visible
                    Layout.fillWidth: true
                }

                // Price
                Text {
                    text: root.formatPrice(qRow.modelData.price, qRow.modelData.currency)
                    color: Theme.foreground
                    font.family: Theme.fontFamily
                    font.pixelSize: root.isCompact ? 11 : 12
                    font.bold: true
                }

                // Daily % badge
                Rectangle {
                    Layout.preferredWidth: pctLbl.implicitWidth + 10
                    Layout.preferredHeight: root.isCompact ? 17 : 19
                    radius: Config.cornerRadius
                    color: Theme.alpha(qRow.trendColor, 0.16)
                    border.width: 1
                    border.color: Theme.alpha(qRow.trendColor, 0.45)

                    Text {
                        id: pctLbl
                        anchors.centerIn: parent
                        text: (qRow.up ? "+" : "") + Number(qRow.modelData.pct || 0).toFixed(2) + "%"
                        color: qRow.trendColor
                        font.family: Theme.fontFamily
                        font.pixelSize: 9
                        font.bold: true
                    }
                }

                // Quick remove symbol button (expanded only)
                Text {
                    visible: root.showDetails && root.symbols.length > 1
                    text: "✕"
                    color: rmSymM.containsMouse ? Theme.error : Theme.outline
                    font.family: Theme.fontFamily
                    font.pixelSize: 9
                    MouseArea {
                        id: rmSymM; anchors.fill: parent; anchors.margins: -3; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: root.removeSymbol(qRow.modelData.symbol)
                    }
                }
            }
        }

        // Expanded footer: add ticker + updated timestamp
        RowLayout {
            visible: root.showDetails
            Layout.fillWidth: true
            spacing: 6

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 24
                radius: Config.cornerRadius
                color: Theme.background
                border.width: 1
                border.color: addTickerIn.activeFocus ? Theme.primary : Theme.outline_variant

                HoverHandler { id: tickerHover }

                TextInput {
                    id: addTickerIn
                    anchors.fill: parent
                    anchors.leftMargin: 7; anchors.rightMargin: 7
                    verticalAlignment: TextInput.AlignVCenter
                    selectByMouse: true
                    clip: true
                    color: Theme.foreground
                    selectionColor: Theme.primary
                    selectedTextColor: Theme.on_primary
                    font.family: Theme.fontFamily; font.pixelSize: 10
                    onAccepted: root.addSymbol(text)
                    Keys.onEscapePressed: addTickerIn.focus = false

                    Text {
                        visible: addTickerIn.text.length === 0
                        anchors.verticalCenter: parent.verticalCenter
                        text: "+ Ticker (e.g. AMD, GOOG)…"
                        color: Theme.outline
                        font.family: Theme.fontFamily; font.pixelSize: 10
                    }
                }
            }

            Rectangle {
                Layout.preferredWidth: 38
                Layout.preferredHeight: 24
                radius: Config.cornerRadius
                color: addTickM.containsMouse ? Theme.primary : Theme.surface_variant
                border.width: 1; border.color: addTickM.containsMouse ? Theme.primary : Theme.outline_variant
                Text {
                    anchors.centerIn: parent; text: "Add"
                    color: addTickM.containsMouse ? Theme.on_primary : Theme.foreground
                    font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true
                }
                MouseArea {
                    id: addTickM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: root.addSymbol(addTickerIn.text)
                }
            }

            Text {
                visible: root.updatedAt.length > 0
                text: root.updatedAt
                color: Theme.outline
                font.family: Theme.fontFamily; font.pixelSize: 9
            }
        }
    }
}
