import QtQuick
import qs.modules.common
import qs.modules.common.widgets

// A group of lines on one card, with a small title above and an explanation below.
Column {
    id: root
    property string title
    property string footer
    default property alias inside: col.data
    width: parent?.width ?? 0
    spacing: 7
    StyledText { visible: root.title !== ""; leftPadding: 16; text: root.title; color: Appearance.colors.colSubtext; font { pixelSize: Appearance.font.pixelSize.small; weight: Font.DemiBold } }
    Rectangle {
        width: parent.width; height: col.height
        radius: 24
        color: Appearance.m3colors.m3surfaceContainerLow
        Column { id: col; anchors { left: parent.left; right: parent.right; margins: 16 } }
    }
    StyledText { visible: root.footer !== ""; x: 16; width: parent.width - 32; wrapMode: Text.Wrap; text: root.footer; color: Appearance.colors.colSubtext; font.pixelSize: Appearance.font.pixelSize.smallie }
}
