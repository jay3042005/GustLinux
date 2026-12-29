import QtQuick
import qs.modules.common
import qs.modules.common.widgets

Item {
    property alias name: left.text
    property alias value: right.text
    width: parent.width
    height: Math.max(48, right.height + 22)
    Hairline {}
    StyledText { id: left; anchors.verticalCenter: parent.verticalCenter; color: Appearance.m3colors.m3onSurface; font.pixelSize: Appearance.font.pixelSize.normal }
    StyledText { id: right; anchors { right: parent.right; left: left.right; leftMargin: 14; verticalCenter: parent.verticalCenter } horizontalAlignment: Text.AlignRight; wrapMode: Text.Wrap; color: Appearance.colors.colSubtext; font.pixelSize: Appearance.font.pixelSize.normal }
}
