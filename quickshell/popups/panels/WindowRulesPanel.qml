import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../.."
import ".."

// Visual Hyprland Window Rules Editor (lazy-loaded inside SettingsCenter).
// Lets users pick from currently open windows or type a class/title pattern,
// configure float / center / pin / no-blur / workspace / opacity / size,
// and writes valid Hyprland Lua rules to ~/.config/hypr/conf/dshell-windowrules.lua.
ColumnLayout {
    id: root

    property string searchQuery: ""
    readonly property string qLower: String(searchQuery || "").trim().toLowerCase()
    readonly property bool filtering: qLower.length > 0

    function matchCard(keywords) {
        if (!filtering) return true;
        return String(keywords || "").toLowerCase().indexOf(qLower) >= 0;
    }

    readonly property var filteredRules: {
        const list = Array.isArray(Config.customWindowRules) ? Config.customWindowRules : [];
        if (!filtering) return list;
        const out = [];
        for (let i = 0; i < list.length; i++) {
            const r = list[i];
            const hay = (String(r.matchClass || "") + " " + String(r.matchTitle || "") + " " + root.ruleSummary(r)).toLowerCase();
            if (hay.indexOf(qLower) >= 0) out.push(r);
        }
        return out;
    }

    property var openWindows: []
    property string draftClass: ""
    property string draftTitle: ""
    property bool draftFloat: true
    property bool draftCenter: true
    property bool draftPin: false
    property bool draftNoBlur: false
    property int draftWorkspace: 0
    property real draftOpacity: 1.0
    property int draftWidth: 0
    property int draftHeight: 0

    spacing: 14

    readonly property var romanNumerals: ["Off", "I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X"]

    function refreshOpenWindows() {
        if (!clientsProc.running) clientsProc.running = true;
    }

    function pickWindow(win) {
        if (!win) return;
        root.draftClass = String(win.className || "");
        root.draftTitle = "";
    }

    function ruleSummary(r) {
        if (!r) return "";
        const tags = [];
        if (r.floating) tags.push("Float");
        if (r.center) tags.push("Center");
        if (r.pin) tags.push("Pin");
        if (r.noBlur) tags.push("No Blur");
        const ws = Number(r.workspace) || 0;
        if (ws >= 1 && ws <= 10) tags.push("WS " + root.romanNumerals[ws]);
        const op = Number(r.opacity);
        if (!isNaN(op) && op < 0.995) tags.push("Opacity " + Math.round(op * 100) + "%");
        const rw = Math.round(Number(r.width) || 0);
        const rh = Math.round(Number(r.height) || 0);
        if (rw >= 120 && rh >= 120) tags.push(rw + "×" + rh);
        return tags.length > 0 ? tags.join(" · ") : "Match only";
    }

    function submitDraft() {
        const cls = String(root.draftClass || "").trim();
        const tit = String(root.draftTitle || "").trim();
        if (!cls && !tit) {
            Notify.status("Enter an app class or title first");
            return;
        }
        HyprSettings.addWindowRule({
            matchClass: cls,
            matchTitle: tit,
            floating: root.draftFloat,
            center: root.draftCenter,
            pin: root.draftPin,
            noBlur: root.draftNoBlur,
            workspace: root.draftWorkspace,
            opacity: root.draftOpacity,
            width: root.draftWidth,
            height: root.draftHeight
        });
        root.draftClass = "";
        root.draftTitle = "";
        root.draftWorkspace = 0;
        root.draftOpacity = 1.0;
        root.draftWidth = 0;
        root.draftHeight = 0;
    }

    Process {
        id: clientsProc
        command: ["sh", "-c", "hyprctl clients -j 2>/dev/null || echo '[]'"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const arr = JSON.parse(String(text || "[]"));
                    const seen = ({});
                    const out = [];
                    if (Array.isArray(arr)) {
                        for (let i = 0; i < arr.length; i++) {
                            const c = arr[i];
                            const cls = String((c && c.class) || "").trim();
                            if (!cls || seen[cls]) continue;
                            seen[cls] = true;
                            out.push({
                                className: cls,
                                title: String((c && c.title) || cls),
                                wsId: (c && c.workspace) ? Number(c.workspace.id) : 0
                            });
                        }
                    }
                    root.openWindows = out;
                } catch (e) {}
            }
        }
    }

    Component.onCompleted: refreshOpenWindows()

    // ---- Card 1: Create New Per-App Window Rule ----
    SettingCard {
        visible: root.matchCard("window rules add float center pin blur workspace opacity size class title hyprland")
        heading: "ADD WINDOW RULE"

        // Quick-pick from currently open windows
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 6

            RowLayout {
                Layout.fillWidth: true
                Text {
                    Layout.fillWidth: true
                    text: "Pick from currently open apps"
                    color: Theme.on_surface_variant
                    font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true
                }
                Rectangle {
                    width: refWinLbl.implicitWidth + 14; height: 22; radius: Config.cornerRadius
                    color: refWinM.containsMouse ? Theme.surface_variant : "transparent"
                    border.width: 1; border.color: Theme.outline_variant
                    Text { id: refWinLbl; anchors.centerIn: parent; text: "󰑐 Refresh"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 10 }
                    MouseArea { id: refWinM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.refreshOpenWindows() }
                }
            }

            Flow {
                Layout.fillWidth: true
                spacing: 6

                Repeater {
                    model: root.openWindows
                    delegate: Rectangle {
                        id: wChip
                        required property var modelData
                        readonly property bool sel: root.draftClass === modelData.className
                        width: chipTxt.implicitWidth + 16
                        height: 24
                        radius: Config.cornerRadius
                        color: sel ? Theme.primary : (wChipM.containsMouse ? Theme.alpha(Theme.primary, 0.16) : Theme.surface_variant)
                        border.width: 1
                        border.color: sel ? Theme.primary : Theme.outline_variant

                        Text {
                            id: chipTxt
                            anchors.centerIn: parent
                            text: wChip.modelData.className
                            color: wChip.sel ? Theme.on_primary : Theme.foreground
                            font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: wChip.sel
                        }

                        MouseArea {
                            id: wChipM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.pickWindow(wChip.modelData)
                        }
                    }
                }

                Text {
                    visible: root.openWindows.length === 0
                    text: "No open windows detected"
                    color: Theme.outline
                    font.family: Theme.fontFamily; font.pixelSize: 10
                }
            }
        }

        Divider {}

        // Match Class & Match Title inputs
        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 4
                Text { text: "Window Class (exact or regex)"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 10 }
                Rectangle {
                    Layout.fillWidth: true; Layout.preferredHeight: 30; radius: Config.cornerRadius
                    color: Theme.background
                    border.width: 1; border.color: clsIn.activeFocus ? Theme.primary : Theme.outline_variant
                    TextInput {
                        id: clsIn
                        anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8
                        verticalAlignment: TextInput.AlignVCenter; clip: true; selectByMouse: true
                        Component.onCompleted: text = root.draftClass
                        onTextEdited: root.draftClass = text
                        Connections {
                            target: root
                            function onDraftClassChanged() {
                                if (!clsIn.activeFocus && clsIn.text !== root.draftClass) clsIn.text = root.draftClass;
                            }
                        }
                        color: Theme.foreground; selectionColor: Theme.primary; selectedTextColor: Theme.on_primary
                        font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall
                        Text {
                            visible: clsIn.text.length === 0
                            anchors.verticalCenter: parent.verticalCenter
                            text: "e.g. firefox, ghostty, org.gnome.Nautilus"
                            color: Theme.outline; font.family: Theme.fontFamily; font.pixelSize: 10
                        }
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 4
                Text { text: "Title contains (optional)"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 10 }
                Rectangle {
                    Layout.fillWidth: true; Layout.preferredHeight: 30; radius: Config.cornerRadius
                    color: Theme.background
                    border.width: 1; border.color: titIn.activeFocus ? Theme.primary : Theme.outline_variant
                    TextInput {
                        id: titIn
                        anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8
                        verticalAlignment: TextInput.AlignVCenter; clip: true; selectByMouse: true
                        Component.onCompleted: text = root.draftTitle
                        onTextEdited: root.draftTitle = text
                        Connections {
                            target: root
                            function onDraftTitleChanged() {
                                if (!titIn.activeFocus && titIn.text !== root.draftTitle) titIn.text = root.draftTitle;
                            }
                        }
                        color: Theme.foreground; selectionColor: Theme.primary; selectedTextColor: Theme.on_primary
                        font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall
                        Text {
                            visible: titIn.text.length === 0
                            anchors.verticalCenter: parent.verticalCenter
                            text: "e.g. Picture-in-Picture"
                            color: Theme.outline; font.family: Theme.fontFamily; font.pixelSize: 10
                        }
                    }
                }
            }
        }

        // Behaviour toggle chips
        Flow {
            Layout.fillWidth: true
            spacing: 8

            Repeater {
                model: [
                    { key: "float",  label: "󰖲 Float",   get: () => root.draftFloat,  toggle: () => root.draftFloat = !root.draftFloat },
                    { key: "center", label: "󰆾 Center",  get: () => root.draftCenter, toggle: () => root.draftCenter = !root.draftCenter },
                    { key: "pin",    label: "󰐃 Pin",     get: () => root.draftPin,    toggle: () => root.draftPin = !root.draftPin },
                    { key: "noblur", label: "󰂵 No Blur", get: () => root.draftNoBlur, toggle: () => root.draftNoBlur = !root.draftNoBlur }
                ]
                delegate: Rectangle {
                    id: tChip
                    required property var modelData
                    readonly property bool on: modelData.get()
                    width: tLbl.implicitWidth + 18
                    height: 28
                    radius: Config.cornerRadius
                    color: on ? Theme.alpha(Theme.primary, 0.22) : Theme.surface_variant
                    border.width: 1
                    border.color: on ? Theme.primary : Theme.outline_variant
                    Text {
                        id: tLbl; anchors.centerIn: parent
                        text: tChip.modelData.label
                        color: tChip.on ? Theme.primary : Theme.on_surface_variant
                        font.family: Theme.fontFamily; font.pixelSize: 11; font.bold: tChip.on
                    }
                    MouseArea {
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: tChip.modelData.toggle()
                    }
                }
            }
        }

        // Default Workspace & Custom Opacity
        SettingChoiceRow {
            title: "Default workspace"
            currentValue: root.draftWorkspace
            choices: [
                { label: "Off", value: 0 },
                { label: "I",   value: 1 },
                { label: "II",  value: 2 },
                { label: "III", value: 3 },
                { label: "IV",  value: 4 },
                { label: "V",   value: 5 },
                { label: "VI",  value: 6 },
                { label: "VII", value: 7 },
                { label: "VIII",value: 8 },
                { label: "IX",  value: 9 },
                { label: "X",   value: 10 }
            ]
            onPicked: (v) => root.draftWorkspace = Number(v)
        }

        SettingChoiceRow {
            title: "Window opacity"
            currentValue: root.draftOpacity
            choices: [
                { label: "Default", value: 1.0 },
                { label: "95%",     value: 0.95 },
                { label: "90%",     value: 0.90 },
                { label: "85%",     value: 0.85 },
                { label: "80%",     value: 0.80 }
            ]
            onPicked: (v) => root.draftOpacity = Number(v)
        }

        // Optional fixed size + Add button
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Text { text: "Fixed size (optional):"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 10 }
            Rectangle {
                width: 68; height: 26; radius: Config.cornerRadius
                color: Theme.background; border.width: 1; border.color: wIn.activeFocus ? Theme.primary : Theme.outline_variant
                TextInput {
                    id: wIn; anchors.fill: parent; anchors.leftMargin: 6; anchors.rightMargin: 6
                    verticalAlignment: TextInput.AlignVCenter; clip: true; selectByMouse: true
                    Component.onCompleted: text = root.draftWidth > 0 ? String(root.draftWidth) : ""
                    onTextEdited: root.draftWidth = parseInt(text, 10) || 0
                    Connections {
                        target: root
                        function onDraftWidthChanged() {
                            const targetStr = root.draftWidth > 0 ? String(root.draftWidth) : "";
                            if (!wIn.activeFocus && wIn.text !== targetStr) wIn.text = targetStr;
                        }
                    }
                    color: Theme.foreground; selectionColor: Theme.primary; selectedTextColor: Theme.on_primary
                    font.family: Theme.fontFamily; font.pixelSize: 10
                    Text { visible: wIn.text.length === 0; anchors.verticalCenter: parent.verticalCenter; text: "Width"; color: Theme.outline; font.family: Theme.fontFamily; font.pixelSize: 10 }
                }
            }
            Text { text: "×"; color: Theme.outline; font.family: Theme.fontFamily; font.pixelSize: 11 }
            Rectangle {
                width: 68; height: 26; radius: Config.cornerRadius
                color: Theme.background; border.width: 1; border.color: hIn.activeFocus ? Theme.primary : Theme.outline_variant
                TextInput {
                    id: hIn; anchors.fill: parent; anchors.leftMargin: 6; anchors.rightMargin: 6
                    verticalAlignment: TextInput.AlignVCenter; clip: true; selectByMouse: true
                    Component.onCompleted: text = root.draftHeight > 0 ? String(root.draftHeight) : ""
                    onTextEdited: root.draftHeight = parseInt(text, 10) || 0
                    Connections {
                        target: root
                        function onDraftHeightChanged() {
                            const targetStr = root.draftHeight > 0 ? String(root.draftHeight) : "";
                            if (!hIn.activeFocus && hIn.text !== targetStr) hIn.text = targetStr;
                        }
                    }
                    color: Theme.foreground; selectionColor: Theme.primary; selectedTextColor: Theme.on_primary
                    font.family: Theme.fontFamily; font.pixelSize: 10
                    Text { visible: hIn.text.length === 0; anchors.verticalCenter: parent.verticalCenter; text: "Height"; color: Theme.outline; font.family: Theme.fontFamily; font.pixelSize: 10 }
                }
            }

            Item { Layout.fillWidth: true }

            Rectangle {
                width: addBtnLbl.implicitWidth + 22; height: 30; radius: Config.cornerRadius
                color: addRuleM.containsMouse ? Qt.lighter(Theme.primary, 1.08) : Theme.primary
                Text {
                    id: addBtnLbl; anchors.centerIn: parent
                    text: "󰐕 Add & Apply Rule"
                    color: Theme.on_primary; font.family: Theme.fontFamily; font.pixelSize: 11; font.bold: true
                }
                MouseArea {
                    id: addRuleM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: root.submitDraft()
                }
            }
        }
    }

    // ---- Card 2: Managed Custom Window Rules ----
    SettingCard {
        visible: !root.filtering || root.filteredRules.length > 0 || root.matchCard("window rules active custom")
        heading: "ACTIVE CUSTOM RULES (" + root.filteredRules.length + ")"

        Text {
            visible: root.filteredRules.length === 0
            text: root.filtering
                  ? "No window rules match \"" + root.searchQuery + "\"."
                  : "No custom rules yet. Pick an open app above to generate persistent rules in conf/dshell-windowrules.lua."
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
            color: Theme.on_surface_variant
            font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall
        }

        Repeater {
            model: root.filteredRules
            delegate: Rectangle {
                id: rCard
                required property var modelData
                readonly property bool isOn: modelData.enabled !== false
                Layout.fillWidth: true
                Layout.preferredHeight: 48
                radius: Config.cornerRadius
                color: Theme.surface
                border.width: 1
                border.color: isOn ? Theme.outline_variant : Theme.alpha(Theme.outline_variant, 0.45)
                opacity: isOn ? 1.0 : 0.6

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12; anchors.rightMargin: 10
                    spacing: 10

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2
                        Text {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            text: (rCard.modelData.matchClass || "*") + (rCard.modelData.matchTitle ? ("  ·  \"" + rCard.modelData.matchTitle + "\"") : "")
                            color: Theme.foreground
                            font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true
                        }
                        Text {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            text: root.ruleSummary(rCard.modelData)
                            color: Theme.primary
                            font.family: Theme.fontFamily; font.pixelSize: 10
                        }
                    }

                    ToggleSwitch {
                        checked: rCard.isOn
                        onToggled: HyprSettings.toggleWindowRule(rCard.modelData.id)
                    }

                    Rectangle {
                        width: 26; height: 26; radius: Config.cornerRadius
                        color: delRM.containsMouse ? Theme.error : Theme.alpha(Theme.error, 0.14)
                        border.width: 1; border.color: delRM.containsMouse ? Theme.error : Theme.alpha(Theme.error, 0.45)
                        Text {
                            anchors.centerIn: parent; text: "󰆴"
                            color: delRM.containsMouse ? Theme.on_primary : Theme.error
                            font.family: Theme.fontFamily; font.pixelSize: 12
                        }
                        MouseArea {
                            id: delRM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: HyprSettings.removeWindowRule(rCard.modelData.id)
                        }
                    }
                }
            }
        }
    }
}
