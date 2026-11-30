import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

WidgetFrame {
    id: root
    widgetId: "kanban"
    title: "MINI KANBAN"
    icon: "󰠠"
    minWidth: 280; minHeight: 170; maxWidth: 620; maxHeight: 480
    compactWidth: 340; compactHeight: 210; expandedWidth: 460; expandedHeight: 320

    readonly property var cfg: {
        const d = Config.desktopWidgetData && Config.desktopWidgetData["kanban_cfg"];
        return (d && typeof d === "object") ? d : ({ col1: "Todo", col2: "Doing", col3: "Done" });
    }
    readonly property var cols: [String(cfg.col1 || "Todo"), String(cfg.col2 || "Doing"), String(cfg.col3 || "Done")]

    property var cards: {
        const saved = Config.getWidgetData("kanban_cards", null);
        if (Array.isArray(saved)) return saved;
        return [
            { text: "Review PRs", col: 0 },
            { text: "Polish UI", col: 1 },
            { text: "Ship update", col: 2 }
        ];
    }

    wantsKeyboardFocus: cardIn.activeFocus || inHover.hovered
    function releaseFocus() { cardIn.focus = false; }

    function save(next) {
        cards = next;
        Config.setWidgetData("kanban_cards", next);
    }

    function addCard() {
        const t = cardIn.text.trim();
        if (!t.length) return;
        const next = cards.slice();
        next.unshift({ text: t, col: 0 });
        cardIn.text = "";
        save(next);
    }

    function advanceCard(idx) {
        const next = cards.slice();
        next[idx] = { text: next[idx].text, col: (next[idx].col + 1) % 3 };
        save(next);
    }

    function removeCard(idx) {
        save(cards.filter((_, i) => i !== idx));
    }

    function cardsIn(c) {
        const out = [];
        for (let i = 0; i < cards.length; i++) {
            if (cards[i] && cards[i].col === c) out.push({ text: cards[i].text, idx: i });
        }
        return out;
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 10
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            Rectangle {
                Layout.fillWidth: true; height: 24; radius: 3
                color: Theme.alpha(Theme.surface_variant, 0.75)
                border.width: 1; border.color: cardIn.activeFocus ? Theme.primary : Theme.outline_variant
                HoverHandler { id: inHover }
                TextInput {
                    id: cardIn
                    anchors.fill: parent; anchors.leftMargin: 7; anchors.rightMargin: 7
                    verticalAlignment: Text.AlignVCenter
                    color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10
                    selectByMouse: true; clip: true
                    onAccepted: root.addCard()
                    Keys.onEscapePressed: cardIn.focus = false
                    Text { anchors.fill: parent; verticalAlignment: Text.AlignVCenter; visible: parent.text.length === 0; text: "New card…"; color: Theme.outline; font: parent.font }
                }
            }
            Rectangle {
                width: 24; height: 24; radius: 3
                color: addM.containsMouse ? Theme.primary : Theme.surface_variant
                border.width: 1; border.color: Theme.outline_variant
                Text { anchors.centerIn: parent; text: "+"; color: addM.containsMouse ? Theme.on_primary : Theme.foreground; font.bold: true }
                MouseArea { id: addM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.addCard() }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 6

            Repeater {
                model: 3
                delegate: Rectangle {
                    id: colBox
                    required property int index
                    readonly property var items: root.cardsIn(index)
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: 4
                    color: Theme.alpha(Theme.surface_variant, 0.45)
                    border.width: 1
                    border.color: Theme.outline_variant

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 6
                        spacing: 5

                        RowLayout {
                            Layout.fillWidth: true
                            Text {
                                Layout.fillWidth: true
                                text: root.cols[colBox.index]
                                elide: Text.ElideRight
                                color: colBox.index === 1 ? Theme.primary : (colBox.index === 2 ? Theme.success : Theme.on_surface_variant)
                                font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true
                            }
                            Text {
                                text: String(colBox.items.length)
                                color: Theme.outline; font.family: Theme.fontFamily; font.pixelSize: 9
                            }
                        }

                        ListView {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            clip: true
                            spacing: 4
                            model: colBox.items
                            delegate: Rectangle {
                                id: cItem
                                required property var modelData
                                width: ListView.view.width
                                height: 26; radius: 3
                                color: cM.containsMouse ? Theme.alpha(Theme.primary, 0.16) : Theme.surface
                                border.width: 1; border.color: Theme.outline_variant

                                RowLayout {
                                    anchors.fill: parent; anchors.leftMargin: 6; anchors.rightMargin: 4; spacing: 4
                                    Text {
                                        Layout.fillWidth: true
                                        text: cItem.modelData.text
                                        elide: Text.ElideRight
                                        color: Theme.foreground
                                        font.family: Theme.fontFamily; font.pixelSize: 10
                                    }
                                    Text {
                                        text: "×"
                                        color: rmM.containsMouse ? Theme.error : Theme.outline
                                        font.family: Theme.fontFamily; font.pixelSize: 11
                                        MouseArea { id: rmM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.removeCard(cItem.modelData.idx) }
                                    }
                                }

                                MouseArea {
                                    id: cM; anchors.fill: parent; anchors.rightMargin: 16; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: root.advanceCard(cItem.modelData.idx)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
