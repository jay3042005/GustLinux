import QtQuick
import qs
import qs.modules.common

// An app icon. The ones in assets/icons are drawn for this phone; others sit on a plate.
ShaderEffect {
    id: root
    property string icon: ""
    property real size: Ui.tile
    readonly property bool drawn: Ui.drawn.includes(icon)
    readonly property string look: Config.options.phone.iconStyle
    implicitWidth: size; implicitHeight: size
    property var picture: pic
    property real art: pic.status !== Image.Ready ? 0 : drawn ? 1 : 0.74
    property real mode: look === "tinted" ? 1 : look === "clear" ? 2 : 0
    property color plate: Appearance.m3colors.darkmode ? "#2c2c2e" : "white"
    property color tone: Appearance.m3colors.m3primary
    fragmentShader: Qt.resolvedUrl("shaders/icon.frag.qsb")
    Image {
        id: pic
        visible: false
        width: 128; height: 128
        sourceSize: Qt.size(256, 256)
        source: root.drawn ? Qt.resolvedUrl("assets/icons/" + root.icon + ".png") : Ui.iconSource(root.icon)
        asynchronous: true; mipmap: true
    }
}
