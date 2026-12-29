import QtQuick
import qs.modules.common
import qs.modules.common.widgets

// A thin line with a knob that turns into a drop of glass under the finger.
Item {
    id: root
    property real value: 0
    property real from: 0
    property string low      // symbols at the ends
    property string high
    readonly property alias pressed: touch.pressed
    signal moved(real value)
    width: parent?.width ?? 0; height: 48
    readonly property real begin: low ? 34 : 2
    readonly property real run: width - begin - (high ? 34 : 2)
    readonly property real part: Math.max(0, Math.min(1, value))
    MaterialSymbol { visible: root.low !== ""; anchors.verticalCenter: parent.verticalCenter; x: 2; text: root.low; iconSize: 20; fill: 1; color: Appearance.colors.colSubtext }
    MaterialSymbol { visible: root.high !== ""; anchors { verticalCenter: parent.verticalCenter; right: parent.right; rightMargin: 2 } text: root.high; iconSize: 22; fill: 1; color: Appearance.colors.colSubtext }
    Rectangle { x: root.begin; anchors.verticalCenter: parent.verticalCenter; width: root.run; height: 6; radius: 3; color: Appearance.m3colors.m3surfaceContainerHighest }
    Rectangle { x: root.begin; anchors.verticalCenter: parent.verticalCenter; width: root.run * root.part; height: 6; radius: 3; color: Appearance.colors.colPrimary }
    Rectangle {
        x: root.begin + (root.run - width) * root.part
        anchors.verticalCenter: parent.verticalCenter
        width: 38; height: 24; radius: 12
        color: Qt.rgba(1, 1, 1, touch.pressed ? 0.35 : 1)
        border { width: touch.pressed ? 1 : 0.5; color: touch.pressed ? Qt.rgba(1, 1, 1, 0.8) : Qt.rgba(0, 0, 0, 0.15) }
        scale: touch.pressed ? 1.35 : 1
        Behavior on scale { Spring {} }
        Behavior on color { ColorAnimation { duration: 150 } }
    }
    MouseArea {
        id: touch
        anchors.fill: parent
        preventStealing: true
        function go(x) { root.moved(Math.max(root.from, Math.min(1, (x - root.begin - 19) / (root.run - 38)))); }
        onPressed: e => go(e.x)
        onPositionChanged: e => go(e.x)
    }
}
