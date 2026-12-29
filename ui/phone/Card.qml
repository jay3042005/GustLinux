import QtQuick
import qs.modules.common

// The picture of an app on a card with round corners. Without a picture it shows the icon.
ShaderEffect {
    id: root
    property rect at
    property real whole             // width of the screen
    property var app
    property var sheet              // the picture, for its size
    property var picture
    property bool has: false
    property real k: 1              // 1: as large as the screen
    property real flat: 0           // 1: as in the recent apps, without room for the status bar
    x: at.x; y: at.y; width: at.width; height: at.height
    readonly property real part: at.width / Math.max(1, whole)
    property real radius: Math.min((16 + 24 * k) * (1 - Math.max(0, Math.min(1, (k - 0.93) / 0.07))) * (1 - flat) + 36 * flat, width / 2, height / 2)
    property real begin: 32 * part * (1 - flat)
    property size size: Qt.size(width, height)
    property size area: Qt.size(Math.max(1, (sheet?.width ?? 1) * part), Math.max(1, (sheet?.height ?? 1) * part))
    property color fill: Appearance.m3colors.m3background
    fragmentShader: Qt.resolvedUrl("shaders/card.frag.qsb")
    Item {
        anchors.fill: parent
        visible: !root.has
        scale: 0.4 + 0.6 * root.k
        Tile { anchors.centerIn: parent; size: 104; icon: root.app?.icon ?? "" }
    }
}
