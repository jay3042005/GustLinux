import QtQuick
import Quickshell
import Quickshell.Wayland
import qs

// Something that opens over the windows and takes the keyboard. Escape or a click beside it closes it.
// What is in it is made when it opens and thrown away again.
PanelWindow {
    id: win
    required property string name
    property real dim: 0.35
    property Component page
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "desk-" + name
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    visible: Work.open === name
    color: Qt.rgba(0, 0, 0, dim)
    // While this has the keyboard nothing on the phone gets keys or touches.
    Connections { target: Desk; enabled: win.visible; function onTouched() { Work.open = ""; } }
    MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onClicked: Work.open = "" }
    Loader { anchors.fill: parent; active: win.visible; focus: true; sourceComponent: win.page; Keys.onEscapePressed: Work.open = "" }
}
