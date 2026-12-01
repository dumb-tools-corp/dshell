import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

// Clean themed right-click popup for choosing the top bar clock format,
// replacing the clipped native QtQuick.Controls Menu.
PopupBase {
    id: root

    popupName: "clockformat"
    popupGravity: Edges.Bottom
    implicitWidth: 284
    implicitHeight: mainCol.implicitHeight + 24

    SystemClock {
        id: liveClock
        precision: SystemClock.Minutes
    }

    readonly property var dayNames: ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
    readonly property var shortDayNames: ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
    readonly property var monthNames: ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
    readonly property var shortMonthNames: ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

    function ordinal(day) {
        const mod100 = day % 100;
        if (mod100 >= 11 && mod100 <= 13) return day + "th";
        switch (day % 10) {
        case 1: return day + "st";
        case 2: return day + "nd";
        case 3: return day + "rd";
        default: return day + "th";
        }
    }

    function previewFor(fmt) {
        const now = liveClock.date;
        const h = String(now.getHours()).padStart(2, "0");
        const m = String(now.getMinutes()).padStart(2, "0");
        const time = h + ":" + m;
        const d = now.getDate();

        if (fmt === "time")
            return time;
        if (fmt === "short")
            return shortDayNames[now.getDay()] + ", " + d + " " + shortMonthNames[now.getMonth()] + " · " + time;
        if (fmt === "long")
            return dayNames[now.getDay()] + ", " + ordinal(d) + " " + monthNames[now.getMonth()] + ", " + time;
        return dayNames[now.getDay()] + " " + time;
    }

    Rectangle {
        width: parent.width
        height: parent.height
        y: Math.round((1.0 - root.animProgress) * -8)
        opacity: root.animProgress
        scale: 0.98 + 0.02 * root.animProgress
        transformOrigin: Item.Top
        color: Theme.surface
        border.color: Theme.popupBorderColor
        border.width: Theme.popupBorderWidth
        radius: Theme.popupRadius

        ColumnLayout {
            id: mainCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 12
            spacing: 8

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Text {
                    text: "󰥔"
                    font.family: Theme.fontFamily
                    font.pixelSize: 13
                    color: Theme.primary
                }
                Text {
                    text: "CLOCK FORMAT"
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    font.bold: true
                    font.letterSpacing: 0.6
                    color: Theme.on_surface_variant
                }
            }

            Divider {}

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 5

                Repeater {
                    model: [
                        { id: "time",    label: "Time only" },
                        { id: "weekday", label: "Weekday & time" },
                        { id: "short",   label: "Short date" },
                        { id: "long",    label: "Full date" }
                    ]
                    delegate: Rectangle {
                        id: opt
                        required property var modelData
                        readonly property bool selected: Config.clockFormat === modelData.id

                        Layout.fillWidth: true
                        implicitHeight: 46
                        radius: Config.cornerRadius
                        color: selected
                               ? Theme.alpha(Theme.primary, 0.14)
                               : (optMouse.containsMouse ? Theme.surface_variant : "transparent")
                        border.width: 1
                        border.color: selected ? Theme.primary : Theme.outline_variant

                        Behavior on color { ColorAnimation { duration: 100 } }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            spacing: 10

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 2

                                Text {
                                    Layout.fillWidth: true
                                    text: root.previewFor(opt.modelData.id)
                                    elide: Text.ElideRight
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeSmall
                                    font.bold: true
                                    color: opt.selected ? Theme.primary : Theme.foreground
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: opt.modelData.label
                                    elide: Text.ElideRight
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 10
                                    color: Theme.on_surface_variant
                                }
                            }

                            Text {
                                visible: opt.selected
                                text: "󰄬"
                                font.family: Theme.fontFamily
                                font.pixelSize: 14
                                font.bold: true
                                color: Theme.primary
                            }
                        }

                        MouseArea {
                            id: optMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                Config.set("clockFormat", opt.modelData.id);
                                root.dismiss();
                            }
                        }
                    }
                }
            }
        }
    }
}
