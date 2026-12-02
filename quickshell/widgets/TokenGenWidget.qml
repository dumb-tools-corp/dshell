import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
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
    property bool _pendingGen: false

    Process {
        id: tokenProc
        stdout: StdioCollector {
            onStreamFinished: {
                const s = String(text || "");
                if (s.length > 0) root.value = s;
                if (root._pendingGen) {
                    root._pendingGen = false;
                    root.generate(root.currentMode);
                }
            }
        }
    }

    Process {
        id: copySecretProc
        command: ["sh", "-c", "printf '%s' \"$QS_SECRET\" | wl-copy"]
    }

    function generate(mode) {
        currentMode = mode;
        if (tokenProc.running) {
            root._pendingGen = true;
            return;
        }
        tokenProc.command = [
            "python3", "-c",
            "import secrets, sys, time, uuid\n" +
            "mode = sys.argv[1]\n" +
            "n = max(8, min(64, int(sys.argv[2])))\n" +
            "if mode == 'UUID':\n" +
            "    print(str(uuid.uuid4()), end='')\n" +
            "elif mode == 'HEX':\n" +
            "    print(secrets.token_hex((n + 1) // 2)[:n], end='')\n" +
            "elif mode == 'B64':\n" +
            "    alpha = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_'\n" +
            "    print(''.join(secrets.choice(alpha) for _ in range(n)), end='')\n" +
            "else:\n" +
            "    alpha = '0123456789ABCDEFGHJKMNPQRSTVWXYZ'\n" +
            "    ts = int(time.time() * 1000)\n" +
            "    t_chars = []\n" +
            "    for _ in range(10):\n" +
            "        t_chars.append(alpha[ts & 31])\n" +
            "        ts >>= 5\n" +
            "    r_chars = [secrets.choice(alpha) for _ in range(16)]\n" +
            "    print(''.join(reversed(t_chars)) + ''.join(r_chars), end='')\n",
            String(mode || "UUID"), String(root.tokLen)
        ];
        tokenProc.running = true;
    }

    function copyVal() {
        if (!value) return;
        if (copySecretProc.running) copySecretProc.running = false;
        copySecretProc.environment = ({ QS_SECRET: value });
        copySecretProc.running = true;
        Notify.status(currentMode + " copied to clipboard");
    }

    onTokLenChanged: generate(currentMode)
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
