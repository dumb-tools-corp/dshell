import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

WidgetFrame {
    id: root
    widgetId: "unitconv"
    title: "UNIT CONVERTER"
    icon: "󰑡"
    minWidth: 230; minHeight: 152; maxWidth: 440; maxHeight: 320
    compactWidth: 280; compactHeight: 176; expandedWidth: 364; expandedHeight: 252

    readonly property var savedState: Config.getWidgetData("unitconv", { modeIdx: 0, val: 22, reversed: false })
    property int modeIdx: Math.max(0, Math.min(3, Number(savedState && savedState.modeIdx) || 0))
    property real val: Number(savedState && savedState.val !== undefined ? savedState.val : 22)
    property bool reversed: !!(savedState && savedState.reversed)

    wantsKeyboardFocus: valIn.activeFocus || inHover.hovered
    function releaseFocus() { valIn.focus = false; }

    function saveState() {
        Config.setWidgetData("unitconv", { modeIdx: root.modeIdx, val: root.val, reversed: root.reversed });
    }

    function setValue(v) {
        let n = Number(v);
        if (!isFinite(n)) return;
        if (root.modeIdx !== 0) n = Math.max(0, n);
        root.val = Math.round(n * 1000) / 1000;
        if (!valIn.activeFocus) valIn.text = String(root.val);
        saveState();
    }

    readonly property var modes: [
        { name: "Temp",   uA: "°C",  uB: "°F",  step: 1,   def: 22 },
        { name: "Dist",   uA: "km",  uB: "mi",  step: 5,   def: 10 },
        { name: "Mass",   uA: "kg",  uB: "lb",  step: 1,   def: 70 },
        { name: "Data",   uA: "GB",  uB: "GiB", step: 16,  def: 64 }
    ]
    readonly property var cur: modes[modeIdx]
    readonly property string fromUnit: reversed ? cur.uB : cur.uA
    readonly property string toUnit: reversed ? cur.uA : cur.uB
    readonly property real converted: {
        if (modeIdx === 0) return reversed ? ((val - 32.0) * 5.0 / 9.0) : (val * 9.0 / 5.0 + 32.0);
        if (modeIdx === 1) return reversed ? (val / 0.621371) : (val * 0.621371);
        if (modeIdx === 2) return reversed ? (val / 2.20462) : (val * 2.20462);
        return reversed ? (val / 0.931323) : (val * 0.931323);
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        RowLayout {
            Layout.fillWidth: true; spacing: 4
            Repeater {
                model: root.modes
                delegate: Rectangle {
                    id: tBtn
                    required property var modelData
                    required property int index
                    readonly property bool sel: root.modeIdx === index
                    Layout.fillWidth: true; height: 22; radius: 4
                    color: sel ? Theme.primary : Theme.alpha(Theme.surface_variant, 0.7)
                    Text { anchors.centerIn: parent; text: tBtn.modelData.name; color: tBtn.sel ? Theme.on_primary : Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: tBtn.sel }
                    MouseArea {
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.modeIdx = tBtn.index;
                            root.reversed = false;
                            root.setValue(tBtn.modelData.def);
                            valIn.text = String(root.val);
                        }
                    }
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true; Layout.fillHeight: true; radius: 6
            color: Theme.alpha(Theme.surface_variant, 0.6); border.width: 1; border.color: valIn.activeFocus ? Theme.primary : Theme.outline_variant
            HoverHandler { id: inHover }
            RowLayout {
                anchors.fill: parent; anchors.margins: 10; spacing: 6
                Column {
                    Layout.fillWidth: true
                    spacing: 2
                    Row {
                        spacing: 4
                        TextInput {
                            id: valIn
                            width: 66
                            text: String(root.val)
                            color: Theme.foreground
                            font.family: Theme.fontFamily; font.pixelSize: 15; font.bold: true
                            selectByMouse: true
                            clip: true
                            onTextEdited: {
                                const parsed = parseFloat(text);
                                if (!isNaN(parsed)) {
                                    root.val = root.modeIdx === 0 ? parsed : Math.max(0, parsed);
                                    root.saveState();
                                }
                            }
                            onAccepted: { focus = false; root.setValue(parseFloat(text)); }
                            Keys.onEscapePressed: focus = false
                        }
                        Text { text: root.fromUnit; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 12; font.bold: true; anchors.baseline: valIn.baseline }
                    }
                    Text { text: "INPUT (TYPE)"; color: Theme.outline; font.family: Theme.fontFamily; font.pixelSize: 8 }
                }

                Rectangle {
                    width: 24; height: 24; radius: 12
                    color: swapM.containsMouse ? Theme.alpha(Theme.primary, 0.22) : "transparent"
                    border.width: 1; border.color: Theme.outline_variant
                    Text { anchors.centerIn: parent; text: "⇄"; color: Theme.primary; font.family: Theme.fontFamily; font.pixelSize: 12; font.bold: true }
                    MouseArea {
                        id: swapM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: { root.reversed = !root.reversed; root.saveState(); }
                    }
                }

                Column {
                    Layout.fillWidth: true
                    spacing: 2
                    Text {
                        anchors.right: parent.right
                        text: root.converted.toFixed(2).replace(/\.?0+$/, "") + " " + root.toUnit
                        color: Theme.primary; font.family: Theme.fontFamily; font.pixelSize: 15; font.bold: true
                        MouseArea {
                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                const out = root.converted.toFixed(2).replace(/\.?0+$/, "") + " " + root.toUnit;
                                Quickshell.execDetached(["wl-copy", "--", out]);
                                Notify.status("Copied " + out);
                            }
                        }
                    }
                    Text { anchors.right: parent.right; text: "RESULT (CLICK COPY)"; color: Theme.outline; font.family: Theme.fontFamily; font.pixelSize: 8 }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true; spacing: 6
            Repeater {
                model: [-10, -1, 1, 10]
                delegate: Rectangle {
                    id: nB
                    required property int modelData
                    readonly property real d: modelData * root.cur.step
                    Layout.fillWidth: true; height: 24; radius: 4
                    color: nM.containsMouse ? Theme.primary : Theme.alpha(Theme.surface_variant, 0.7)
                    border.width: 1; border.color: Theme.outline_variant
                    Text { anchors.centerIn: parent; text: (nB.d > 0 ? "+" : "") + nB.d; color: nM.containsMouse ? Theme.on_primary : Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true }
                    MouseArea { id: nM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.setValue(root.val + nB.d) }
                }
            }
        }
    }
}
