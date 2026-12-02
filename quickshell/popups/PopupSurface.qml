import QtQuick
import ".."

// Animated popup surface card shared across all bar popups and the Control Center.
// Supports smooth GPU-only height transitions inside a fixed-size transparent PanelWindow
// so content changes never trigger Wayland layer-surface resize jitter.
Rectangle {
    id: root

    property real animProgress: 1.0
    property int slideOffset: 0
    property real minScale: 0.975
    property bool alignBottom: Config.barPosition === "bottom"
    property int origin: alignBottom ? Item.Bottom : Item.Top
    property int surfaceHeight: -1
    property bool animateHeight: false

    width: parent ? parent.width : 0
    height: surfaceHeight >= 0 ? surfaceHeight : (parent ? parent.height : 0)
    Behavior on height {
        enabled: root.animateHeight
        NumberAnimation {
            duration: 210
            easing.type: Easing.OutQuint
        }
    }

    y: Math.round((alignBottom && parent ? (parent.height - height) : 0) + (1.0 - animProgress) * (alignBottom ? -slideOffset : slideOffset))
    opacity: animProgress
    scale: minScale + (1.0 - minScale) * animProgress
    transformOrigin: origin
    color: Theme.surface
    border.color: Theme.popupBorderColor
    border.width: Theme.popupBorderWidth
    radius: Theme.popupRadius
}
