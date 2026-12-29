import QtQuick
import qs.modules.common

// Two pictures of the wallpaper for the glass of one window: a soft one and a sharp one. They are drawn
// once, not on every frame, which is why the glass costs next to nothing. Windows cannot share them.
Item {
    id: root
    anchors.fill: parent
    readonly property alias soft: soft
    readonly property alias sharp: sharp
    component Pic: Image { width: root.width; height: root.height; source: "file://" + Config.options.background.wallpaperPath; fillMode: Image.PreserveAspectCrop; asynchronous: true }
    Pic { id: small; sourceSize: Qt.size(16, 36) }
    Pic { id: big; sourceSize: Qt.size(360, 800) }
    ShaderEffectSource { id: dots; visible: false; sourceItem: small; hideSource: true; textureSize: Qt.size(16, 36); smooth: true }
    ShaderEffect { id: up; anchors.fill: parent; property var tiny: dots; property size cells: Qt.size(16, 36); fragmentShader: Qt.resolvedUrl("shaders/soft.frag.qsb") }
    ShaderEffectSource { id: soft; visible: false; sourceItem: up; hideSource: true; textureSize: Qt.size(180, 400); smooth: true }
    ShaderEffectSource { id: sharp; visible: false; sourceItem: big; hideSource: true; textureSize: Qt.size(360, 800); smooth: true }
}
