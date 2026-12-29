import QtQuick
import Quickshell
import Quickshell.Wayland
import qs
import qs.modules.common
import qs.modules.common.widgets

// A tab on the top edge of the on-screen keyboard that puts it away. The keyboard has no key for that.
PanelWindow {
    id: win
    screen: Ui.screen
    anchors { bottom: true; right: true }
    margins.right: 8
    implicitWidth: 60; implicitHeight: 34
    exclusiveZone: 0                // stands on the keyboard, which keeps its place free
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "phone-keyboard-hide"
    color: "transparent"
    visible: Ui.keyboardUp && Power.on
    Rectangle {
        anchors.fill: parent
        topLeftRadius: 14; topRightRadius: 14
        color: Appearance.m3colors.darkmode ? "#2c2c2e" : "#d1d3d9"
        opacity: touch.pressed ? 0.7 : 1
        MaterialSymbol { anchors.centerIn: parent; text: "keyboard_hide"; iconSize: 24; color: Appearance.m3colors.darkmode ? "white" : "#1c1c1e" }
    }
    MouseArea { id: touch; anchors.fill: parent; onClicked: Ui.keyboard("hide") }
}
