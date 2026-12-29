import QtQuick
import qs.modules.common
import qs.modules.common.widgets

// A number with a name.
Rectangle {
    id: root
    property alias icon: badge.symbol
    property alias tone: badge.tone
    property string value
    property string label
    implicitHeight: 92
    radius: 24
    color: Appearance.m3colors.m3surfaceContainerLow
    Badge { id: badge; x: 14; y: 13; size: 28 }
    StyledText { anchors { right: parent.right; rightMargin: 14; verticalCenter: badge.verticalCenter } text: root.value; color: Appearance.m3colors.m3onSurface; font { pixelSize: Appearance.font.pixelSize.huge; weight: Font.DemiBold } }
    StyledText { x: 14; anchors { bottom: parent.bottom; bottomMargin: 12 } text: root.label; color: Appearance.colors.colSubtext; font { pixelSize: Appearance.font.pixelSize.smallie; weight: Font.Medium } }
}
