import QtQuick
import QtQuick.Layouts
import ".."

// Modular Desktop Marquee, Magnetic Snap Guides & Floating Multi-Selection Toolbar
// extracted from Desktop.qml.
Item {
    id: overlay

    anchors.fill: parent
    z: 9975

    // Rubber-band marquee state
    property bool marqueeActive: false
    property real marqueeStartX: 0
    property real marqueeStartY: 0
    property real marqueeCurX: 0
    property real marqueeCurY: 0

    // Magnetic snap guide state
    property real snapGuideX: -1
    property real snapGuideY: -1
    property string snapBadgeText: ""
    property real snapBadgeX: 0
    property real snapBadgeY: 0

    // Multi-selection & live spacing state
    property int selectedCount: 0
    property int selectedWidgetCount: 0
    property var selectionBounds: ({ x: 0, y: 0, w: 0, h: 0 })
    property bool spacingDragging: false
    property string activeSpacingAxis: "h"
    property int activeSpacingPx: 16

    signal stackRequested()
    signal distributeRequested(string axis)
    signal beginSpacingRequested(string axis)
    signal updateSpacingRequested(int px)
    signal endSpacingRequested()
    signal alignRequested(string mode)
    signal removeSelectedRequested()
    signal clearSelectionRequested()

    // 1. Rubber-band marquee selection rectangle
    Rectangle {
        visible: overlay.marqueeActive
        x: Math.min(overlay.marqueeStartX, overlay.marqueeCurX)
        y: Math.min(overlay.marqueeStartY, overlay.marqueeCurY)
        width: Math.abs(overlay.marqueeCurX - overlay.marqueeStartX)
        height: Math.abs(overlay.marqueeCurY - overlay.marqueeStartY)
        radius: Config.cornerRadius
        color: Theme.alpha(Theme.primary, 0.14)
        border.width: 1
        border.color: Theme.primary
    }

    // 2. Live magnetic snap guide lines + coordinate badge (zero cost when idle)
    Item {
        anchors.fill: parent
        z: 15
        visible: overlay.snapGuideX >= 0 || overlay.snapGuideY >= 0 || overlay.snapBadgeText.length > 0

        Rectangle {
            visible: overlay.snapGuideX >= 0
            x: Math.round(overlay.snapGuideX)
            y: 0
            width: 1
            height: parent.height
            color: Theme.alpha(Theme.primary, 0.78)
        }
        Rectangle {
            visible: overlay.snapGuideY >= 0
            x: 0
            y: Math.round(overlay.snapGuideY)
            width: parent.width
            height: 1
            color: Theme.alpha(Theme.primary, 0.78)
        }
        Rectangle {
            visible: overlay.snapBadgeText.length > 0
            x: overlay.snapBadgeX
            y: overlay.snapBadgeY
            width: snapLbl.implicitWidth + 14
            height: 20
            radius: Config.cornerRadius
            color: Theme.alpha(Theme.surface, 0.94)
            border.width: 1
            border.color: Theme.primary
            Text {
                id: snapLbl
                anchors.centerIn: parent
                text: overlay.snapBadgeText
                color: Theme.foreground
                font.family: Theme.fontFamily
                font.pixelSize: 10
                font.bold: true
            }
        }
    }

    // 3. Floating Multi-Selection Toolbar & Live Draggable Equal-Spacing Scrubber
    Rectangle {
        id: selectionBar
        visible: overlay.selectedCount >= 2 && !overlay.marqueeActive
        z: 17
        width: selRow.implicitWidth + 16
        height: 36
        x: Math.max(14, Math.min(overlay.width - width - 14, overlay.selectionBounds.x + overlay.selectionBounds.w / 2 - width / 2))
        y: {
            const topSafe = Config.barHeight + Config.barMargin + Theme.popupGapTop;
            const above = overlay.selectionBounds.y - height - 10;
            if (above >= topSafe) return above;
            return Math.min(overlay.height - height - 14, overlay.selectionBounds.y + overlay.selectionBounds.h + 10);
        }
        radius: Theme.popupRadius
        color: Theme.alpha(Theme.surface, 0.96)
        border.width: Theme.popupBorderWidth
        border.color: Theme.popupBorderColor

        RowLayout {
            id: selRow
            anchors.centerIn: parent
            spacing: 6

            // Selection count badge
            Rectangle {
                Layout.preferredWidth: cntLbl.implicitWidth + 12
                Layout.preferredHeight: 24
                radius: Config.cornerRadius
                color: Theme.alpha(Theme.primary, 0.20)
                border.width: 1; border.color: Theme.alpha(Theme.primary, 0.5)
                Text {
                    id: cntLbl; anchors.centerIn: parent
                    text: overlay.selectedCount + " selected"
                    color: Theme.primary
                    font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true
                }
            }

            // One-click Stack Selected Widgets (shown when 2+ widgets are selected)
            Rectangle {
                visible: overlay.selectedWidgetCount >= 2
                Layout.preferredWidth: stkLbl.implicitWidth + 14
                Layout.preferredHeight: 24
                radius: Config.cornerRadius
                color: stkM.containsMouse ? Theme.primary : Theme.alpha(Theme.primary, 0.16)
                border.width: 1; border.color: Theme.primary
                Text {
                    id: stkLbl; anchors.centerIn: parent
                    text: "󰓩 Stack"
                    color: stkM.containsMouse ? Theme.on_primary : Theme.primary
                    font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true
                }
                MouseArea {
                    id: stkM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: overlay.stackRequested()
                }
            }

            // One-click Equal Space Horizontal
            Rectangle {
                Layout.preferredWidth: spHLbl.implicitWidth + 14
                Layout.preferredHeight: 24
                radius: Config.cornerRadius
                color: spHM.containsMouse ? Theme.primary : Theme.surface_variant
                border.width: 1; border.color: spHM.containsMouse ? Theme.primary : Theme.outline_variant
                Text {
                    id: spHLbl; anchors.centerIn: parent
                    text: "󰘞 Space H"
                    color: spHM.containsMouse ? Theme.on_primary : Theme.foreground
                    font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true
                }
                MouseArea {
                    id: spHM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: overlay.distributeRequested("h")
                }
            }

            // One-click Equal Space Vertical
            Rectangle {
                Layout.preferredWidth: spVLbl.implicitWidth + 14
                Layout.preferredHeight: 24
                radius: Config.cornerRadius
                color: spVM.containsMouse ? Theme.primary : Theme.surface_variant
                border.width: 1; border.color: spVM.containsMouse ? Theme.primary : Theme.outline_variant
                Text {
                    id: spVLbl; anchors.centerIn: parent
                    text: "󰘟 Space V"
                    color: spVM.containsMouse ? Theme.on_primary : Theme.foreground
                    font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true
                }
                MouseArea {
                    id: spVM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: overlay.distributeRequested("v")
                }
            }

            // Live Draggable Equal-Spacing Handle (press & drag horizontally to scrub exact equal gap)
            Rectangle {
                Layout.preferredWidth: dragGapLbl.implicitWidth + 16
                Layout.preferredHeight: 24
                radius: Config.cornerRadius
                color: overlay.spacingDragging ? Theme.primary : (dragGapM.containsMouse ? Theme.alpha(Theme.primary, 0.25) : Theme.background)
                border.width: 1
                border.color: (overlay.spacingDragging || dragGapM.containsMouse) ? Theme.primary : Theme.outline

                Text {
                    id: dragGapLbl; anchors.centerIn: parent
                    text: (overlay.activeSpacingAxis === "h" ? "↔" : "↕") + " Gap " + overlay.activeSpacingPx + "px"
                    color: overlay.spacingDragging ? Theme.on_primary : Theme.foreground
                    font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true
                }

                MouseArea {
                    id: dragGapM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.SizeHorCursor
                    property real startMouseX: 0
                    property int startGap: 16
                    onPressed: (mouse) => {
                        const pt = mapToItem(overlay, mouse.x, mouse.y);
                        startMouseX = pt.x;
                        overlay.beginSpacingRequested(overlay.activeSpacingAxis);
                        startGap = overlay.activeSpacingPx;
                    }
                    onPositionChanged: (mouse) => {
                        if (!overlay.spacingDragging) return;
                        const pt = mapToItem(overlay, mouse.x, mouse.y);
                        const delta = Math.round((pt.x - startMouseX) * 0.6);
                        overlay.updateSpacingRequested(startGap + delta);
                    }
                    onReleased: overlay.endSpacingRequested()
                }
            }

            // Align Top
            Rectangle {
                Layout.preferredWidth: 24; Layout.preferredHeight: 24; radius: Config.cornerRadius
                color: alTM.containsMouse ? Theme.surface_variant : "transparent"
                border.width: 1; border.color: Theme.outline_variant
                Text { anchors.centerIn: parent; text: "󰘡"; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 12 }
                MouseArea { id: alTM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: overlay.alignRequested("top") }
            }

            // Align Left
            Rectangle {
                Layout.preferredWidth: 24; Layout.preferredHeight: 24; radius: Config.cornerRadius
                color: alLM.containsMouse ? Theme.surface_variant : "transparent"
                border.width: 1; border.color: Theme.outline_variant
                Text { anchors.centerIn: parent; text: "󰘠"; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 12 }
                MouseArea { id: alLM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: overlay.alignRequested("left") }
            }

            // Tidy Grid
            Rectangle {
                Layout.preferredWidth: 24; Layout.preferredHeight: 24; radius: Config.cornerRadius
                color: grdM.containsMouse ? Theme.surface_variant : "transparent"
                border.width: 1; border.color: Theme.outline_variant
                Text { anchors.centerIn: parent; text: "󰕰"; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: 12 }
                MouseArea { id: grdM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: overlay.alignRequested("grid") }
            }

            // Remove selected items from desktop (Delete / Backspace)
            Rectangle {
                Layout.preferredWidth: 24; Layout.preferredHeight: 24; radius: Config.cornerRadius
                color: delSelM.containsMouse ? Theme.error : Theme.alpha(Theme.error, 0.14)
                border.width: 1; border.color: delSelM.containsMouse ? Theme.error : Theme.alpha(Theme.error, 0.45)
                Text { anchors.centerIn: parent; text: "󰆴"; color: delSelM.containsMouse ? Theme.on_primary : Theme.error; font.family: Theme.fontFamily; font.pixelSize: 12 }
                MouseArea { id: delSelM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: overlay.removeSelectedRequested() }
            }

            // Clear selection
            Rectangle {
                Layout.preferredWidth: 24; Layout.preferredHeight: 24; radius: Config.cornerRadius
                color: clrSelM.containsMouse ? Theme.surface_variant : "transparent"
                border.width: 1; border.color: Theme.outline_variant
                Text { anchors.centerIn: parent; text: "✕"; color: clrSelM.containsMouse ? Theme.foreground : Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: 10 }
                MouseArea { id: clrSelM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: overlay.clearSelectionRequested() }
            }
        }
    }
}
