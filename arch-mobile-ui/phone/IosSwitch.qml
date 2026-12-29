import QtQuick
import qs.modules.common

Rectangle {
    id: root
    property bool checked: false
    property real held: 0            // 1: under a finger
    Behavior on held { Spring {} }
    implicitWidth: 60; implicitHeight: 28
    radius: height / 2
    color: checked ? "#34c759" : Appearance.m3colors.darkmode ? "#39393d" : "#dcdce1"
    Behavior on color { ColorAnimation { duration: 220 } }
    // The knob stretches on its way, like a drop.
    Rectangle {
        property real at: root.checked ? 1 : 0
        Behavior on at { Spring {} }
        readonly property real way: 1 - Math.abs(2 * Math.max(0, Math.min(1, at)) - 1)
        width: 36 + 8 * way + 5 * root.held; height: 24 - 2.5 * way + 2 * root.held; radius: height / 2
        anchors.verticalCenter: parent.verticalCenter
        x: 2 + at * (root.width - 4 - width)
        color: "white"
        border { width: 0.5; color: Qt.rgba(0, 0, 0, 0.12) }
    }
}
