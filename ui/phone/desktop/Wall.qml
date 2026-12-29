import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.modules.common

PanelWindow {
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Background
    WlrLayershell.namespace: "desk-wall"
    color: "black"
    Image {
        anchors.fill: parent
        source: "file://" + Config.options.background.wallpaperPath
        sourceSize.width: parent.width
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
    }
    MouseArea { anchors.fill: parent; acceptedButtons: Qt.RightButton; onClicked: Work.settings("style") }
}
