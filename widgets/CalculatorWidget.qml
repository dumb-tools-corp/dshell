import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

WidgetFrame {
    id: root

    widgetId: "calculator"
    title: "CALCULATOR"
    icon: "󰪚"
    minWidth: 224
    minHeight: 240
    maxWidth: 380
    maxHeight: 420
    compactWidth: 256
    compactHeight: 268
    expandedWidth: 320
    expandedHeight: 350

    property string expr: ""
    property string result: "0"
    property var history: []

    readonly property var keys: [
        "C", "(", ")", "÷",
        "7", "8", "9", "×",
        "4", "5", "6", "-",
        "1", "2", "3", "+",
        "0", ".", "⌫", "="
    ]

    function press(k) {
        if (k === "C") {
            expr = "";
            result = "0";
            return;
        }
        if (k === "⌫") {
            expr = expr.slice(0, -1);
            return;
        }
        if (k === "=") {
            const sanitized = expr.replace(/×/g, "*").replace(/÷/g, "/").replace(/[^0-9+\-*/().%\s]/g, "");
            if (sanitized.trim().length === 0) return;
            try {
                const val = Function("\"use strict\"; return (" + sanitized + ");")();
                if (typeof val === "number" && isFinite(val)) {
                    const formatted = Number(val.toFixed(8)).toString();
                    const h = history.slice();
                    h.unshift(expr + " = " + formatted);
                    history = h.slice(0, 5);
                    result = formatted;
                    expr = formatted;
                } else {
                    result = "Err";
                }
            } catch (e) {
                result = "Err";
            }
            return;
        }
        expr += k;
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 10
        spacing: 6

        Rectangle {
            Layout.fillWidth: true
            height: 44; radius: 4
            color: Theme.alpha(Theme.surface_variant, 0.8)
            border.width: 1; border.color: Theme.outline_variant
            Column {
                anchors.right: parent.right; anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; anchors.margins: 8
                Text {
                    width: parent.width; horizontalAlignment: Text.AlignRight; elide: Text.ElideLeft
                    text: root.expr.length > 0 ? root.expr : "0"
                    color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 16; font.bold: true
                }
                Text {
                    visible: root.result !== root.expr && root.expr.length > 0
                    width: parent.width; horizontalAlignment: Text.AlignRight
                    text: "= " + root.result
                    color: Theme.primary; font.family: Theme.fontFamily; font.pixelSize: 10
                }
            }
        }

        GridLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            columns: 4; columnSpacing: 4; rowSpacing: 4
            Repeater {
                model: root.keys
                delegate: Rectangle {
                    required property string modelData
                    readonly property bool isEq: modelData === "="
                    readonly property bool isOp: ["÷", "×", "-", "+", "C", "⌫"].indexOf(modelData) >= 0
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: 3
                    color: isEq
                        ? (kM.containsMouse ? Theme.primary : Theme.alpha(Theme.primary, 0.85))
                        : (kM.containsMouse ? Theme.surface_variant : Theme.alpha(Theme.surface_variant, isOp ? 0.82 : 0.52))
                    border.width: 1; border.color: isEq ? Theme.primary : Theme.outline_variant

                    Text {
                        anchors.centerIn: parent
                        text: parent.modelData
                        color: parent.isEq ? Theme.on_primary : (parent.isOp ? Theme.primary : Theme.foreground)
                        font.family: Theme.fontFamily; font.pixelSize: 13; font.bold: parent.isEq || parent.isOp
                    }
                    MouseArea {
                        id: kM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: root.press(parent.modelData)
                    }
                }
            }
        }

        Column {
            visible: (root.expanded || root.height > 315) && root.history.length > 0
            Layout.fillWidth: true; spacing: 2
            Repeater {
                model: root.history.slice(0, 3)
                delegate: Text {
                    required property string modelData
                    text: modelData; color: Theme.outline; font.family: Theme.fontFamily; font.pixelSize: 9
                }
            }
        }
    }
}
