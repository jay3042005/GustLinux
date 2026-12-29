import QtQuick
import qs
import qs.modules.common
import qs.modules.common.widgets

// One app of the home server: picture, name, state, and a switch or a chevron.
Rectangle {
    id: root
    required property var app
    property string symbol: ""       // instead of a picture
    property bool first
    property bool last
    property bool switched: true
    property string status: Server.say(app)
    readonly property bool busy: Server.job.running && Server.jobId === app.id
    width: parent?.width ?? 0
    height: 70
    topLeftRadius: first ? 24 : 0
    topRightRadius: topLeftRadius
    bottomLeftRadius: last ? 24 : 0
    bottomRightRadius: bottomLeftRadius
    color: tap.pressed ? Appearance.m3colors.m3surfaceContainerHighest : Appearance.m3colors.m3surfaceContainerLow
    Rectangle { visible: !root.first; x: 70; width: parent.width - 70; height: 0.5; color: Appearance.colors.colOutlineVariant }
    MouseArea { id: tap; anchors.fill: parent; onClicked: Server.page = root.app.id }
    ServerIcon { id: pic; x: 12; anchors.verticalCenter: parent.verticalCenter; size: 46; app: root.app; symbol: root.symbol }
    Column {
        anchors { left: pic.right; leftMargin: 12; right: parent.right; rightMargin: root.switched ? 84 : 44; verticalCenter: parent.verticalCenter }
        StyledText { width: parent.width; elide: Text.ElideRight; text: root.app.name; color: Appearance.m3colors.m3onSurface; font { pixelSize: Appearance.font.pixelSize.normal; weight: Font.Medium } }
        Row {
            width: parent.width; spacing: 5
            Rectangle { id: dot; visible: root.switched; anchors.verticalCenter: parent.verticalCenter; width: 7; height: 7; radius: 4; color: !root.app.enabled || !Server.up ? Appearance.colors.colSubtext : root.app.state === "running" ? "#22a565" : "#e0942a" }
            StyledText { width: parent.width - (dot.visible ? 12 : 0); elide: Text.ElideRight; text: root.status; color: Appearance.colors.colSubtext; font.pixelSize: Appearance.font.pixelSize.smaller }
        }
    }
    IosSwitch { visible: root.switched && !root.busy && Server.up; anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter } checked: Server.isOn(root.app) }
    MouseArea { visible: root.switched && !root.busy && Server.up; anchors { right: parent.right; top: parent.top; bottom: parent.bottom } width: 84; onClicked: Server.flip(root.app) }
    Ring { visible: root.busy; width: 28; height: 28; anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter } color: Appearance.colors.colPrimary; value: Server.job.percent }
    MaterialSymbol { visible: !root.switched && !root.busy; anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter } text: "chevron_right"; iconSize: 20; color: Appearance.colors.colSubtext }
}
