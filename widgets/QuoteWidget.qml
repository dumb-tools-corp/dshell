import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

WidgetFrame {
    id: root

    widgetId: "quote"
    title: "QUOTE"
    icon: "󰝗"
    minWidth: 235
    minHeight: 132
    maxWidth: 540
    maxHeight: 320
    compactWidth: 296
    compactHeight: 154
    expandedWidth: 390
    expandedHeight: 232

    readonly property var quotes: [
        { q: "Simplicity is prerequisite for reliability.", a: "Edsger W. Dijkstra" },
        { q: "Make it work, make it right, make it fast.", a: "Kent Beck" },
        { q: "Perfection is achieved not when there is nothing more to add, but when there is nothing left to take away.", a: "Antoine de Saint-Exupéry" },
        { q: "The details are not the details. They make the design.", a: "Charles Eames" },
        { q: "We are what we repeatedly do. Excellence, then, is not an act, but a habit.", a: "Will Durant" },
        { q: "Talk is cheap. Show me the code.", a: "Linus Torvalds" },
        { q: "First, solve the problem. Then, write the code.", a: "John Johnson" },
        { q: "Stay hungry, stay foolish.", a: "Stewart Brand" },
        { q: "Programs must be written for people to read, and only incidentally for machines to execute.", a: "Harold Abelson" },
        { q: "Good design is as little design as possible.", a: "Dieter Rams" },
        { q: "You do not rise to the level of your goals. You fall to the level of your systems.", a: "James Clear" },
        { q: "Premature optimization is the root of all evil.", a: "Donald Knuth" }
    ]

    property int idx: Math.floor((Date.now() / 86400000)) % quotes.length

    function shuffle() {
        idx = (idx + 1 + Math.floor(Math.random() * (quotes.length - 1))) % quotes.length;
    }

    headerActions: [
        Rectangle {
            width: 20; height: 20; radius: 3; anchors.verticalCenter: parent.verticalCenter
            color: shM.containsMouse ? Theme.alpha(Theme.primary, 0.2) : "transparent"
            Text { anchors.centerIn: parent; text: "󰒟"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 11 }
            MouseArea { id: shM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.shuffle() }
        },
        Rectangle {
            width: 20; height: 20; radius: 3; anchors.verticalCenter: parent.verticalCenter
            color: cpM.containsMouse ? Theme.alpha(Theme.primary, 0.2) : "transparent"
            Text { anchors.centerIn: parent; text: "󰆏"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 11 }
            MouseArea {
                id: cpM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                onClicked: {
                    const cur = root.quotes[root.idx];
                    Quickshell.execDetached(["wl-copy", "\"" + cur.q + "\" — " + cur.a]);
                    Notify.status("Quote copied");
                }
            }
        }
    ]

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 14
        spacing: 8

        Text {
            Layout.fillWidth: true
            Layout.fillHeight: true
            text: "“" + root.quotes[root.idx].q + "”"
            wrapMode: Text.Wrap
            elide: Text.ElideRight
            verticalAlignment: Text.AlignVCenter
            color: Theme.foreground
            font.family: Theme.fontFamily
            font.pixelSize: root.expanded ? Theme.fontSize : Theme.fontSizeSmall
            font.italic: true
        }

        Text {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignRight
            text: "— " + root.quotes[root.idx].a
            color: Theme.primary
            font.family: Theme.fontFamily
            font.pixelSize: 10
            font.bold: true
        }
    }
}
