import QtQuick
import QtQuick.Shapes

// Progress of an app being installed. Below 0 it waits: a short piece runs around.
Item {
    id: root
    property real value: -1
    property color color: "white"
    property real line: 3
    property int glide: 400
    readonly property bool waits: value < 0
    property real shown: waits ? 25 : Math.max(2, value)
    Behavior on shown { NumberAnimation { duration: root.glide; easing.type: Easing.OutCubic } }
    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        id: shape
        RotationAnimation on rotation { running: root.waits && root.visible; from: 0; to: 360; duration: 1100; loops: Animation.Infinite; onRunningChanged: if (!running) shape.rotation = 0; }
        ShapePath {
            strokeColor: Qt.alpha(root.color, 0.3); strokeWidth: root.line; fillColor: "transparent"
            PathAngleArc { centerX: root.width / 2; centerY: root.height / 2; radiusX: (root.width - root.line) / 2; radiusY: radiusX; startAngle: 0; sweepAngle: 360 }
        }
        ShapePath {
            strokeColor: root.color; strokeWidth: root.line; fillColor: "transparent"; capStyle: ShapePath.RoundCap
            PathAngleArc { centerX: root.width / 2; centerY: root.height / 2; radiusX: (root.width - root.line) / 2; radiusY: radiusX; startAngle: -90; sweepAngle: 3.6 * root.shown }
        }
    }
}
