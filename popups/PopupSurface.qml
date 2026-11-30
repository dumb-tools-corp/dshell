import QtQuick
import ".."

// Animated popup surface card shared across all bar popups and the Control Center.
Rectangle {
    id: root

    property real animProgress: 1.0
    property int slideOffset: -8
    property real minScale: 0.98
    property int origin: Item.Top

    width: parent ? parent.width : 0
    height: parent ? parent.height : 0
    y: Math.round((1.0 - animProgress) * slideOffset)
    opacity: animProgress
    scale: minScale + (1.0 - minScale) * animProgress
    transformOrigin: origin
    color: Theme.surface
    border.color: Theme.outline_variant
    border.width: 1
    radius: Theme.popupRadius
}
