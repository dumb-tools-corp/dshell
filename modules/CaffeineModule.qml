import QtQuick
import ".."

BarIconModule {
    glyph: Caffeine.active ? "󰅶" : "󰛊"
    glyphColor: Caffeine.active ? fgColor : mutedColor
    onIsHoveredChanged: if (isHovered) Caffeine.refresh()
    onClicked: {
        if (parentBar) parentBar.activePopup = "";
        Caffeine.toggle();
    }
}
