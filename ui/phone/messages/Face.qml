import QtQuick
import qs.modules.common
import qs.modules.common.widgets

// A round sign for the other side: the first letter of its name, or a person.
Rectangle {
    id: root
    property var chat: null
    readonly property string letter: { const m = (chat?.name || chat?.number || "").match(/^[^\d+\s]/u); return m ? m[0].toUpperCase() : ""; }
    height: width; radius: width / 2
    gradient: Gradient { GradientStop { position: 0; color: "#a5abb9" } GradientStop { position: 1; color: "#7e8493" } }
    StyledText { visible: root.letter !== ""; anchors.centerIn: parent; text: root.letter; color: "white"; font { pixelSize: root.width * 0.46; weight: Font.DemiBold } }
    MaterialSymbol { visible: root.letter === ""; anchors.centerIn: parent; text: "person"; iconSize: root.width * 0.66; fill: 1; color: "white" }
}
