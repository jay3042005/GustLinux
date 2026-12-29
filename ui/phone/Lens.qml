import QtQuick

// The mark of a choice. It flows to the next one like a drop: the front runs ahead, the rest follows.
Rectangle {
    id: root
    property real at            // where it belongs
    property real span
    property real tall
    property real top0
    property real head: at
    property real tail: at
    Behavior on head { Spring { duration: 320 } }
    Behavior on tail { Spring { duration: 540 } }
    readonly property real drawn: Math.abs(head - tail)
    x: Math.min(head, tail); width: span + drawn
    height: tall * (1 - 0.16 * Math.min(1, drawn / Math.max(1, span))); y: top0 + (tall - height) / 2
    radius: height / 2
}
