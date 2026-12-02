import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import ".."

// Built-in Annotation Editor overlay (extracted from CaptureStudio).
// Supports Arrow, Box, Pen, Highlight, Blur/Redact, Text, Undo, Save & Copy, and Pin.
PanelWindow {
    id: edWin

    property var targetScreen: null
    property string editorPath: ""
    property int editorSeq: 0
    property string annotateScript: Config.configDir + "/scripts/annotate_image.py"

    signal dismissed()
    signal copyRequested(string path)
    signal saved(string path, bool alsoPin)

    screen: targetScreen || (Quickshell.screens.length > 0 ? Quickshell.screens[0] : null)
    anchors { top: true; bottom: true; left: true; right: true }
    color: Qt.rgba(0, 0, 0, 0.78)
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-editor"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    property string activeTool: "arrow" // "arrow" | "rect" | "pen" | "highlight" | "blur" | "text"
    property string activeColor: "#ef4444"
    property int strokeWidth: 4
    property var ops: []
    property var draftOp: null
    property bool textPromptOpen: false
    property real textNormX: 0.5
    property real textNormY: 0.5
    property bool saving: false

    function saveAndFinish(alsoPin) {
        if (edWin.saving) return;
        if (ops.length === 0) {
            edWin.copyRequested(edWin.editorPath);
            edWin.saved(edWin.editorPath, !!alsoPin);
            return;
        }
        const runtimeDir = Quickshell.env("XDG_RUNTIME_DIR") || "/tmp";
        const opsFile = runtimeDir + "/qs_annotate_ops_" + Date.now() + "_" + Math.floor(Math.random() * 100000) + ".json";
        edWin.saving = true;
        annSaveProc.alsoPin = !!alsoPin;
        annSaveProc.command = [
            "python3", "-c",
            "import os, sys, subprocess\n" +
            "ops_path = sys.argv[1]\n" +
            "try:\n" +
            "    with open(ops_path, 'w', encoding='utf-8') as f:\n" +
            "        f.write(sys.argv[2])\n" +
            "    subprocess.run(['python3', sys.argv[3], 'annotate', '--src', sys.argv[4], '--out', sys.argv[4], '--ops-json', ops_path, '--copy'], check=True)\n" +
            "    print('OK')\n" +
            "finally:\n" +
            "    try:\n" +
            "        os.unlink(ops_path)\n" +
            "    except OSError:\n" +
            "        pass\n",
            opsFile, JSON.stringify(edWin.ops), edWin.annotateScript, edWin.editorPath
        ];
        annSaveProc.running = true;
    }

    Process {
        id: annSaveProc
        property bool alsoPin: false
        stdout: StdioCollector {
            onStreamFinished: {
                edWin.saving = false;
                if (String(text || "").indexOf("OK") !== -1) {
                    edWin.saved(edWin.editorPath, annSaveProc.alsoPin);
                } else {
                    Notify.status("Annotation save failed");
                }
            }
        }
        onExited: edWin.saving = false
    }

    FocusScope {
        id: edFocus
        anchors.fill: parent
        focus: true
        Component.onCompleted: Qt.callLater(() => forceActiveFocus())

        Keys.onPressed: (ev) => {
            if (edWin.textPromptOpen) return;
            if (ev.key === Qt.Key_Escape) { edWin.dismissed(); ev.accepted = true; }
            else if ((ev.modifiers & Qt.ControlModifier) && ev.key === Qt.Key_Z) {
                if (edWin.ops.length > 0) {
                    edWin.ops = edWin.ops.slice(0, edWin.ops.length - 1);
                    edCanvas.requestPaint();
                }
                ev.accepted = true;
            } else if ((ev.modifiers & Qt.ControlModifier) && ev.key === Qt.Key_S) {
                edWin.saveAndFinish(false);
                ev.accepted = true;
            }
        }

        // Top editor toolbar
        Rectangle {
            id: edToolbar
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            anchors.topMargin: 16
            width: edBarRow.implicitWidth + 24
            height: 40
            radius: Config.cornerRadius
            color: Theme.alpha(Theme.surface, 0.96)
            border.width: 1; border.color: Theme.outline_variant
            z: 20

            RowLayout {
                id: edBarRow
                anchors.centerIn: parent
                spacing: 6

                Repeater {
                    model: [
                        { id: "arrow",     glyph: "󰁜", label: "Arrow" },
                        { id: "rect",      glyph: "󰄮", label: "Box" },
                        { id: "pen",       glyph: "󰏫", label: "Pen" },
                        { id: "highlight", glyph: "󰸱", label: "Mark" },
                        { id: "blur",      glyph: "󰂵", label: "Blur" },
                        { id: "text",      glyph: "󰊄", label: "Text" }
                    ]
                    delegate: Rectangle {
                        id: tBtn
                        required property var modelData
                        readonly property bool sel: edWin.activeTool === modelData.id
                        implicitWidth: tRow.implicitWidth + 12
                        height: 26; radius: Config.cornerRadius
                        color: sel ? Theme.primary : (tM.containsMouse ? Theme.surface_variant : "transparent")
                        Row {
                            id: tRow; anchors.centerIn: parent; spacing: 4
                            Text { text: tBtn.modelData.glyph; font.family: Theme.fontFamily; font.pixelSize: 11; color: tBtn.sel ? Theme.on_primary : Theme.foreground }
                            Text { text: tBtn.modelData.label; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: tBtn.sel; color: tBtn.sel ? Theme.on_primary : Theme.foreground }
                        }
                        MouseArea { id: tM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: edWin.activeTool = tBtn.modelData.id }
                    }
                }

                Rectangle { width: 1; height: 20; color: Theme.outline_variant }

                Repeater {
                    model: ["#ef4444", "#f59e0b", "#22c55e", "#3b82f6", "#ffffff", "#111111"]
                    delegate: Rectangle {
                        required property string modelData
                        width: 18; height: 18; radius: Config.cornerRadius
                        color: modelData
                        border.width: edWin.activeColor === modelData ? 2 : 1
                        border.color: edWin.activeColor === modelData ? Theme.primary : Theme.outline
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: edWin.activeColor = modelData }
                    }
                }

                Rectangle { width: 1; height: 20; color: Theme.outline_variant }

                // Stroke width quick presets (S / M / L)
                Repeater {
                    model: [
                        { label: "S", val: 2 },
                        { label: "M", val: 4 },
                        { label: "L", val: 8 }
                    ]
                    delegate: Rectangle {
                        id: swBtn
                        required property var modelData
                        readonly property bool sel: edWin.strokeWidth === modelData.val
                        width: 22; height: 24; radius: Config.cornerRadius
                        color: sel ? Theme.primary : (swM.containsMouse ? Theme.surface_variant : "transparent")
                        border.width: 1
                        border.color: sel ? Theme.primary : Theme.outline_variant
                        Text {
                            anchors.centerIn: parent
                            text: swBtn.modelData.label
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.bold: true
                            color: swBtn.sel ? Theme.on_primary : Theme.foreground
                        }
                        MouseArea {
                            id: swM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: edWin.strokeWidth = swBtn.modelData.val
                        }
                    }
                }

                Rectangle { width: 1; height: 20; color: Theme.outline_variant }

                Rectangle {
                    width: 28; height: 26; radius: Config.cornerRadius
                    color: uM.containsMouse ? Theme.surface_variant : "transparent"
                    Text { anchors.centerIn: parent; text: "󰕌"; font.family: Theme.fontFamily; font.pixelSize: 12; color: edWin.ops.length > 0 ? Theme.foreground : Theme.outline }
                    MouseArea {
                        id: uM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (edWin.ops.length > 0) {
                                edWin.ops = edWin.ops.slice(0, edWin.ops.length - 1);
                                edCanvas.requestPaint();
                            }
                        }
                    }
                }

                Rectangle {
                    implicitWidth: 96; height: 26; radius: Config.cornerRadius
                    opacity: edWin.saving ? 0.65 : 1.0
                    color: Theme.primary
                    Text {
                        anchors.centerIn: parent
                        text: edWin.saving ? "Saving…" : "󰄬 Save & Copy"
                        font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true; color: Theme.on_primary
                    }
                    MouseArea {
                        anchors.fill: parent; enabled: !edWin.saving; cursorShape: Qt.PointingHandCursor
                        onClicked: edWin.saveAndFinish(false)
                    }
                }

                Rectangle {
                    implicitWidth: 56; height: 26; radius: Config.cornerRadius
                    opacity: edWin.saving ? 0.65 : 1.0
                    color: spM.containsMouse ? Theme.surface_variant : Theme.alpha(Theme.surface_variant, 0.7)
                    border.width: 1; border.color: Theme.outline_variant
                    Text { anchors.centerIn: parent; text: "󰐃 Pin"; font.family: Theme.fontFamily; font.pixelSize: 10; color: Theme.foreground }
                    MouseArea {
                        id: spM; anchors.fill: parent; enabled: !edWin.saving; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: edWin.saveAndFinish(true)
                    }
                }

                Rectangle {
                    width: 26; height: 26; radius: Config.cornerRadius
                    color: xM.containsMouse ? Theme.alpha(Theme.error, 0.22) : "transparent"
                    Text { anchors.centerIn: parent; text: "󰅖"; font.family: Theme.fontFamily; font.pixelSize: 12; color: Theme.on_surface_variant }
                    MouseArea { id: xM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: edWin.dismissed() }
                }
            }
        }

        // Centered Image + Annotation Canvas
        Item {
            id: stageBox
            anchors.centerIn: parent
            anchors.verticalCenterOffset: 18
            readonly property real maxW: edWin.width - 96
            readonly property real maxH: edWin.height - 130
            readonly property real imgScale: (edImg.implicitWidth > 0 && edImg.implicitHeight > 0)
                ? Math.min(1.0, maxW / edImg.implicitWidth, maxH / edImg.implicitHeight)
                : 1.0
            width: Math.max(200, Math.round(edImg.implicitWidth * imgScale))
            height: Math.max(150, Math.round(edImg.implicitHeight * imgScale))

            Image {
                id: edImg
                anchors.fill: parent
                source: edWin.editorPath ? ("file://" + edWin.editorPath + "?s=" + edWin.editorSeq) : ""
                cache: false
                fillMode: Image.Stretch
                smooth: true
            }

            Canvas {
                id: edCanvas
                anchors.fill: parent

                function drawOp(ctx, op, w, h) {
                    if (!op) return;
                    ctx.save();
                    const sw = op.width || 4;
                    if (op.tool === "blur") {
                        const lx = Math.min(op.x1, op.x2) * w;
                        const ty = Math.min(op.y1, op.y2) * h;
                        const rw = Math.abs(op.x2 - op.x1) * w;
                        const rh = Math.abs(op.y2 - op.y1) * h;
                        ctx.fillStyle = "rgba(18, 18, 22, 0.72)";
                        ctx.fillRect(lx, ty, rw, rh);
                        ctx.strokeStyle = "rgba(255, 255, 255, 0.55)";
                        ctx.lineWidth = 1.5;
                        ctx.strokeRect(lx, ty, rw, rh);
                    } else if (op.tool === "rect") {
                        ctx.strokeStyle = op.color;
                        ctx.lineWidth = sw;
                        ctx.strokeRect(
                            Math.min(op.x1, op.x2) * w,
                            Math.min(op.y1, op.y2) * h,
                            Math.abs(op.x2 - op.x1) * w,
                            Math.abs(op.y2 - op.y1) * h
                        );
                    } else if (op.tool === "arrow") {
                        const x1 = op.x1 * w, y1 = op.y1 * h, x2 = op.x2 * w, y2 = op.y2 * h;
                        ctx.strokeStyle = op.color;
                        ctx.fillStyle = op.color;
                        ctx.lineWidth = sw;
                        ctx.lineCap = "round";
                        ctx.beginPath();
                        ctx.moveTo(x1, y1);
                        ctx.lineTo(x2, y2);
                        ctx.stroke();
                        const ang = Math.atan2(y2 - y1, x2 - x1);
                        const head = Math.max(12, sw * 3.8);
                        ctx.beginPath();
                        ctx.moveTo(x2, y2);
                        ctx.lineTo(x2 + head * Math.cos(ang + Math.PI * 0.82), y2 + head * Math.sin(ang + Math.PI * 0.82));
                        ctx.lineTo(x2 + head * Math.cos(ang - Math.PI * 0.82), y2 + head * Math.sin(ang - Math.PI * 0.82));
                        ctx.closePath();
                        ctx.fill();
                    } else if (op.tool === "pen" || op.tool === "highlight") {
                        const pts = op.points || [];
                        if (pts.length >= 2) {
                            ctx.strokeStyle = op.color;
                            ctx.globalAlpha = op.tool === "highlight" ? 0.38 : 1.0;
                            ctx.lineWidth = op.tool === "highlight" ? sw * 4 : sw;
                            ctx.lineCap = "round";
                            ctx.lineJoin = "round";
                            ctx.beginPath();
                            ctx.moveTo(pts[0][0] * w, pts[0][1] * h);
                            for (let i = 1; i < pts.length; i++) ctx.lineTo(pts[i][0] * w, pts[i][1] * h);
                            ctx.stroke();
                        }
                    } else if (op.tool === "text") {
                        const fsz = Math.max(14, sw * 4.5);
                        ctx.font = "bold " + fsz + "px \"" + Theme.fontFamily + "\"";
                        ctx.fillStyle = "rgba(0,0,0,0.75)";
                        ctx.fillText(op.text || "", op.x1 * w + 1.5, op.y1 * h + fsz + 1.5);
                        ctx.fillStyle = op.color;
                        ctx.fillText(op.text || "", op.x1 * w, op.y1 * h + fsz);
                    }
                    ctx.restore();
                }

                onPaint: {
                    const ctx = getContext("2d");
                    ctx.clearRect(0, 0, width, height);
                    for (let i = 0; i < edWin.ops.length; i++) drawOp(ctx, edWin.ops[i], width, height);
                    if (edWin.draftOp) drawOp(ctx, edWin.draftOp, width, height);
                }
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.CrossCursor
                onPressed: (m) => {
                    const nx = Math.max(0, Math.min(1, m.x / width));
                    const ny = Math.max(0, Math.min(1, m.y / height));
                    if (edWin.activeTool === "text") {
                        edWin.textNormX = nx;
                        edWin.textNormY = ny;
                        edWin.textPromptOpen = true;
                        textInputBox.text = "";
                        Qt.callLater(() => textInputBox.forceActiveFocus());
                        return;
                    }
                    if (edWin.activeTool === "pen" || edWin.activeTool === "highlight") {
                        edWin.draftOp = {
                            tool: edWin.activeTool,
                            color: edWin.activeColor,
                            width: edWin.strokeWidth,
                            points: [[nx, ny]]
                        };
                    } else {
                        edWin.draftOp = {
                            tool: edWin.activeTool,
                            color: edWin.activeColor,
                            width: edWin.strokeWidth,
                            x1: nx, y1: ny, x2: nx, y2: ny
                        };
                    }
                    edCanvas.requestPaint();
                }
                onPositionChanged: (m) => {
                    if (!pressed || !edWin.draftOp) return;
                    const nx = Math.max(0, Math.min(1, m.x / width));
                    const ny = Math.max(0, Math.min(1, m.y / height));
                    if (edWin.draftOp.points) {
                        edWin.draftOp.points.push([nx, ny]);
                    } else {
                        edWin.draftOp.x2 = nx;
                        edWin.draftOp.y2 = ny;
                    }
                    edCanvas.requestPaint();
                }
                onReleased: {
                    if (!edWin.draftOp) return;
                    const next = edWin.ops.slice();
                    next.push(edWin.draftOp);
                    edWin.ops = next;
                    edWin.draftOp = null;
                    edCanvas.requestPaint();
                }
            }

            Rectangle {
                visible: edWin.textPromptOpen
                x: Math.max(8, Math.min(parent.width - width - 8, edWin.textNormX * parent.width))
                y: Math.max(8, Math.min(parent.height - height - 8, edWin.textNormY * parent.height))
                width: 220; height: 32; radius: Config.cornerRadius
                color: Theme.surface
                border.width: 1; border.color: Theme.primary
                z: 30

                TextInput {
                    id: textInputBox
                    anchors.fill: parent
                    anchors.margins: 6
                    color: Theme.foreground
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    onAccepted: {
                        const t = text.trim();
                        if (t.length > 0) {
                            const next = edWin.ops.slice();
                            next.push({
                                tool: "text",
                                color: edWin.activeColor,
                                width: edWin.strokeWidth,
                                x1: edWin.textNormX,
                                y1: edWin.textNormY,
                                text: t
                            });
                            edWin.ops = next;
                            edCanvas.requestPaint();
                        }
                        edWin.textPromptOpen = false;
                        Qt.callLater(() => edFocus.forceActiveFocus());
                    }
                    Keys.onEscapePressed: {
                        edWin.textPromptOpen = false;
                        Qt.callLater(() => edFocus.forceActiveFocus());
                    }
                }
            }
        }
    }
}
