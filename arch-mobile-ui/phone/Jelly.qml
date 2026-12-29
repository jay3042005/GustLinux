import QtQuick

// Makes a button soft: it swells under the finger, leans towards it and wobbles when let go.
// transform: Jelly { body: root; down: touch.pressed; finger: Qt.point(touch.mouseX, touch.mouseY) }
Scale {
    id: root
    required property Item body
    property bool down: false
    property point finger
    property real grow: 0.1                 // below zero: gives way instead
    readonly property real most: 9 / Math.max(9, body.width, body.height)   // large ones move as many points as small ones
    property real part: down ? 1 : 0
    property real leanX: down ? lean(finger.x, body.width) : 0
    property real leanY: down ? lean(finger.y, body.height) : 0
    property real time: 1
    readonly property real wave: time < 1 ? Math.min(0.1, most) * Math.exp(-4 * time) * Math.sin(17 * time) : 0
    readonly property real size: (grow < 0 ? -1 : 1) * Math.min(Math.abs(grow), most) * part
    readonly property real pull: Math.min(0.08, most) * part
    function lean(at, size) { return Math.max(-1, Math.min(1, 2 * at / Math.max(1, size) - 1)); }
    origin.x: body.width / 2 * (1 - leanX)
    origin.y: body.height / 2 * (1 - leanY)
    xScale: 1 + size + pull * (Math.abs(leanX) - 0.5 * Math.abs(leanY)) + wave
    yScale: 1 + size + pull * (Math.abs(leanY) - 0.5 * Math.abs(leanX)) - wave
    Behavior on part { Spring { duration: 340 } }
    Behavior on leanX { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
    Behavior on leanY { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
    onDownChanged: if (down) { wobble.stop(); time = 1; } else wobble.restart()
    readonly property NumberAnimation wobble: NumberAnimation { target: root; property: "time"; from: 0; to: 1; duration: 750 }
}
