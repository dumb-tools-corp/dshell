import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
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
    readonly property real entropyBits: pwLen * Math.log2(useSymbols ? 70 : 57)
    readonly property real strengthRatio: Math.max(0.15, Math.min(1.0, entropyBits / 128.0))
    readonly property string strengthLabel: entropyBits >= 100 ? "Very Strong" : (entropyBits >= 72 ? "Strong" : (entropyBits >= 52 ? "Fair" : "Weak"))
    readonly property color strengthColor: entropyBits >= 100 ? Theme.success : (entropyBits >= 72 ? Theme.primary : (entropyBits >= 52 ? Theme.warning : Theme.error))

    property string pw: ""
    property bool _pendingForge: false

    Process {
        id: forgeProc
        stdout: StdioCollector {
            onStreamFinished: {
                const s = String(text || "");
                if (s.length > 0) root.pw = s;
                if (root._pendingForge) {
                    root._pendingForge = false;
                    root.forge();
                }
            }
        }
    }

    Process {
        id: copySecretProc
        command: ["sh", "-c", "printf '%s' \"$QS_SECRET\" | wl-copy"]
    }

    function forge() {
        if (forgeProc.running) {
            root._pendingForge = true;
            return;
        }
        const chars = "ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789" + (useSymbols ? "!@#$%^&*-_=+?" : "");
        forgeProc.command = [
            "python3", "-c",
            "import secrets, sys; alpha = sys.argv[1]; n = int(sys.argv[2]); print(''.join(secrets.choice(alpha) for _ in range(n)), end='')",
            chars, String(pwLen)
        ];
        forgeProc.running = true;
    }

    function copyPassword() {
        if (!root.pw) return;
        if (copySecretProc.running) copySecretProc.running = false;
        copySecretProc.environment = ({ QS_SECRET: root.pw });
        copySecretProc.running = true;
        Notify.status("Password copied");
    }

    onPwLenChanged: forge()
    onUseSymbolsChanged: forge()
    Component.onCompleted: forge()

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 7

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

        // Real entropy strength meter bar
        Rectangle {
            Layout.fillWidth: true; height: 4; radius: 2
            color: Theme.surface_variant
            Rectangle {
                width: parent.width * root.strengthRatio
                height: parent.height; radius: 2
                color: root.strengthColor
                Behavior on width { NumberAnimation { duration: 180 } }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            Text {
                Layout.fillWidth: true
                elide: Text.ElideRight
                text: root.pwLen + "ch · " + root.strengthLabel + " (" + Math.round(root.entropyBits) + "b)"
                color: root.strengthColor; font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true
            }
            Rectangle {
                width: 64; height: 24; radius: 4; color: fM.containsMouse ? Theme.surface_variant : "transparent"; border.width: 1; border.color: Theme.outline_variant
                Text { anchors.centerIn: parent; text: "󰑐 New"; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10 }
                MouseArea { id: fM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.forge() }
            }
            Rectangle {
                width: 64; height: 24; radius: 4; color: cM.containsMouse ? Theme.primary : Theme.alpha(Theme.primary, 0.2); border.width: 1; border.color: Theme.primary
                Text { anchors.centerIn: parent; text: "󰆏 Copy"; color: cM.containsMouse ? Theme.on_primary : Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true }
                MouseArea {
                    id: cM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: root.copyPassword()
                }
            }
        }
    }
}
