import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

WidgetFrame {
    id: root
    widgetId: "passgen"
    title: "PASSWORD FORGE"
    icon: "󰌆"
    minWidth: 235; minHeight: 142; maxWidth: 460; maxHeight: 280
    compactWidth: 288; compactHeight: 166; expandedWidth: 368; expandedHeight: 236

    readonly property var cfg: {
        const d = Config.desktopWidgetData && Config.desktopWidgetData["passgen_cfg"];
        return (d && typeof d === "object") ? d : ({ length: 18, symbols: true });
    }
    readonly property int pwLen: Math.max(8, Math.min(48, parseInt(cfg.length) || 18))
    readonly property bool useSymbols: cfg.symbols !== false

    property string pw: ""

    function forge() {
        const chars = "ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789" + (useSymbols ? "!@#$%^&*-_=+?" : "");
        let out = "";
        for (let i = 0; i < pwLen; i++) out += chars[Math.floor(Math.random() * chars.length)];
        pw = out;
    }

    onPwLenChanged: forge()
    onUseSymbolsChanged: forge()
    Component.onCompleted: forge()

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: 4
            color: Theme.alpha(Theme.surface_variant, 0.72)
            border.width: 1; border.color: Theme.outline_variant
            Text {
                anchors.fill: parent; anchors.margins: 8
                verticalAlignment: Text.AlignVCenter; horizontalAlignment: Text.AlignHCenter
                text: root.pw; wrapMode: Text.WrapAnywhere
                color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 12; font.bold: true
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Text { text: root.pwLen + " chars · " + (root.useSymbols ? "Strong+" : "Alphanum"); color: Theme.success; font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true }
            Item { Layout.fillWidth: true }
            Rectangle {
                width: 72; height: 24; radius: 4; color: fM.containsMouse ? Theme.surface_variant : "transparent"; border.width: 1; border.color: Theme.outline_variant
                Text { anchors.centerIn: parent; text: "󰑐 New"; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10 }
                MouseArea { id: fM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.forge() }
            }
            Rectangle {
                width: 68; height: 24; radius: 4; color: cM.containsMouse ? Theme.primary : Theme.alpha(Theme.primary, 0.2); border.width: 1; border.color: Theme.primary
                Text { anchors.centerIn: parent; text: "󰆏 Copy"; color: cM.containsMouse ? Theme.on_primary : Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true }
                MouseArea {
                    id: cM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: { Quickshell.execDetached(["wl-copy", root.pw]); Notify.status("Password copied"); }
                }
            }
        }
    }
}
