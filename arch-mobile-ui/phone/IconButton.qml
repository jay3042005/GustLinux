import QtQuick
import qs.modules.common
import qs.modules.common.widgets

// A round button.
Item {
    id: root
    property string symbol
    property real size: 44
    property bool toggled: false
    property color ink: toggled ? Appearance.colors.colOnPrimary : Appearance.m3colors.m3onSurface
    property color colBackground: Appearance.m3colors.darkmode ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(1, 1, 1, 0.9)
    signal clicked()
    implicitWidth: size; implicitHeight: size
    transform: Jelly { id: jelly; body: root; grow: 0.14; down: touch.pressed; finger: Qt.point(touch.mouseX - 4, touch.mouseY - 4) }
    Glass { anchors.fill: parent; visible: tint.a > 0; glow: jelly.part; finger: jelly.finger; radius: height / 2; tint: root.toggled ? Appearance.colors.colPrimary : root.colBackground; shine: 0.5 }
    MaterialSymbol { anchors.centerIn: parent; text: root.symbol; iconSize: root.size * 0.55; fill: root.toggled ? 1 : 0; color: root.ink }
    MouseArea { id: touch; anchors { fill: parent; margins: -4 } onClicked: root.clicked() }
}
