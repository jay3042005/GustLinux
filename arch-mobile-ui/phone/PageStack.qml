import QtQuick
import qs.modules.common

// A page that glides in from the right over a list, which moves away a little underneath.
// The left edge pulls the page back.
Item {
    id: root
    property bool open: false
    property alias page: sheet.sourceComponent
    property alias ready: sheet.active
    property Item under
    signal back()
    readonly property real k: Math.max(0, Math.min(1, go - pull / Math.max(1, width)))
    property real go: open ? 1 : 0
    property real pull: 0
    Behavior on go { Glide { duration: 420 } }
    anchors.fill: parent
    Binding { target: root.under; property: "x"; value: -root.k * root.width * 0.28 }
    Rectangle { anchors.fill: parent; visible: opacity > 0; color: "black"; opacity: 0.22 * root.k }
    Loader { id: sheet; visible: root.k > 0; width: root.width; height: root.height; x: (1 - root.k) * root.width }
    MouseArea {
        visible: root.open
        width: 24; height: parent.height
        preventStealing: true
        property var last: [0, 0]
        property bool away
        onPressed: { give.stop(); away = false; }
        onPositionChanged: e => { const x = mapToItem(root, e.x, 0).x; away = x > last[0]; last = [x, Date.now()]; root.pull = Math.max(0, x); }
        onReleased: { if (root.pull > root.width * 0.3 && away) root.back(); give.start(); }
        onCanceled: give.start()
        NumberAnimation { id: give; target: root; property: "pull"; to: 0; duration: 320; easing.type: Easing.OutCubic }
    }
}
