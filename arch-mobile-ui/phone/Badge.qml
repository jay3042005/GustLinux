import QtQuick
import qs.modules.common.widgets

// A white symbol on a coloured square, as in the Settings list.
Rectangle {
    id: root
    property string symbol
    property color tone: "#8e8e93"
    property real size: 30
    implicitWidth: size; implicitHeight: size
    radius: size * 0.27
    gradient: Gradient { GradientStop { position: 0; color: Qt.lighter(root.tone, 1.14) } GradientStop { position: 1; color: root.tone } }
    border { width: 0.5; color: Qt.rgba(1, 1, 1, 0.22) }
    MaterialSymbol { anchors.centerIn: parent; text: root.symbol; iconSize: root.size * 0.66; fill: 1; color: "white" }
}
