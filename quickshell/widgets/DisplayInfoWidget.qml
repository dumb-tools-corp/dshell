import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import ".."

// Desktop Display Spec widget driven directly by the event-driven `Display` singleton (zero polling).
WidgetFrame {
    id: root
    widgetId: "displayinfo"
    title: "DISPLAY SPEC"
    icon: "󰍹"
    minWidth: 225; minHeight: 136; maxWidth: 440; maxHeight: 300
    compactWidth: 276; compactHeight: 156; expandedWidth: 356; expandedHeight: 236

    readonly property var primaryMon: {
        if (Display.monitors.length === 0) return null;
        for (let i = 0; i < Display.monitors.length; i++) {
            if (Display.monitors[i].focused) return Display.monitors[i];
        }
        return Display.monitors[0];
    }

    readonly property string monName: primaryMon ? primaryMon.name : "—"
    readonly property string monRes: primaryMon ? Display.formatMode(primaryMon) : "—"
    readonly property string monScale: primaryMon ? (Number(primaryMon.scale || 1).toFixed(2).replace(/\.?0+$/, "") + "×") : "—"
    readonly property string monAspect: {
        if (!primaryMon || !primaryMon.width || !primaryMon.height) return "—";
        let a = Math.round(primaryMon.width), b = Math.round(primaryMon.height);
        function gcd(x, y) { while (y) { const t = y; y = x % y; x = t; } return x || 1; }
        const g = gcd(a, b);
        const rw = Math.round(a / g), rh = Math.round(b / g);
        return (rw <= 32 && rh <= 32) ? (rw + ":" + rh) : ((a / b).toFixed(2) + ":1");
    }
    readonly property string monModel: primaryMon ? primaryMon.description : "—"

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 7

        RowLayout {
            Layout.fillWidth: true
            Text { text: root.monRes; color: Theme.primary; font.family: Theme.fontFamily; font.pixelSize: 16; font.bold: true }
            Item { Layout.fillWidth: true }
            Text { text: root.monName; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true }
        }

        Rectangle { Layout.fillWidth: true; height: 1; color: Theme.outline_variant }

        RowLayout {
            Layout.fillWidth: true
            Text { text: "Scale · Aspect"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 10 }
            Item { Layout.fillWidth: true }
            Text { text: root.monScale + "  ·  " + root.monAspect; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true }
        }
        RowLayout {
            Layout.fillWidth: true
            Text { text: "Workspace"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 10 }
            Item { Layout.fillWidth: true }
            Text { text: "WS " + (Hyprland.focusedWorkspace ? Hyprland.focusedWorkspace.id : 1); color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true }
        }
        Text {
            Layout.fillWidth: true
            text: root.monModel
            elide: Text.ElideRight
            color: Theme.outline; font.family: Theme.fontFamily; font.pixelSize: 9
        }
    }
}
