import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import ".."

// Shared popup shell: placed under a bar module, takes keyboard focus, animates smoothly
// in/out (supporting both pre-loaded popups via `open` and LazyLoader popups), and dismisses
// itself when clicking anywhere outside it (or the bar).
PanelWindow {
    id: root

    property var parentBar: null
    property var anchorItem: null
    property string popupName: ""
    // Edges.Left  -> popup grows to the left of the module (right edges aligned)
    // Edges.Right -> popup grows to the right of the module (left edges aligned)
    // neither     -> centred under the module
    property int popupGravity: Edges.Bottom | Edges.Left
    // Escape closes the popup. A subclass with its own Escape behaviour (e.g. cancelling a
    // password prompt) binds this to false while that behaviour is active.
    property bool escapeCloses: true

    // For pre-loaded popups (like SettingsPopup), bind `open` to toggle visibility with
    // smooth enter/exit animations and zero lazy-load lag. LazyLoader popups leave `open: true`.
    property bool open: true
    property bool _animShown: false
    property bool _closing: false

    property real animProgress: _animShown ? 1.0 : 0.0
    Behavior on animProgress {
        NumberAnimation {
            duration: root._animShown ? 195 : 130
            easing.type: root._animShown ? Easing.OutQuint : Easing.InCubic
        }
    }

    readonly property bool isBottomBar: Config.barPosition === "bottom"

    visible: root.open || root._closing
    screen: parentBar ? parentBar.screen : null

    anchors {
        top: !root.isBottomBar
        bottom: root.isBottomBar
        left: true
    }
    margins.top: root.isBottomBar ? 0
                                  : (parentBar ? parentBar.margins.top + parentBar.height + Theme.popupGapTop
                                               : Theme.barMargin + Theme.barHeight + Theme.popupGapTop)
    margins.bottom: root.isBottomBar
                    ? (parentBar ? parentBar.margins.bottom + parentBar.height + Theme.popupGapBottom
                                 : Theme.barMargin + Theme.barHeight + Theme.popupGapBottom)
                    : 0
    margins.left: 0
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-popup"
    WlrLayershell.keyboardFocus: (root.open && root.visible) ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    Timer {
        id: closeAnimTimer
        interval: 140
        repeat: false
        onTriggered: root._closing = false
    }

    function reposition() {
        if (!anchorItem || !parentBar) return;
        const p = anchorItem.mapToItem(null, 0, 0);
        const px = p.x + parentBar.margins.left;
        const screenW = parentBar.width + parentBar.margins.left + parentBar.margins.right;
        let x;
        if (popupGravity & Edges.Left)
            x = px + anchorItem.width - implicitWidth;
        else if (popupGravity & Edges.Right)
            x = px;
        else
            x = px + anchorItem.width / 2 - implicitWidth / 2;
        const maxX = screenW - implicitWidth - Theme.popupGapRight;
        margins.left = Math.round(Math.max(Theme.popupGapLeft, Math.min(maxX, x)));
    }

    Connections {
        target: Theme
        function onPopupGapLeftChanged() { if (root.visible) root.reposition(); }
        function onPopupGapRightChanged() { if (root.visible) root.reposition(); }
    }

    onOpenChanged: {
        if (open) {
            closeAnimTimer.stop();
            _closing = false;
            reposition();
            Qt.callLater(() => { if (root.open) root._animShown = true; });
        } else {
            _animShown = false;
            _closing = true;
            closeAnimTimer.restart();
        }
    }

    onVisibleChanged: if (visible) reposition()
    onAnchorItemChanged: if (visible) reposition()
    onImplicitWidthChanged: if (visible) reposition()
    Component.onCompleted: {
        if (root.open) {
            reposition();
            Qt.callLater(() => { if (root.open) root._animShown = true; });
        }
    }

    function dismiss() {
        if (root.parentBar && root.parentBar.activePopup === root.popupName)
            root.parentBar.activePopup = "";
    }

    Shortcut {
        sequence: "Escape"
        enabled: root.open && root.visible && root.escapeCloses
        onActivated: root.dismiss()
    }

    // Clicks inside the popup or on the bar are kept; anything else clears the grab.
    HyprlandFocusGrab {
        windows: root.parentBar ? [root, root.parentBar] : [root]
        active: root.open && root.visible
        onCleared: root.dismiss()
    }
}
