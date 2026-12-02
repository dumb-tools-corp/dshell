import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import ".."

WidgetFrame {
    id: root

    widgetId: "git"
    title: "GIT PULSE"
    icon: "󰊢"
    minWidth: 235
    minHeight: 140
    maxWidth: 560
    maxHeight: 420
    compactWidth: 296
    compactHeight: 158
    expandedWidth: 400
    expandedHeight: 300

    readonly property string repoPath: {
        const d = Config.desktopWidgetData && Config.desktopWidgetData["git_repo"];
        return (d && String(d).trim().length > 0) ? String(d) : (Config.homeDir + "/Projects/dsearch");
    }
    onRepoPathChanged: refresh()
    property string branchName: "—"
    property int dirtyCount: 0
    property bool repoValid: true
    property var commits: []

    function refresh() {
        if (!visible || gitProc.running) return;
        const p = Config.expandHome(repoPath);
        gitProc.command = [
            "sh", "-c",
            "cd \"$1\" 2>/dev/null && git rev-parse --is-inside-work-tree >/dev/null 2>&1 || { printf 'NOT_REPO\\n'; exit 0; }; " +
            "git rev-parse --abbrev-ref HEAD 2>/dev/null; " +
            "printf '===\\n'; git status --porcelain 2>/dev/null | wc -l; " +
            "printf '===\\n'; git log -n 5 --format='%h%x1f%s%x1f%cr' 2>/dev/null",
            "_", p
        ];
        gitProc.running = true;
    }

    Process {
        id: gitProc
        stdout: StdioCollector {
            onStreamFinished: {
                const raw = text.trim();
                if (!raw || raw === "NOT_REPO") {
                    root.repoValid = false;
                    root.branchName = "—";
                    root.dirtyCount = 0;
                    root.commits = [];
                    return;
                }
                const sec = text.split("===\n");
                if (sec.length >= 3) {
                    root.repoValid = true;
                    root.branchName = (sec[0] || "—").trim() || "—";
                    root.dirtyCount = parseInt((sec[1] || "0").trim()) || 0;
                    const lines = (sec[2] || "").trim().split("\n").filter(l => l.length > 0);
                    root.commits = lines.map(l => {
                        const p = l.split("\x1f");
                        return { hash: p[0] || "", msg: p[1] || "", when: p[2] || "" };
                    });
                } else {
                    root.repoValid = false;
                    root.branchName = "—";
                    root.dirtyCount = 0;
                    root.commits = [];
                }
            }
        }
    }

    Timer { interval: 20000; running: root.visible && root.isStackTop; repeat: true; onTriggered: root.refresh() }
    Component.onCompleted: refresh()

    headerActions: [
        Rectangle {
            width: 20; height: 20; radius: 3; anchors.verticalCenter: parent.verticalCenter
            color: rM.containsMouse ? Theme.alpha(Theme.primary, 0.2) : "transparent"
            Text { anchors.centerIn: parent; text: "󰑐"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 11 }
            MouseArea { id: rM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.refresh() }
        }
    ]

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 7

        RowLayout {
            Layout.fillWidth: true; spacing: 8
            Text { text: "󰘬 " + root.branchName; color: root.repoValid ? Theme.primary : Theme.outline; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSize; font.bold: true }
            Item { Layout.fillWidth: true }
            Rectangle {
                width: stLbl.implicitWidth + 10; height: 18; radius: 3
                color: !root.repoValid
                    ? Theme.alpha(Theme.error, 0.2)
                    : (root.dirtyCount > 0 ? Theme.alpha(Theme.warning, 0.2) : Theme.alpha(Theme.success, 0.2))
                Text {
                    id: stLbl; anchors.centerIn: parent
                    text: !root.repoValid ? "not a repo" : (root.dirtyCount > 0 ? (root.dirtyCount + " dirty") : "clean")
                    color: !root.repoValid ? Theme.error : (root.dirtyCount > 0 ? Theme.warning : Theme.success)
                    font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true
                }
            }
        }

        Text {
            Layout.fillWidth: true
            text: Config.tildePath(root.repoPath)
            elide: Text.ElideMiddle; color: Theme.outline; font.family: Theme.fontFamily; font.pixelSize: 10
        }

        Rectangle { Layout.fillWidth: true; height: 1; color: Theme.outline_variant }

        Repeater {
            model: root.commits.slice(0, (root.expanded || root.isTall) ? 5 : 2)
            delegate: RowLayout {
                required property var modelData
                Layout.fillWidth: true; spacing: 6
                Text { text: parent.modelData.hash; color: Theme.secondary; font.family: Theme.fontFamily; font.pixelSize: 10 }
                Text { Layout.fillWidth: true; text: parent.modelData.msg; elide: Text.ElideRight; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10 }
                Text { visible: root.isWide; text: parent.modelData.when; color: Theme.outline; font.family: Theme.fontFamily; font.pixelSize: 9 }
            }
        }

        Item { Layout.fillHeight: true }
    }
}
