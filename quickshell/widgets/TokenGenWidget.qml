import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

WidgetFrame {
    id: root
    widgetId: "tokengen"
    title: "UUID & TOKENS"
    icon: "󰌋"
    minWidth: 235; minHeight: 146; maxWidth: 460; maxHeight: 300
    compactWidth: 292; compactHeight: 168; expandedWidth: 380; expandedHeight: 244

    readonly property int tokLen: {
        const d = Config.desktopWidgetData && Config.desktopWidgetData["tokengen_cfg"];
        return Math.max(8, Math.min(64, parseInt(d && d.length) || 24));
    }

    property string currentMode: "UUID"
    property string value: ""

    function randHex(n) {
        const h = "0123456789abcdef";
        let s = "";
        for (let i = 0; i < n; i++) s += h[Math.floor(Math.random() * 16)];
        return s;
    }

    function generate(mode) {
        currentMode = mode;
        if (mode === "UUID") {
            const r = randHex(32);
            const v4 = ((parseInt(r[16], 16) & 0x3) | 0x8).toString(16);
            value = r.slice(0, 8) + "-" + r.slice(8, 12) + "-4" + r.slice(13, 16) + "-" + v4 + r.slice(17, 20) + "-" + r.slice(20, 32);
        } else if (mode === "HEX") {
            value = randHex(root.tokLen);
        } else if (mode === "B64") {
            const c = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_";
            let s = "";
            for (let i = 0; i < root.tokLen; i++) s += c[Math.floor(Math.random() * c.length)];
            value = s;
        } else {
            const c = "0123456789ABCDEFGHJKMNPQRSTVWXYZ";
            let s = "";
            for (let i = 0; i < Math.min(26, root.tokLen); i++) s += c[Math.floor(Math.random() * c.length)];
            value = s;
        }
    }

    function copyVal() {
        if (!value) return;
        Quickshell.execDetached(["wl-copy", value]);
        Notify.status(currentMode + " copied to clipboard");
    }

    Component.onCompleted: generate("UUID")

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            spacing: 5
            Repeater {
                model: ["UUID", "HEX", "B64", "ULID"]
                delegate: Rectangle {
                    id: mBtn
                    required property string modelData
                    readonly property bool sel: root.currentMode === modelData
                    Layout.fillWidth: true; height: 24; radius: 4
                    color: sel ? Theme.primary : Theme.alpha(Theme.surface_variant, 0.7)
                    border.width: 1; border.color: sel ? Theme.primary : Theme.outline_variant
                    Text { anchors.centerIn: parent; text: mBtn.modelData; color: mBtn.sel ? Theme.on_primary : Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: mBtn.sel }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.generate(mBtn.modelData) }
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: 4
            color: Theme.alpha(Theme.surface_variant, 0.72)
            border.width: 1; border.color: Theme.outline_variant

            Text {
                anchors.fill: parent; anchors.margins: 8
                verticalAlignment: Text.AlignVCenter
                horizontalAlignment: Text.AlignHCenter
                text: root.value
                wrapMode: Text.WrapAnywhere
                color: Theme.primary
                font.family: Theme.fontFamily; font.pixelSize: 11; font.bold: true
            }
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.copyVal() }
        }

        RowLayout {
            Layout.fillWidth: true; spacing: 6
            Rectangle {
                Layout.fillWidth: true; height: 26; radius: 4
                color: rgM.containsMouse ? Theme.surface_variant : "transparent"; border.width: 1; border.color: Theme.outline_variant
                Text { anchors.centerIn: parent; text: "󰑐 Regenerate"; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10 }
                MouseArea { id: rgM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.generate(root.currentMode) }
            }
            Rectangle {
                Layout.fillWidth: true; height: 26; radius: 4
                color: cpM.containsMouse ? Theme.primary : Theme.alpha(Theme.primary, 0.2); border.width: 1; border.color: Theme.primary
                Text { anchors.centerIn: parent; text: "󰆏 Copy"; color: cpM.containsMouse ? Theme.on_primary : Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true }
                MouseArea { id: cpM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.copyVal() }
            }
        }
    }
}
