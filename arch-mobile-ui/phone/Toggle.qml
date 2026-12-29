import QtQuick
import qs.modules.common.widgets

// A round shortcut. Off: glass. On: white with a coloured symbol, or full colour when strong.
Item {
    id: root
    property string symbol
    property bool toggled: false
    property bool strong: false
    property color tone: "#0a84ff"
    property string word            // instead of the symbol
    property bool holds: false      // holding does something else
    signal switched()
    signal held()
    transform: Jelly { id: jelly; body: root; grow: 0.12; down: touch.pressed; finger: Qt.point(touch.mouseX, touch.mouseY) }
    Glass { anchors.fill: parent; radius: height / 2; dark: true; solid: 0.12; shine: 0.6; glow: jelly.part; finger: jelly.finger; visible: !root.strong; opacity: 1 - lit.opacity }
    Rectangle { anchors.fill: parent; radius: height / 2; visible: root.strong; color: Qt.rgba(1, 1, 1, 0.18) }
    Rectangle {
        id: lit
        anchors.fill: parent; radius: height / 2
        color: root.strong ? root.tone : "white"
        opacity: root.toggled ? 1 : 0
        scale: root.toggled ? 1 : 0.6
        Behavior on opacity { NumberAnimation { duration: 180 } }
        Behavior on scale { Spring {} }
    }
    StyledText { anchors.centerIn: parent; text: root.word; color: "white"; font { pixelSize: root.width * 0.4; weight: Font.DemiBold } }
    MaterialSymbol { visible: root.word === ""; anchors.centerIn: parent; text: root.symbol; iconSize: root.width * (root.strong ? 0.5 : 0.42); fill: 1; color: root.toggled && !root.strong ? root.tone : "white" }
    MouseArea { id: touch; anchors.fill: parent; onClicked: root.switched(); onPressAndHold: e => { e.accepted = root.holds; if (root.holds) root.held(); } }
}
