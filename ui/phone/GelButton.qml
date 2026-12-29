import QtQuick
import qs.modules.common

// A soft button of tinted glass. What is written on it goes inside.
Item {
    id: root
    property real radius: height / 2
    property color colBackground: Appearance.m3colors.m3surfaceContainerHigh
    default property alias content: inner.data
    signal clicked()
    opacity: enabled ? 1 : 0.4
    transform: Jelly { id: jelly; body: root; down: touch.pressed; finger: Qt.point(touch.mouseX, touch.mouseY) }
    Glass { anchors.fill: parent; radius: root.radius; tint: root.colBackground; shine: 0.35; glow: jelly.part; finger: jelly.finger }
    Item { id: inner; anchors.fill: parent }
    MouseArea { id: touch; anchors.fill: parent; onClicked: root.clicked() }
}
