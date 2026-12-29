import QtQuick
import qs
import qs.modules.common
import qs.modules.common.widgets

// Four bars and the kind of network. Without a SIM card there is nothing to show.
Row {
    id: root
    property color ink: "white"
    visible: Mobile.sim
    spacing: 4
    Item {
        width: 17; height: 12
        anchors.verticalCenter: parent.verticalCenter
        Repeater { model: 4; Rectangle { required property int index; x: index * 4.5; width: 3.200; height: 4.200 + index * 2.600; y: 12 - height; radius: 1; color: index < Mobile.status.level ? root.ink : Qt.alpha(root.ink, 0.35) } }
    }
    StyledText { anchors.verticalCenter: parent.verticalCenter; visible: text !== ""; text: Mobile.registered ? Mobile.status.type : ""; color: root.ink; font { pixelSize: 12; weight: Font.Bold } }
}
