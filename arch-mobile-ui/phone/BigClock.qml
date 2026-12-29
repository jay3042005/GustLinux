import QtQuick
import qs.services
import qs.modules.common.widgets

// Date over a large time: lock screen and notifications.
Column {
    id: root
    property real size: 96
    spacing: -size * 0.10
    StyledText { anchors.horizontalCenter: parent.horizontalCenter; text: Qt.formatDate(DateTime.clock.date, "dddd, d MMMM"); color: "white"; opacity: 0.92; font { pixelSize: 20; weight: Font.DemiBold } }
    StyledText { anchors.horizontalCenter: parent.horizontalCenter; text: DateTime.shortTime; color: Qt.rgba(1, 1, 1, 0.86); renderType: Text.QtRendering; font { pixelSize: root.size; weight: Font.DemiBold; letterSpacing: -root.size * 0.03; variableAxes: ({ "wght": 620, "opsz": 32 }) } }
}
