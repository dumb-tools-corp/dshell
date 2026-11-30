import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

WidgetFrame {
    id: root
    widgetId: "morse"
    title: "MORSE SIGNAL"
    icon: "󰐻"
    minWidth: 230; minHeight: 150; maxWidth: 460; maxHeight: 300
    compactWidth: 284; compactHeight: 174; expandedWidth: 372; expandedHeight: 248

    readonly property var table: ({
        A:".-", B:"-...", C:"-.-.", D:"-..", E:".", F:"..-.", G:"--.", H:"....", I:"..", J:".---",
        K:"-.-", L:".-..", M:"--", N:"-.", O:"---", P:".--.", Q:"--.-", R:".-.", S:"...", T:"-",
        U:"..-", V:"...-", W:".--", X:"-..-", Y:"-.--", Z:"--..",
        "0":"-----", "1":".----", "2":"..---", "3":"...--", "4":"....-", "5":".....",
        "6":"-....", "7":"--...", "8":"---..", "9":"----."
    })

    property string srcText: "SOS"
    property bool flashing: false
    property bool lampOn: false
    property var seq: []
    property int seqIdx: 0

    wantsKeyboardFocus: mIn.activeFocus || mHover.hovered
    function releaseFocus() { mIn.focus = false; }

    readonly property string morseOut: {
        const up = srcText.toUpperCase();
        const parts = [];
        for (let i = 0; i < up.length; i++) {
            const ch = up[i];
            if (ch === " ") parts.push("/");
            else if (table[ch]) parts.push(table[ch]);
        }
        return parts.join(" ");
    }

    function startFlash() {
        const out = [];
        const m = morseOut;
        for (let i = 0; i < m.length; i++) {
            if (m[i] === ".") { out.push(1); out.push(0); }
            else if (m[i] === "-") { out.push(1); out.push(1); out.push(1); out.push(0); }
            else if (m[i] === " ") { out.push(0); out.push(0); }
            else if (m[i] === "/") { out.push(0); out.push(0); out.push(0); }
        }
        if (out.length === 0) return;
        seq = out;
        seqIdx = 0;
        flashing = true;
    }

    Timer {
        interval: 140
        running: root.visible && root.flashing
        repeat: true
        onTriggered: {
            if (root.seqIdx >= root.seq.length) {
                root.flashing = false;
                root.lampOn = false;
                return;
            }
            root.lampOn = (root.seq[root.seqIdx] === 1);
            root.seqIdx++;
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        RowLayout {
            Layout.fillWidth: true; spacing: 8
            Rectangle {
                Layout.fillWidth: true; height: 28; radius: 4
                color: Theme.alpha(Theme.surface_variant, 0.75)
                border.width: 1; border.color: mIn.activeFocus ? Theme.primary : Theme.outline_variant
                HoverHandler { id: mHover }
                TextInput {
                    id: mIn
                    anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8
                    verticalAlignment: Text.AlignVCenter
                    text: root.srcText
                    color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 11
                    selectByMouse: true; clip: true
                    onTextChanged: root.srcText = text
                    Keys.onEscapePressed: mIn.focus = false
                }
            }
            Rectangle {
                width: 28; height: 28; radius: 14
                color: root.lampOn ? Theme.primary : Theme.surface_variant
                border.width: 2; border.color: root.lampOn ? Theme.foreground : Theme.outline_variant
            }
        }

        Rectangle {
            Layout.fillWidth: true; Layout.fillHeight: true; radius: 4
            color: Theme.alpha(Theme.surface_variant, 0.55)
            border.width: 1; border.color: Theme.outline_variant
            Text {
                anchors.fill: parent; anchors.margins: 8
                text: root.morseOut || "…"
                wrapMode: Text.Wrap
                color: Theme.primary; font.family: Theme.fontFamily; font.pixelSize: 13; font.bold: true
            }
        }

        RowLayout {
            Layout.fillWidth: true; spacing: 6
            Rectangle {
                Layout.fillWidth: true; height: 24; radius: 4
                color: root.flashing ? Theme.alpha(Theme.error, 0.22) : Theme.alpha(Theme.primary, 0.22)
                border.width: 1; border.color: root.flashing ? Theme.error : Theme.primary
                Text { anchors.centerIn: parent; text: root.flashing ? "Stop Lamp" : "Flash Signal"; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { if (root.flashing) { root.flashing = false; root.lampOn = false; } else root.startFlash(); } }
            }
            Rectangle {
                width: 66; height: 24; radius: 4; color: cpM.containsMouse ? Theme.surface_variant : "transparent"; border.width: 1; border.color: Theme.outline_variant
                Text { anchors.centerIn: parent; text: "Copy"; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10 }
                MouseArea { id: cpM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { Quickshell.execDetached(["wl-copy", root.morseOut]); Notify.status("Morse copied"); } }
            }
        }
    }
}
