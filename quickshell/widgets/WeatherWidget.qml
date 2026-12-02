import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

// Size-aware & expandable Weather desktop widget backed by wttr.in JSON API.
WidgetFrame {
    id: root

    widgetId: "weather"
    title: "WEATHER"
    icon: "󰖐"
    minWidth: 220
    minHeight: 118
    maxWidth: 520
    maxHeight: 380
    compactWidth: 268
    compactHeight: 132
    expandedWidth: 356
    expandedHeight: 268

    property bool loading: false
    property string errorText: ""
    property string locationName: ""
    property string tempText: "--"
    property string feelsLikeText: "--"
    property string conditionText: "Loading weather…"
    property string glyph: "󰖐"
    property string humidityText: "--"
    property string windText: "--"
    property string uvText: "--"
    property var forecastDays: []
    property string updatedAt: ""

    readonly property bool showExpandedDetails: expanded || isTall
    readonly property string unitSuffix: Config.desktopWeatherUnits === "f" ? "°F" : "°C"
    readonly property int cacheTtlMs: 1200000 // 20 min
    readonly property string cacheSignature: String(Config.desktopWeatherCity || "").trim().toLowerCase() + "|" + String(Config.desktopWeatherUnits || "c")
    property bool _hydrated: false
    isAsyncWidget: true
    hasData: tempText !== "--" && errorText.length === 0

    function applyWeatherSnapshot(snap, updatedAtMs) {
        if (!snap || typeof snap !== "object") return false;
        root.tempText = String(snap.tempText || "--");
        root.feelsLikeText = String(snap.feelsLikeText || "--");
        root.conditionText = String(snap.conditionText || "Clear");
        root.glyph = String(snap.glyph || "󰖐");
        root.humidityText = String(snap.humidityText || "--");
        root.windText = String(snap.windText || "--");
        root.uvText = String(snap.uvText || "--");
        root.locationName = String(snap.locationName || "");
        root.forecastDays = Array.isArray(snap.forecastDays) ? snap.forecastDays : [];
        root.updatedAt = updatedAtMs > 0 ? Qt.formatTime(new Date(updatedAtMs), "HH:mm") : String(snap.updatedAt || "");
        root.errorText = "";
        return true;
    }

    function hydrateAndMaybeFetch(force) {
        if (!visible) return;
        if (!RuntimeState.isLoaded && !force) return;
        const entry = RuntimeState.getCache("weather", root.cacheTtlMs, root.cacheSignature);
        if (entry.hit) {
            applyWeatherSnapshot(entry.data, entry.updatedAtMs);
            root._hydrated = true;
        }
        if (force || !entry.hit || entry.stale) {
            fetchWeather();
        }
    }

    function weatherGlyph(code) {
        const c = Number(code) || 0;
        if (c === 113) return "󰖙";              // Clear / Sunny
        if (c === 116) return "󰖕";              // Partly cloudy
        if (c === 119 || c === 122) return "󰖐"; // Cloudy / Overcast
        if (c === 143 || c === 248 || c === 260) return "󰖑"; // Fog / Mist
        if (c === 176 || c === 263 || c === 266 || c === 293 || c === 296 || c === 353) return "󰖗"; // Light rain
        if (c === 299 || c === 302 || c === 305 || c === 308 || c === 356 || c === 359) return "󰖖"; // Heavy rain
        if (c === 200 || c === 386 || c === 389 || c === 392 || c === 395) return "󰙾"; // Thunder
        if (c === 179 || c === 227 || c === 230 || c >= 320 && c <= 338 || c === 368 || c === 371) return "󰖘"; // Snow
        return "󰖐";
    }

    function shortDayName(isoDate, idx) {
        if (idx === 0) return "Today";
        const parts = String(isoDate || "").split("-");
        if (parts.length !== 3) return isoDate;
        const d = new Date(Number(parts[0]), Number(parts[1]) - 1, Number(parts[2]));
        return Qt.formatDate(d, "ddd");
    }

    function fetchWeather() {
        if (!visible) return;
        loading = true;
        errorText = "";
        const city = encodeURIComponent(String(Config.desktopWeatherCity || "").trim());
        const url = "https://wttr.in/" + city + "?format=j1";
        const xhr = new XMLHttpRequest();
        xhr.open("GET", url);
        xhr.timeout = 12000;
        xhr.onreadystatechange = function () {
            if (!root || xhr.readyState !== XMLHttpRequest.DONE) return;
            root.loading = false;
            if (xhr.status !== 200) {
                root.errorText = "Offline (HTTP " + xhr.status + ")";
                return;
            }
            try {
                const data = JSON.parse(xhr.responseText);
                const cur = (data.current_condition && data.current_condition[0]) ? data.current_condition[0] : null;
                if (!cur) {
                    root.errorText = "No weather data";
                    return;
                }
                const useF = Config.desktopWeatherUnits === "f";
                root.tempText = (useF ? cur.temp_F : cur.temp_C) + root.unitSuffix;
                root.feelsLikeText = (useF ? cur.FeelsLikeF : cur.FeelsLikeC) + root.unitSuffix;
                root.conditionText = (cur.weatherDesc && cur.weatherDesc[0] && cur.weatherDesc[0].value)
                    ? String(cur.weatherDesc[0].value).trim()
                    : "Clear";
                root.glyph = root.weatherGlyph(cur.weatherCode);
                root.humidityText = String(cur.humidity || "--") + "%";
                root.windText = useF
                    ? (String(cur.windspeedMiles || "--") + " mph")
                    : (String(cur.windspeedKmph || "--") + " km/h");
                root.uvText = "UV " + String(cur.uvIndex || "--");

                const area = (data.nearest_area && data.nearest_area[0]) ? data.nearest_area[0] : null;
                const cityVal = area && area.areaName && area.areaName[0] ? area.areaName[0].value : "";
                const countryVal = area && area.country && area.country[0] ? area.country[0].value : "";
                root.locationName = Config.desktopWeatherCity.trim().length > 0
                    ? Config.desktopWeatherCity.trim()
                    : (cityVal ? (cityVal + (countryVal ? ", " + countryVal : "")) : "Local");

                const days = Array.isArray(data.weather) ? data.weather.slice(0, 3) : [];
                root.forecastDays = days.map((d, idx) => {
                    const midday = (Array.isArray(d.hourly) && d.hourly.length > 4)
                        ? d.hourly[4]
                        : (Array.isArray(d.hourly) && d.hourly[0] ? d.hourly[0] : {});
                    return {
                        label: root.shortDayName(d.date, idx),
                        glyph: root.weatherGlyph(midday.weatherCode),
                        maxT: (useF ? d.maxtempF : d.maxtempC) + "°",
                        minT: (useF ? d.mintempF : d.mintempC) + "°",
                        rain: String(midday.chanceofrain || "0") + "%"
                    };
                });
                root.updatedAt = Qt.formatTime(new Date(), "HH:mm");
                RuntimeState.setCache("weather", {
                    tempText: root.tempText,
                    feelsLikeText: root.feelsLikeText,
                    conditionText: root.conditionText,
                    glyph: root.glyph,
                    humidityText: root.humidityText,
                    windText: root.windText,
                    uvText: root.uvText,
                    locationName: root.locationName,
                    forecastDays: root.forecastDays,
                    updatedAt: root.updatedAt
                }, root.cacheSignature);
            } catch (e) {
                root.errorText = "Parse error";
            }
        };
        xhr.ontimeout = function () {
            root.loading = false;
            root.errorText = "Request timed out";
        };
        xhr.onerror = function () {
            root.loading = false;
            root.errorText = "Network unavailable";
        };
        xhr.send();
    }

    Connections {
        target: Config
        function onDesktopWeatherCityChanged() { root.hydrateAndMaybeFetch(true); }
        function onDesktopWeatherUnitsChanged() { root.hydrateAndMaybeFetch(true); }
    }

    Connections {
        target: RuntimeState
        function onIsLoadedChanged() {
            if (RuntimeState.isLoaded && !root._hydrated) root.hydrateAndMaybeFetch(false);
        }
    }

    Timer {
        interval: 60000 // check staleness every 1 min; refreshes when cache age >= 20 min
        running: root.visible && !ShellState.screenLocked
        repeat: true
        onTriggered: root.hydrateAndMaybeFetch(false)
    }

    Component.onCompleted: hydrateAndMaybeFetch(false)

    headerActions: [
        Rectangle {
            width: 20
            height: 20
            radius: 3
            anchors.verticalCenter: parent.verticalCenter
            color: refreshMouse.containsMouse ? Theme.alpha(Theme.primary, 0.2) : "transparent"

            Text {
                anchors.centerIn: parent
                text: "󰑐"
                color: root.loading ? Theme.primary : Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: 12
            }

            MouseArea {
                id: refreshMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.fetchWeather()
            }
        }
    ]

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        // Primary condition row
        RowLayout {
            Layout.fillWidth: true
            spacing: 12

            Text {
                text: root.glyph
                color: Theme.primary
                font.family: Theme.fontFamily
                font.pixelSize: root.isCompact ? 34 : 42
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    Text {
                        text: root.tempText
                        color: Theme.foreground
                        font.family: Theme.fontFamily
                        font.pixelSize: root.isCompact ? 24 : 30
                        font.bold: true
                    }
                    Item { Layout.fillWidth: true }
                    Text {
                        visible: root.updatedAt.length > 0 && root.isWide
                        text: root.updatedAt
                        color: Theme.outline
                        font.family: Theme.fontFamily
                        font.pixelSize: 9
                    }
                }

                Text {
                    Layout.fillWidth: true
                    text: root.errorText.length > 0 ? root.errorText : root.conditionText
                    elide: Text.ElideRight
                    color: root.errorText.length > 0 ? Theme.warning : Theme.on_surface_variant
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                }

                Text {
                    visible: root.locationName.length > 0
                    Layout.fillWidth: true
                    text: "󰍎 " + root.locationName
                    elide: Text.ElideRight
                    color: Theme.outline
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                }
            }
        }

        // Metric pills strip (shown when wide or expanded)
        RowLayout {
            visible: (root.isWide || root.showExpandedDetails) && root.errorText.length === 0
            Layout.fillWidth: true
            spacing: 6

            Repeater {
                model: [
                    { icon: "󰔏", val: root.feelsLikeText },
                    { icon: "󰖎", val: root.humidityText },
                    { icon: "󰖝", val: root.windText }
                ]
                delegate: Rectangle {
                    required property var modelData
                    Layout.fillWidth: true
                    implicitHeight: 24
                    radius: 3
                    color: Theme.alpha(Theme.surface_variant, 0.72)
                    border.width: 1
                    border.color: Theme.alpha(Theme.outline_variant, 0.7)

                    Row {
                        anchors.centerIn: parent
                        spacing: 4
                        Text {
                            text: parent.parent.modelData.icon
                            color: Theme.secondary
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                        }
                        Text {
                            text: parent.parent.modelData.val
                            color: Theme.foreground
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                        }
                    }
                }
            }
        }

        // 3-Day Forecast strip (shown when expanded / tall)
        ColumnLayout {
            visible: root.showExpandedDetails && root.forecastDays.length > 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 6

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: Theme.outline_variant
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 6

                Repeater {
                    model: root.forecastDays
                    delegate: Rectangle {
                        required property var modelData
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: 4
                        color: Theme.alpha(Theme.surface_variant, 0.65)
                        border.width: 1
                        border.color: Theme.alpha(Theme.outline_variant, 0.75)

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 6
                            spacing: 2

                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: String(parent.parent.modelData.label || "")
                                color: Theme.on_surface_variant
                                font.family: Theme.fontFamily
                                font.pixelSize: 10
                                font.bold: true
                            }

                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: String(parent.parent.modelData.glyph || "󰖐")
                                color: Theme.primary
                                font.family: Theme.fontFamily
                                font.pixelSize: 20
                            }

                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: String(parent.parent.modelData.maxT || "") + " / " + String(parent.parent.modelData.minT || "")
                                color: Theme.foreground
                                font.family: Theme.fontFamily
                                font.pixelSize: 10
                            }

                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: "󰖗 " + String(parent.parent.modelData.rain || "0%")
                                color: Theme.outline
                                font.family: Theme.fontFamily
                                font.pixelSize: 9
                            }
                        }
                    }
                }
            }
        }
    }
}
