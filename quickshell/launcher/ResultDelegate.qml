import QtQuick
import QtQuick.Layouts
import ".."

// Reusable list row delegate for Launcher results (apps, commands, dsearch files,
// OCR/PDF hits, web captures, calendar events, clipboard, dmenu).
Item {
    id: row

    required property var modelData
    required property int index
    required property int selectedIndex
    required property bool showSectionHeader
    required property var highlightFn
    required property var iconSrcFn

    signal hovered(int rowIndex)
    signal activated(var item)
    signal contextRequested(int rowIndex)

    readonly property bool cur: index === selectedIndex

    height: (showSectionHeader ? 24 : 0) + 52

    Text {
        visible: row.showSectionHeader
        x: 8
        y: 6
        text: row.modelData.section || ""
        font.family: Theme.fontFamily
        font.pixelSize: 10
        font.bold: true
        font.letterSpacing: 0.5
        color: Theme.on_surface_variant
    }

    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 52
        radius: 0
        color: row.cur ? Theme.alpha(Theme.primary, 0.14) : "transparent"
        border.width: row.cur ? 1 : 0
        border.color: Theme.alpha(Theme.primary, 0.50)

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 12
            spacing: 12

            Item {
                Layout.preferredWidth: 30
                Layout.preferredHeight: 30

                readonly property string swatchHex: row.modelData.swatchColor ? String(row.modelData.swatchColor) : ""
                readonly property string resolvedIcon: (!swatchHex && row.modelData.icon)
                    ? row.iconSrcFn(row.modelData.icon, row.modelData.iconFb)
                    : ""
                readonly property bool showImage: resolvedIcon !== "" && iconImg.status !== Image.Error

                // Inline color swatch preview for Clipboard #HEX / rgb() entries
                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 2
                    visible: parent.swatchHex !== ""
                    radius: Config.cornerRadius
                    color: parent.swatchHex !== "" ? parent.swatchHex : "transparent"
                    border.width: 1
                    border.color: row.cur ? Theme.primary : Theme.outline
                }

                Rectangle {
                    anchors.fill: parent
                    visible: parent.swatchHex === "" && !parent.showImage
                    radius: 0
                    color: row.cur ? Theme.alpha(Theme.primary, 0.20) : Theme.surface_variant
                    border.width: 1
                    border.color: Theme.outline_variant
                    Text {
                        anchors.centerIn: parent
                        text: row.modelData.glyph && row.modelData.glyph !== "" ? row.modelData.glyph : "󰈔"
                        font.family: Theme.fontFamily
                        font.pixelSize: 16
                        color: row.cur ? Theme.primary : Theme.on_surface_variant
                    }
                }
                Image {
                    id: iconImg
                    anchors.fill: parent
                    visible: parent.swatchHex === "" && parent.showImage
                    source: parent.resolvedIcon
                    sourceSize.width: 64
                    sourceSize.height: 64
                    fillMode: Image.PreserveAspectFit
                    asynchronous: true
                    smooth: true
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1

                Text {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 18
                    textFormat: Text.StyledText
                    text: row.highlightFn(row.modelData.title || "", row.modelData.hits || [], String(Theme.primary))
                    wrapMode: Text.NoWrap
                    elide: Text.ElideRight
                    maximumLineCount: 1
                    color: Theme.on_surface
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize
                }
                Text {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 16
                    visible: text !== ""
                    text: row.modelData.subtitle || ""
                    wrapMode: Text.NoWrap
                    maximumLineCount: 1
                    elide: Text.ElideMiddle
                    color: Theme.on_surface_variant
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                }
            }

            Text {
                visible: !!row.modelData.pinned
                text: "󰐃"
                color: Theme.primary
                font.family: Theme.fontFamily
                font.pixelSize: 11
            }

            Text {
                visible: !!row.modelData.badge && row.modelData.badge !== "" && !row.cur
                text: row.modelData.badge || ""
                color: {
                    const b = String(row.modelData.badge || "");
                    return (b === "Phrase" || b === "RAG" || b.indexOf("Match") === 0 || b.indexOf("Vision") === 0)
                        ? Theme.primary : Theme.on_surface_variant;
                }
                font.family: Theme.fontFamily
                font.pixelSize: 10
            }

            Rectangle {
                visible: row.cur
                Layout.preferredWidth: 22
                Layout.preferredHeight: 20
                radius: 0
                color: Theme.alpha(Theme.foreground, 0.10)
                border.width: 1
                border.color: Theme.outline_variant
                Text {
                    anchors.centerIn: parent
                    text: "↵"
                    font.pixelSize: 12
                    color: Theme.on_surface_variant
                }
            }
        }

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onPositionChanged: row.hovered(row.index)
            onClicked: (m) => {
                row.hovered(row.index);
                if (m.button === Qt.RightButton) row.contextRequested(row.index);
                else row.activated(row.modelData);
            }
        }
    }
}
