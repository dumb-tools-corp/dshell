import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

WidgetFrame {
    id: root
    widgetId: "flashcards"
    title: "FLASHCARDS"
    icon: "󰘸"
    minWidth: 230; minHeight: 150; maxWidth: 460; maxHeight: 340
    compactWidth: 292; compactHeight: 176; expandedWidth: 380; expandedHeight: 256

    readonly property var decks: ({
        "Arch & Hyprland": [
            { q: "List orphan packages on Arch?", a: "pacman -Qtdq" },
            { q: "Inspect active Hyprland windows JSON?", a: "hyprctl clients -j" },
            { q: "Reload Hyprland config cleanly?", a: "hyprctl reload" },
            { q: "Check failed systemd units?", a: "systemctl --failed" },
            { q: "Find which package owns a file?", a: "pacman -Qo /path/to/file" },
            { q: "List Quickshell IPC endpoints?", a: "qs ipc show" }
        ],
        "Git Commands": [
            { q: "Undo last commit keeping staged changes?", a: "git reset --soft HEAD~1" },
            { q: "Apply a single commit from another branch?", a: "git cherry-pick <sha>" },
            { q: "Search commit diffs for a string?", a: "git log -S \"needle\"" },
            { q: "Stash including untracked files?", a: "git stash -u" },
            { q: "Interactive rebase last 3 commits?", a: "git rebase -i HEAD~3" }
        ],
        "Vim Motions": [
            { q: "Delete inside quotes?", a: "di\"" },
            { q: "Jump to matching bracket?", a: "%" },
            { q: "Center cursor line on screen?", a: "zz" },
            { q: "Repeat last change?", a: "." },
            { q: "Change inside word?", a: "ciw" }
        ]
    })

    readonly property string deckName: {
        const d = Config.desktopWidgetData && Config.desktopWidgetData["flashcards_cfg"];
        return (d && d.deck && decks[d.deck]) ? d.deck : "Arch & Hyprland";
    }
    onDeckNameChanged: { idx = 0; flipped = false; }
    readonly property var cards: decks[deckName] || decks["Arch & Hyprland"]
    property int idx: 0
    property bool flipped: false
    readonly property var currentCard: cards[idx % cards.length]

    function nextCard() {
        flipped = false;
        idx = (idx + 1) % cards.length;
    }

    function prevCard() {
        flipped = false;
        idx = (idx - 1 + cards.length) % cards.length;
    }

    headerActions: [
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: ((root.idx % root.cards.length) + 1) + "/" + root.cards.length
            color: Theme.primary; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true; rightPadding: 4
        }
    ]

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: 6
            color: root.flipped ? Theme.alpha(Theme.primary, 0.14) : Theme.alpha(Theme.surface_variant, 0.72)
            border.width: 1
            border.color: root.flipped ? Theme.primary : Theme.outline_variant

            Column {
                anchors.centerIn: parent
                width: parent.width - 20
                spacing: 6

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: root.flipped ? "ANSWER" : root.deckName.toUpperCase()
                    color: root.flipped ? Theme.primary : Theme.on_surface_variant
                    font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true; font.letterSpacing: 1
                }

                Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    text: root.flipped ? root.currentCard.a : root.currentCard.q
                    color: Theme.foreground
                    font.family: Theme.fontFamily
                    font.pixelSize: root.flipped ? 13 : Theme.fontSizeSmall
                    font.bold: root.flipped
                }
            }

            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.flipped = !root.flipped }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            Rectangle {
                width: 32; height: 24; radius: 4; color: pM.containsMouse ? Theme.surface_variant : "transparent"; border.width: 1; border.color: Theme.outline_variant
                Text { anchors.centerIn: parent; text: "󰅁"; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 12 }
                MouseArea { id: pM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.prevCard() }
            }
            Rectangle {
                Layout.fillWidth: true; height: 24; radius: 4; color: fM.containsMouse ? Theme.primary : Theme.alpha(Theme.primary, 0.18); border.width: 1; border.color: Theme.primary
                Text { anchors.centerIn: parent; text: root.flipped ? "Show Question" : "Flip Card"; color: fM.containsMouse ? Theme.on_primary : Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true }
                MouseArea { id: fM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.flipped = !root.flipped }
            }
            Rectangle {
                width: 32; height: 24; radius: 4; color: nM.containsMouse ? Theme.surface_variant : "transparent"; border.width: 1; border.color: Theme.outline_variant
                Text { anchors.centerIn: parent; text: "󰅂"; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 12 }
                MouseArea { id: nM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.nextCard() }
            }
        }
    }
}
