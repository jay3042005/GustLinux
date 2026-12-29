import QtQuick
import qs
import qs.modules.common
import qs.modules.common.widgets

// One line of the settings list, opens a page.
Item {
    id: root
    property string symbol
    property string name
    property string status
    property string page
    property color tone: "#8e8e93"
    signal opened()
    onOpened: Ui.settingsPage = page
    width: parent.width
    height: 52
    Rectangle { x: -16; width: parent.width + 32; height: parent.height; radius: 24; color: Appearance.m3colors.m3onSurface; opacity: tap.pressed ? 0.10 : 0; Behavior on opacity { NumberAnimation { duration: 120 } } }
    Hairline { inset: 44 }
    Badge { anchors.verticalCenter: parent.verticalCenter; symbol: root.symbol; tone: root.tone }
    StyledText { id: word; x: 44; anchors.verticalCenter: parent.verticalCenter; text: root.name; color: Appearance.m3colors.m3onSurface; font.pixelSize: Appearance.font.pixelSize.normal }
    StyledText { anchors { left: word.right; leftMargin: 10; right: arrow.left; rightMargin: 2; verticalCenter: parent.verticalCenter } horizontalAlignment: Text.AlignRight; elide: Text.ElideRight; text: root.status; color: Appearance.colors.colSubtext; font.pixelSize: Appearance.font.pixelSize.small }
    MaterialSymbol { id: arrow; anchors { right: parent.right; rightMargin: -6; verticalCenter: parent.verticalCenter } text: "chevron_right"; iconSize: 22; color: Appearance.colors.colSubtext; opacity: 0.7 }
    MouseArea { id: tap; anchors { fill: parent; leftMargin: -16; rightMargin: -16 } onClicked: root.opened() }
}
