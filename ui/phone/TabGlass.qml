import QtQuick
import qs.modules.common
import qs.modules.common.widgets

// The floating row of tabs: [id, symbol, label]. A lens slides to the chosen one.
Glass {
    id: root
    property var tabs: []
    property string current
    property var dots: ({})         // id: number on it
    signal picked(string id)
    readonly property real cell: (width - 8) / Math.max(1, tabs.length)
    anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 14; bottomMargin: 6 }
    height: 60; radius: 30; solid: 0.9; z: 5
    // The list fades out behind it.
    Rectangle { z: -1; x: -14; y: -34; width: parent.width + 28; height: 104; gradient: Gradient { GradientStop { position: 0; color: Qt.alpha(Appearance.m3colors.m3background, 0) } GradientStop { position: 0.55; color: Qt.alpha(Appearance.m3colors.m3background, 0.92) } GradientStop { position: 1; color: Appearance.m3colors.m3background } } }
    MouseArea { anchors.fill: parent }
    Lens { at: 4 + root.cell * Math.max(0, root.tabs.findIndex(t => t[0] === root.current)); span: root.cell; top0: 4; tall: 52; color: Qt.alpha(root.ink, 0.12) }
    Row {
        x: 4; y: 4
        Repeater {
            model: root.tabs
            Item {
                id: tab
                required property var modelData
                readonly property bool on: root.current === modelData[0]
                readonly property color ink: on ? Appearance.colors.colPrimary : root.ink
                width: root.cell; height: 52
                transform: Jelly { body: tab; down: touch.pressed; finger: Qt.point(touch.mouseX, touch.mouseY) }
                MaterialSymbol { anchors.horizontalCenter: parent.horizontalCenter; y: 6; text: tab.modelData[1]; iconSize: 25; fill: 1; color: tab.ink }
                StyledText { anchors.horizontalCenter: parent.horizontalCenter; y: 33; text: tab.modelData[2]; color: tab.ink; font { pixelSize: 10; weight: Font.DemiBold } }
                Rectangle { visible: (root.dots[tab.modelData[0]] ?? 0) > 0; x: parent.width / 2 + 6; y: 3; width: 17; height: 17; radius: 9; color: Appearance.colors.colError; StyledText { anchors.centerIn: parent; text: root.dots[tab.modelData[0]] ?? ""; color: "white"; font { pixelSize: 10; weight: Font.Bold } } }
                MouseArea { id: touch; anchors.fill: parent; onClicked: root.picked(tab.modelData[0]) }
            }
        }
    }
}
