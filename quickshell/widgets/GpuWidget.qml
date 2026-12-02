import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import ".."

WidgetFrame {
    id: root

    widgetId: "gpu"
    title: "GPU & THERMALS"
    icon: "󰢮"
    minWidth: 230
    minHeight: 136
    maxWidth: 500
    maxHeight: 380
    compactWidth: 276
    compactHeight: 152
    expandedWidth: 360
    expandedHeight: 272

    property var sensors: []
    property string gpuSummary: "Reading…"

    readonly property string readCmd:
        "python3 -c \"import glob, json, os\n" +
        "out = []\n" +
        "for hw in sorted(glob.glob('/sys/class/hwmon/hwmon*')):\n" +
        "  name = open(hw + '/name').read().strip() if os.path.exists(hw + '/name') else os.path.basename(hw)\n" +
        "  for tf in sorted(glob.glob(hw + '/temp*_input'))[:2]:\n" +
        "    try:\n" +
        "      v = int(open(tf).read().strip()) / 1000.0\n" +
        "      if 0 < v < 130:\n" +
        "        lf = tf.replace('_input', '_label')\n" +
        "        lbl = open(lf).read().strip() if os.path.exists(lf) else name\n" +
        "        out.append({'label': lbl[:18], 'val': round(v, 1), 'unit': '°C', 'pct': min(100, v)})\n" +
        "    except Exception: pass\n" +
        "gpu = ''\n" +
        "for p in glob.glob('/sys/class/drm/card*/device/gpu_busy_percent'):\n" +
        "  try: gpu = 'GPU ' + open(p).read().strip() + '%'; break\n" +
        "  except Exception: pass\n" +
        "if not gpu:\n" +
        "  for p in glob.glob('/sys/class/drm/card*/gt_cur_freq_mhz'):\n" +
        "    try: gpu = 'iGPU ' + open(p).read().strip() + ' MHz'; break\n" +
        "    except Exception: pass\n" +
        "print(json.dumps({'gpu': gpu or 'Thermal Monitor', 'sensors': out[:6]}))\""

    Process {
        id: sensorProc
        command: ["sh", "-c", root.readCmd]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(text);
                    root.gpuSummary = String(d.gpu || "Thermal Monitor");
                    root.sensors = Array.isArray(d.sensors) ? d.sensors : [];
                } catch (e) {}
            }
        }
    }

    Timer {
        interval: 3500
        running: root.visible && root.isStackTop
        repeat: true
        onTriggered: if (!sensorProc.running) sensorProc.running = true
    }
    Component.onCompleted: sensorProc.running = true

    headerActions: [
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: root.gpuSummary
            color: Theme.primary; font.family: Theme.fontFamily; font.pixelSize: 9; rightPadding: 4
        }
    ]

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 7

        Repeater {
            model: root.sensors.slice(0, (root.expanded || root.isTall) ? 6 : 3)
            delegate: ColumnLayout {
                required property var modelData
                Layout.fillWidth: true; spacing: 2
                RowLayout {
                    Layout.fillWidth: true
                    Text { Layout.fillWidth: true; text: String(parent.parent.modelData.label); elide: Text.ElideRight; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall }
                    Text {
                        text: parent.parent.modelData.val + parent.parent.modelData.unit
                        color: parent.parent.modelData.val >= 80 ? Theme.error : (parent.parent.modelData.val >= 65 ? Theme.warning : Theme.success)
                        font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true
                    }
                }
                Rectangle {
                    Layout.fillWidth: true; height: 4; radius: 2; color: Theme.surface_variant
                    Rectangle {
                        width: parent.width * Math.min(1, parent.parent.modelData.pct / 100.0)
                        height: parent.height; radius: 2
                        color: parent.parent.modelData.val >= 80 ? Theme.error : (parent.parent.modelData.val >= 65 ? Theme.warning : Theme.primary)
                    }
                }
            }
        }
        Item { Layout.fillHeight: true }
    }
}
