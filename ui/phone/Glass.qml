import QtQuick
import qs.modules.common

// A pane of glass. With a Frost it shows the wallpaper behind it, without one it is a clear film.
// How much one sees through it is set in Settings (phone.glass: 0 clear .. 1 tinted).
ShaderEffect {
    id: root
    property var frost: null
    property real solid: 0          // for text over anything: never clearer than this
    property bool dark: Appearance.m3colors.darkmode
    readonly property real amount: Config.options.phone.glass
    readonly property real cover: solid + (1 - solid) * (0.10 + 0.72 * amount)
    // What is written on the glass
    readonly property color ink: dark || cover < 0.5 ? "white" : "black"
    property real radius: 26
    property real shine: 0.75
    property point finger           // light under a finger, 0 .. 1
    property real glow: 0
    property point at: Qt.point(x, y)
    property color tint: dark ? Qt.rgba(0.09, 0.09, 0.11, cover) : Qt.rgba(0.97, 0.97, 0.98, cover)
    property size size: Qt.size(width, height)
    property size area: frost ? Qt.size(frost.width, frost.height) : Qt.size(1, 1)
    property real clear: Math.max(0, 0.6 - 1.2 * amount)
    property var soft: frost?.soft ?? null
    property var sharp: frost?.sharp ?? null
    fragmentShader: Qt.resolvedUrl(frost ? "shaders/glass.frag.qsb" : "shaders/film.frag.qsb")
}
