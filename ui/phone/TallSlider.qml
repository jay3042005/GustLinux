import QtQuick
import Quickshell.Widgets
import qs.modules.common.widgets

// The upright sliders of the control center. Pulled past an end they stretch.
Item {
    id: root
    property real value: 0
    property string symbol
    property real radius: 30
    property alias touchable: touch.enabled
    signal moved(real value)
    readonly property real part: Math.max(0, Math.min(1, value))
    property real over: 0
    Behavior on over { enabled: !touch.pressed; Spring {} }
    transform: Scale { origin.x: root.width / 2; origin.y: root.over > 0 ? root.height : 0; yScale: 1 + 0.09 * Math.abs(root.over); xScale: 1 - 0.05 * Math.abs(root.over) }
    ClippingRectangle {
        anchors.fill: parent
        radius: root.radius
        color: "transparent"
        Rectangle { anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: parent.height * root.part; color: "white"; opacity: 0.95 }
        MaterialSymbol { anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: root.width * 0.24 } text: root.symbol; iconSize: root.width * 0.40; fill: 1; color: root.part > 0.22 ? "#6d6d73" : "white" }
    }
    MouseArea {
        id: touch
        anchors.fill: parent
        preventStealing: true
        property real fromY
        property real was
        onPressed: e => { fromY = e.y; was = root.part; }
        onPositionChanged: e => { const v = was + (fromY - e.y) / root.height; root.over = Math.max(-1, Math.min(1, v < 0 ? v : v > 1 ? v - 1 : 0)); root.moved(Math.max(0, Math.min(1, v))); }
        onReleased: root.over = 0
        onCanceled: root.over = 0
    }
}
