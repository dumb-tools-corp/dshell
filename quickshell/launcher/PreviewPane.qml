import QtQuick
import QtQuick.Layouts
import ".."

// Modular preview pane for Launcher results:
// - Streamed SSE RAG preview (`kind === "rag"`) with immediate clickable source paths
// - Image / PDF page preview (`kind === "image"`) + optional OCR excerpt
// - Scrollable text / web / snippet preview (`kind === "text"`)
// - Metadata info table + compact secondary shortcut hints
Rectangle {
    id: pane

    property var previewData: ({ kind: "none", key: "" })
    property bool showShortcuts: true

    signal sourceClicked(var source)

    color: "transparent"

    Rectangle {
        anchors.left: parent.left
        width: 1
        height: parent.height
        color: Theme.outline_variant
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        // ---- Streamed SSE RAG mode (!ask)
        ColumnLayout {
            visible: pane.previewData.kind === "rag"
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 8

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Text {
                    text: "󰚩"
                    font.family: Theme.fontFamily
                    font.pixelSize: 13
                    color: Theme.primary
                }
                Text {
                    Layout.fillWidth: true
                    text: {
                        const st = pane.previewData.status || "idle";
                        if (st === "retrieving") return "Retrieving local sources…";
                        if (st === "thinking") return "Reasoning…";
                        if (st === "streaming") return "Streaming answer…";
                        if (st === "ready") return "Grounded answer";
                        if (st === "no_context") return "No indexed context found";
                        if (st === "error") return pane.previewData.error || "RAG error";
                        return "Press Enter to stream answer";
                    }
                    elide: Text.ElideRight
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    font.bold: true
                    color: pane.previewData.status === "error" ? Theme.error : Theme.primary
                }
            }

            // Early clickable source paths rendered immediately on `event: sources`
            ColumnLayout {
                visible: Array.isArray(pane.previewData.sources) && pane.previewData.sources.length > 0
                Layout.fillWidth: true
                spacing: 4

                Text {
                    text: "SOURCES (" + (pane.previewData.sources ? pane.previewData.sources.length : 0) + ")"
                    font.family: Theme.fontFamily
                    font.pixelSize: 9
                    font.bold: true
                    font.letterSpacing: 0.5
                    color: Theme.on_surface_variant
                }

                Repeater {
                    model: Array.isArray(pane.previewData.sources) ? pane.previewData.sources.slice(0, 5) : []
                    delegate: Rectangle {
                        id: srcChip
                        required property var modelData
                        required property int index
                        Layout.fillWidth: true
                        implicitHeight: srcCol.implicitHeight + 8
                        color: srcMouse.containsMouse ? Theme.alpha(Theme.primary, 0.16) : Theme.surface_variant
                        border.width: 1
                        border.color: srcMouse.containsMouse ? Theme.primary : Theme.outline_variant

                        ColumnLayout {
                            id: srcCol
                            anchors.fill: parent
                            anchors.margins: 4
                            spacing: 1

                            Text {
                                Layout.fillWidth: true
                                text: {
                                    const s = srcChip.modelData;
                                    const id = s.id || (srcChip.index + 1);
                                    const loc = s.page ? (" · p." + s.page) : (s.line ? (" · L" + s.line) : "");
                                    return "[" + id + "] " + String(s.name || s.path || s.url || "Source") + loc;
                                }
                                elide: Text.ElideRight
                                font.family: Theme.fontFamily
                                font.pixelSize: 10
                                font.bold: true
                                color: Theme.primary
                            }
                            Text {
                                Layout.fillWidth: true
                                visible: text.length > 0
                                text: String(srcChip.modelData.path || srcChip.modelData.url || "")
                                elide: Text.ElideMiddle
                                font.family: Theme.fontFamily
                                font.pixelSize: 9
                                color: Theme.on_surface_variant
                            }
                        }

                        MouseArea {
                            id: srcMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: pane.sourceClicked(srcChip.modelData)
                        }
                    }
                }
            }

            // Streamed answer text
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                color: Theme.surface_variant
                border.width: 1
                border.color: Theme.outline_variant
                clip: true

                Flickable {
                    anchors.fill: parent
                    anchors.margins: 8
                    contentWidth: width
                    contentHeight: ragAnswerText.implicitHeight
                    boundsBehavior: Flickable.StopAtBounds
                    clip: true

                    Text {
                        id: ragAnswerText
                        width: parent.width
                        text: {
                            const ans = String(pane.previewData.answer || "");
                            if (ans.length > 0) return ans;
                            if (pane.previewData.status === "error") return String(pane.previewData.error || "");
                            if (pane.previewData.status === "retrieving" || pane.previewData.status === "thinking")
                                return "Waiting for tokens…";
                            return "Type a question after !ask and press Enter to stream a source-grounded answer.";
                        }
                        wrapMode: Text.Wrap
                        color: Theme.on_surface
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                    }
                }
            }
        }

        // ---- Image / PDF page preview
        Rectangle {
            visible: pane.previewData.kind === "image"
            Layout.fillWidth: true
            Layout.preferredHeight: pane.previewData.isPage
                ? (pane.previewData.ocrText ? 210 : 270)
                : (pane.previewData.ocrText ? 150 : 190)
            radius: 0
            color: pane.previewData.isPage ? "#f5f5f7" : Theme.surface_variant
            border.width: 1
            border.color: Theme.outline_variant
            clip: true
            Image {
                anchors.fill: parent
                anchors.margins: 4
                source: pane.previewData.kind === "image" ? String(pane.previewData.source || "") : ""
                fillMode: Image.PreserveAspectFit
                asynchronous: true
                cache: false
                sourceSize.width: 640
                sourceSize.height: 520
            }
        }

        // Optional OCR excerpt below image preview
        Rectangle {
            visible: pane.previewData.kind === "image" && !!pane.previewData.ocrText && pane.previewData.ocrText.length > 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            color: Theme.surface_variant
            border.width: 1
            border.color: Theme.outline_variant
            clip: true
            Flickable {
                anchors.fill: parent
                anchors.margins: 8
                contentWidth: width
                contentHeight: ocrTextItem.implicitHeight
                boundsBehavior: Flickable.StopAtBounds
                clip: true
                Text {
                    id: ocrTextItem
                    width: parent.width
                    text: String(pane.previewData.ocrText || "")
                    wrapMode: Text.Wrap
                    color: Theme.on_surface
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                }
            }
        }

        // ---- Scrollable text / web / snippet preview
        Rectangle {
            visible: pane.previewData.kind === "text"
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: 0
            color: Theme.surface_variant
            border.width: 1
            border.color: Theme.outline_variant
            clip: true
            Flickable {
                anchors.fill: parent
                anchors.margins: 10
                contentWidth: width
                contentHeight: bodyText.implicitHeight
                boundsBehavior: Flickable.StopAtBounds
                clip: true
                Text {
                    id: bodyText
                    width: parent.width
                    text: pane.previewData.kind === "text" ? String(pane.previewData.text || "") : ""
                    wrapMode: Text.WrapAnywhere
                    color: Theme.on_surface
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                }
            }
        }

        Item {
            visible: pane.previewData.kind !== "text"
                  && pane.previewData.kind !== "rag"
                  && !(pane.previewData.kind === "image" && !!pane.previewData.ocrText && pane.previewData.ocrText.length > 0)
            Layout.fillHeight: true
        }

        Rectangle {
            visible: pane.previewData.kind !== "rag" && Array.isArray(pane.previewData.meta) && pane.previewData.meta.length > 0
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: Theme.outline_variant
        }

        Repeater {
            model: pane.previewData.kind !== "rag" ? (pane.previewData.meta || []) : []
            delegate: RowLayout {
                required property var modelData
                Layout.fillWidth: true
                spacing: 8
                Text {
                    Layout.preferredWidth: 68
                    text: parent.modelData[0]
                    color: Theme.on_surface_variant
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                }
                Text {
                    Layout.fillWidth: true
                    text: parent.modelData[1]
                    wrapMode: Text.WrapAnywhere
                    maximumLineCount: 2
                    elide: Text.ElideRight
                    color: Theme.on_surface
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                }
            }
        }

        // Compact secondary keyboard hint strip
        Text {
            visible: pane.showShortcuts
            Layout.fillWidth: true
            text: "↵ Open · ^E nvim · ^C Path · ^Y Snippet"
            elide: Text.ElideRight
            font.family: Theme.fontFamily
            font.pixelSize: 9
            color: Theme.on_surface_variant
        }
    }
}
