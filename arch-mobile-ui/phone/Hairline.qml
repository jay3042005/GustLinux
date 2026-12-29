import QtQuick
import qs.modules.common

// Between two lines of a group; the first line has none.
Rectangle { property real inset: 0; visible: parent.y > 0; x: inset; width: parent.width - inset + 16; height: 0.5; color: Appearance.colors.colOutlineVariant }
