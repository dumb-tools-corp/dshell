import QtQuick
import ".."

BarIconModule {
    glyph: Caffeine.active ? "󰅶" : "󰛊"
    glyphColor: Caffeine.active ? fgColor : mutedColor
    tooltipText: Caffeine.active ? "Caffeine: Active (Sleep inhibited)" : "Caffeine: Off"
    onIsHoveredChanged: if (isHovered) Caffeine.refresh()
    onClicked: {
        if (parentBar) parentBar.activePopup = "";
        Caffeine.toggle();
    }
}
