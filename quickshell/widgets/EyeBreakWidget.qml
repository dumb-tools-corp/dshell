import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

WidgetFrame {
    id: root
    widgetId: "eyebreak"
    title: "20-20-20 EYE CARE"
    icon: "󰈈"
    minWidth: 220; minHeight: 140; maxWidth: 420; maxHeight: 300
    compactWidth: 268; compactHeight: 162; expandedWidth: 344; expandedHeight: 232

    readonly property int intervalSecs: {
        const d = Config.desktopWidgetData && Config.desktopWidgetData["eyebreak_cfg"];
        return Math.max(5, parseInt(d && d.intervalMin) || 20) * 60;
    }

    property bool active: false
    property bool inBreak: false
    property int secsLeft: intervalSecs
    property int breaksDone: 0
    property double endTimeMs: 0
    property bool _restored: false

    function todayStr() { return Qt.formatDate(new Date(), "yyyy-MM-dd"); }

    function persistState(immediate) {
        if (!root._restored) return;
        RuntimeState.set("eyebreak", {
            day: todayStr(),
            active: root.active,
            inBreak: root.inBreak,
            secsLeft: root.secsLeft,
            breaksDone: root.breaksDone,
            endTimeMs: root.active ? root.endTimeMs : 0
        }, !!immediate);
    }

    function restoreState() {
        if (!RuntimeState.isLoaded || root._restored) return;
        const saved = RuntimeState.get("eyebreak", null);
        if (saved && typeof saved === "object") {
            const sameDay = String(saved.day || "") === todayStr();
            root.breaksDone = sameDay ? Math.max(0, Number(saved.breaksDone) || 0) : 0;
            root.inBreak = !!saved.inBreak;
            if (saved.active && Number(saved.endTimeMs) > 0) {
                const left = Math.ceil((Number(saved.endTimeMs) - Date.now()) / 1000);
                if (left > 0) {
                    root.secsLeft = left;
                    root.endTimeMs = Number(saved.endTimeMs);
                    root.active = true;
                } else {
                    root.inBreak = false;
                    root.secsLeft = root.intervalSecs;
                    root.endTimeMs = 0;
                    root.active = false;
                }
            } else {
                root.secsLeft = Math.max(1, Number(saved.secsLeft) || root.intervalSecs);
                root.active = false;
            }
        }
        root._restored = true;
    }

    function toggleGuard() {
        if (active) {
            active = false;
            endTimeMs = 0;
        } else {
            endTimeMs = Date.now() + secsLeft * 1000;
            active = true;
        }
        persistState(true);
    }

    function resetGuard() {
        inBreak = false;
        secsLeft = intervalSecs;
        endTimeMs = active ? (Date.now() + secsLeft * 1000) : 0;
        persistState(true);
    }

    onIntervalSecsChanged: if (!active && !inBreak) secsLeft = intervalSecs
    Component.onCompleted: restoreState()
    Component.onDestruction: persistState(true)

    Connections {
        target: RuntimeState
        function onIsLoadedChanged() { if (RuntimeState.isLoaded) root.restoreState(); }
    }

    Timer {
        interval: 1000
        running: root.visible && root.active
        repeat: true
        onTriggered: {
            const left = root.endTimeMs > 0
                ? Math.max(0, Math.ceil((root.endTimeMs - Date.now()) / 1000))
                : Math.max(0, root.secsLeft - 1);
            if (left > 0) {
                root.secsLeft = left;
            } else if (!root.inBreak) {
                root.inBreak = true;
                root.secsLeft = 20;
                root.endTimeMs = Date.now() + 20000;
                Notify.status("20-20-20 Eye Break: look 20ft away for 20s!");
                root.persistState(true);
            } else {
                root.inBreak = false;
                root.breaksDone++;
                root.secsLeft = root.intervalSecs;
                root.endTimeMs = Date.now() + root.intervalSecs * 1000;
                Notify.status("Eye break complete — back to work!");
                root.persistState(true);
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            Column {
                Text {
                    text: root.inBreak ? (root.secsLeft + "s REST") : (String(Math.floor(root.secsLeft / 60)).padStart(2, "0") + ":" + String(root.secsLeft % 60).padStart(2, "0"))
                    color: root.inBreak ? Theme.success : Theme.primary
                    font.family: Theme.fontFamily; font.pixelSize: 24; font.bold: true
                }
                Text {
                    text: root.inBreak ? "Look 20 feet away · relax shoulders" : (root.breaksDone + " breaks taken today")
                    color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 9
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true; height: 5; radius: 2; color: Theme.surface_variant
            Rectangle {
                width: parent.width * (root.inBreak ? (root.secsLeft / 20.0) : (root.secsLeft / Math.max(1, root.intervalSecs)))
                height: parent.height; radius: 2
                color: root.inBreak ? Theme.success : Theme.primary
            }
        }

        RowLayout {
            Layout.fillWidth: true; spacing: 6
            Rectangle {
                Layout.fillWidth: true; height: 26; radius: 4
                color: root.active ? Theme.alpha(Theme.warning, 0.22) : Theme.alpha(Theme.primary, 0.22)
                border.width: 1; border.color: root.active ? Theme.warning : Theme.primary
                Text { anchors.centerIn: parent; text: root.active ? "Pause" : "Start Guard"; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.toggleGuard() }
            }
            Rectangle {
                width: 60; height: 26; radius: 4; color: rstM.containsMouse ? Theme.surface_variant : "transparent"; border.width: 1; border.color: Theme.outline_variant
                Text { anchors.centerIn: parent; text: "Reset"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 10 }
                MouseArea { id: rstM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.resetGuard() }
            }
        }
    }
}
