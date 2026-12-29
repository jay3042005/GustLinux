import QtQuick
import qs.modules.common
import qs.modules.common.widgets

// A line with a switch.
Item {
    id: root
    property string text
    property string icon
    property color tone: "#8e8e93"
    property bool checked
    signal toggled()
    width: parent.width
    height: 52
    Hairline { inset: root.icon ? 44 : 0 }
    Badge { id: sym; visible: root.icon !== ""; anchors.verticalCenter: parent.verticalCenter; symbol: root.icon; tone: root.tone }
    StyledText { anchors { left: parent.left; leftMargin: root.icon ? 44 : 0; right: knob.left; rightMargin: 8; verticalCenter: parent.verticalCenter } elide: Text.ElideRight; text: root.text; color: Appearance.m3colors.m3onSurface; font.pixelSize: Appearance.font.pixelSize.normal }
    IosSwitch { id: knob; anchors { right: parent.right; verticalCenter: parent.verticalCenter } checked: root.checked; held: touch.pressed ? 1 : 0 }
    MouseArea { id: touch; anchors.fill: parent; onClicked: root.toggled() }
}
