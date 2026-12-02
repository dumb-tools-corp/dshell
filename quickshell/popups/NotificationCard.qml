import QtQuick
import ".."

// One notification card:
// - Ordinary notifications use the SwayNC-inspired stacked layout (260px wide, 4px accent bar).
// - Volume / brightness / mic OSD notifications render as a sleek single-row bar
//   with icon, progress bar, and percentage readout.
//
// The card is dumb: it renders model roles and emits signals. NotificationDaemon owns
// the Notification objects and decides what each signal does.
Rectangle {
    id: card

    // Model roles supplied by NotificationDaemon's ListModel.
    required property int eid
    required property int rev
    required property string key
    required property string summary
    required property string body
    required property string icon
    required property string glyph
    required property int urgency      // 0 low, 1 normal, 2 critical
    required property real value       // 0-100 for OSD / countdown cards, -1 when there is no progress bar
    required property int timeout      // ms, 0 = stays until dismissed
    required property string actions   // JSON: [{id, text}]

    signal expired()
    signal dismissed()
    signal activated()
    signal actionInvoked(string identifier)

    readonly property string fontFamily: Theme.fontFamily
    readonly property int fontPx: Theme.fontSize

    readonly property string keyLower: String(key || "").toLowerCase()
    readonly property string summaryLower: String(summary || "").toLowerCase()
    readonly property bool hasValue: value >= 0
    readonly property bool hasIcon: icon.length > 0 || glyph.length > 0
    readonly property var actionList: {
        try { return JSON.parse(actions); } catch (e) { return []; }
    }
    readonly property bool hasActions: actionList.length > 0

    readonly property bool isPetiteOsd: !hasActions && (
        (hasValue && (
            keyLower === "volume" || keyLower === "brightness" || keyLower === "backlight" ||
            keyLower === "audio" || keyLower === "mic" || keyLower === "microphone" ||
            summaryLower.includes("volume") || summaryLower.includes("brightness") || summaryLower.includes("backlight")
        )) ||
        summaryLower === "volume" || summaryLower === "brightness"
    )
    readonly property bool isMutedOsd: isPetiteOsd && (
        String(body || "").toLowerCase().includes("muted") ||
        (hasValue && value <= 0 && summaryLower.includes("volume"))
    )

    readonly property int cardWidth: isPetiteOsd ? 256 : 260
    readonly property int petiteHeight: 50
    readonly property int borderPx: 1
    readonly property int accentPx: 4
    readonly property int pad: 16
    readonly property int iconBox: 64
    readonly property int rowMin: 70
    readonly property int barGap: 14
    readonly property int barHeight: 8

    // low = muted, normal = accent, critical = error (swaync: .low / .normal / .critical)
    readonly property color accent: isMutedOsd ? Theme.outline
                                  : urgency === 2 ? Theme.error
                                  : urgency === 0 ? Theme.color8
                                  : Theme.primary

    readonly property int contentTop: borderPx + pad
    readonly property int textX: hasIcon ? 98 : accentPx + pad
    readonly property int rowHeight: Math.max(hasIcon ? rowMin : 0, textCol.implicitHeight)

    width: cardWidth
    implicitWidth: cardWidth
    implicitHeight: isPetiteOsd
                    ? petiteHeight
                    : (contentTop + rowHeight
                       + (hasValue ? barGap + barHeight : 0)
                       + (hasActions ? 10 + Math.max(28, actionsFlow.implicitHeight) : 0)
                       + pad + borderPx)
    height: implicitHeight

    color: Theme.background
    radius: Theme.popupRadius
    border.width: borderPx
    border.color: Theme.alpha(Theme.foreground, 0.28)

    // Smooth entrance animation without shifting Column layout geometry.
    property bool entered: false
    opacity: entered ? 1.0 : 0.0
    Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
    transform: Translate {
        y: card.entered ? 0 : 8
        Behavior on y { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
    }
    Component.onCompleted: Qt.callLater(() => card.entered = true)

    // A repeated notification with the same sync key updates this card in place;
    // start the countdown again.
    onRevChanged: if (!hover.hovered) expiry.restart()

    Timer {
        id: expiry
        interval: card.timeout
        running: card.timeout > 0 && !hover.hovered
        repeat: false
        onTriggered: card.expired()
    }

    HoverHandler { id: hover }

    // Click: run the default action (if any) and dismiss. Right click: dismiss.
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: (mouse) => {
            if (mouse.button === Qt.RightButton) card.dismissed();
            else card.activated();
        }
    }

    // Accent bar, drawn over the left border.
    Rectangle {
        z: 2
        x: 0
        y: 0
        width: card.accentPx
        height: parent.height
        radius: card.radius
        color: card.accent
    }

    // ------------------------------------------------------------------ Petite OSD Layout
    // Single-row OSD pill for volume & brightness: crisp icon, progress bar, and level readout.
    Item {
        visible: card.isPetiteOsd
        anchors.fill: parent

        readonly property bool showPct: card.hasValue || card.isMutedOsd
        readonly property int padX: 14
        readonly property int iconSize: 24
        readonly property int pctWidth: showPct ? 38 : 0
        readonly property int pctGap: showPct ? 10 : 0
        readonly property int barLeft: card.accentPx + padX + (card.hasIcon ? iconSize + 12 : 0)
        readonly property int barRight: card.borderPx + padX + pctWidth + pctGap

        Image {
            visible: card.icon.length > 0
            x: card.accentPx + parent.padX
            anchors.verticalCenter: parent.verticalCenter
            width: parent.iconSize
            height: parent.iconSize
            source: card.icon
            sourceSize: Qt.size(parent.iconSize * 2, parent.iconSize * 2)
            fillMode: Image.PreserveAspectFit
            asynchronous: true
            smooth: true
        }

        Text {
            visible: card.glyph.length > 0 && card.icon.length === 0
            x: card.accentPx + parent.padX
            anchors.verticalCenter: parent.verticalCenter
            width: parent.iconSize
            height: parent.iconSize
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            text: card.glyph
            font.family: card.fontFamily
            font.pixelSize: 20
            color: card.isMutedOsd ? Theme.outline
                 : card.urgency === 2 ? Theme.error
                 : (card.hasValue && card.value > 100 ? Theme.warning : Theme.foreground)
        }

        Rectangle {
            x: parent.barLeft
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(40, card.width - parent.barRight - x)
            height: 8
            radius: Config.cornerRadius
            color: Theme.alpha(Theme.foreground, 0.16)

            Rectangle {
                readonly property real pct: card.isMutedOsd ? 0 : (card.hasValue ? Math.max(0, Math.min(100, card.value)) : 0)
                width: Math.round(parent.width * pct / 100)
                height: parent.height
                radius: parent.radius
                color: card.urgency === 2 ? Theme.error
                     : (card.hasValue && card.value > 100 ? Theme.warning : Theme.primary)
                Behavior on width { NumberAnimation { duration: 100; easing.type: Easing.OutCubic } }
            }
        }

        Text {
            visible: parent.showPct
            x: card.width - card.borderPx - parent.padX - width
            anchors.verticalCenter: parent.verticalCenter
            width: parent.pctWidth
            horizontalAlignment: Text.AlignRight
            text: card.isMutedOsd ? "MUTE" : (Math.round(Math.max(0, card.value)) + "%")
            font.family: card.fontFamily
            font.pixelSize: 12
            font.weight: Font.DemiBold
            color: card.isMutedOsd ? Theme.outline
                 : card.urgency === 2 ? Theme.error
                 : (card.hasValue && card.value > 100 ? Theme.warning : Theme.alpha(Theme.foreground, 0.9))
        }
    }

    // ------------------------------------------------------------------ Standard Notification Layout
    Image {
        visible: !card.isPetiteOsd && card.icon.length > 0
        x: 25
        y: card.contentTop + Math.round((card.rowMin - card.iconBox) / 2)
        width: card.iconBox
        height: card.iconBox
        source: card.icon
        // Rasterise at 2x so SVGs stay sharp at fractional monitor scales.
        sourceSize: Qt.size(card.iconBox * 2, card.iconBox * 2)
        fillMode: Image.PreserveAspectFit
        asynchronous: true
        smooth: true
    }

    Text {
        visible: !card.isPetiteOsd && card.glyph.length > 0 && card.icon.length === 0
        x: 25
        y: card.contentTop + Math.round((card.rowMin - card.iconBox) / 2)
        width: card.iconBox
        height: card.iconBox
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        text: card.glyph
        font.family: card.fontFamily
        font.pixelSize: 42
        color: card.urgency === 2 ? Theme.error : Theme.foreground
    }

    Column {
        id: textCol
        visible: !card.isPetiteOsd
        x: card.textX
        y: card.contentTop + Math.round((card.rowHeight - height) / 2)
        width: card.width - card.borderPx - card.pad - card.textX
        spacing: 4

        Text {
            width: parent.width
            text: card.summary
            visible: text.length > 0
            textFormat: Text.PlainText
            elide: Text.ElideRight
            maximumLineCount: 1
            font.family: card.fontFamily
            font.pixelSize: card.fontPx
            font.weight: Font.DemiBold
            color: Theme.foreground
        }

        Text {
            width: parent.width
            text: card.body
            visible: text.length > 0
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            elide: Text.ElideRight
            maximumLineCount: 6
            font.family: card.fontFamily
            font.pixelSize: card.fontPx
            color: Theme.alpha(Theme.foreground, 0.85)
        }
    }

    // Progress bar for non-petite cards with a progress value (e.g. battery countdowns).
    Rectangle {
        visible: !card.isPetiteOsd && card.hasValue
        x: card.accentPx + card.pad
        y: card.contentTop + card.rowHeight + card.barGap
        width: card.width - card.borderPx - card.pad - x
        height: card.barHeight
        radius: Config.cornerRadius
        color: Theme.alpha(Theme.foreground, 0.16)

        Rectangle {
            width: Math.round(parent.width * Math.max(0, Math.min(100, card.value)) / 100)
            height: parent.height
            radius: parent.radius
            color: card.urgency === 2 ? Theme.error : Theme.primary
            Behavior on width { NumberAnimation { duration: 100; easing.type: Easing.OutCubic } }
        }
    }

    // Action buttons (swaync: .action-button). Flow wraps 3+ or long buttons cleanly.
    Flow {
        id: actionsFlow
        visible: !card.isPetiteOsd && card.hasActions
        x: card.accentPx + card.pad
        y: card.contentTop + card.rowHeight + (card.hasValue ? card.barGap + card.barHeight : 0) + 10
        width: card.width - card.borderPx - card.pad - x
        spacing: 6

        Repeater {
            model: card.actionList
            delegate: Rectangle {
                id: btn
                required property var modelData
                height: 28
                width: Math.min(actionsFlow.width, btnText.implicitWidth + 20)
                radius: Config.cornerRadius
                color: Theme.alpha(Theme.primary, btnArea.containsMouse ? 0.3 : 0.15)
                border.width: 1
                border.color: Theme.alpha(Theme.primary, 0.35)

                Text {
                    id: btnText
                    anchors.centerIn: parent
                    width: Math.min(implicitWidth, parent.width - 12)
                    elide: Text.ElideRight
                    text: btn.modelData.text
                    textFormat: Text.PlainText
                    font.family: card.fontFamily
                    font.pixelSize: card.fontPx
                    color: Theme.foreground
                }

                MouseArea {
                    id: btnArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: card.actionInvoked(btn.modelData.id)
                }
            }
        }
    }

    // Close button, only while hovered (swaync shows one too).
    Text {
        visible: !card.isPetiteOsd && hover.hovered
        z: 3
        x: card.width - card.borderPx - 8 - width
        y: card.borderPx + 6
        text: "×"
        font.family: card.fontFamily
        font.pixelSize: card.fontPx + 5
        color: Theme.alpha(Theme.foreground, closeArea.containsMouse ? 1.0 : 0.5)

        MouseArea {
            id: closeArea
            anchors.fill: parent
            anchors.margins: -6
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: card.dismissed()
        }
    }
}
