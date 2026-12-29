import QtQuick
import qs.modules.common
import qs.modules.common.widgets

Rectangle {
    id: root
    property var item: null
    signal tapped()
    color: Appearance.m3colors.m3surfaceContainerHigh
    MaterialSymbol { visible: pic.status !== Image.Ready; anchors.centerIn: parent; text: root.item?.v ? "movie" : "image"; iconSize: 26; color: Appearance.colors.colSubtext; opacity: 0.6 }
    Image {
        id: pic
        anchors.fill: parent
        source: Media.small(root.item)
        sourceSize: Qt.size(360, 360)
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
    }
    Rectangle {
        visible: root.item?.v ?? false
        anchors { right: parent.right; bottom: parent.bottom; margins: 5 }
        width: time.width + 10; height: 18; radius: 9; color: Qt.rgba(0, 0, 0, 0.55)
        StyledText { id: time; anchors.centerIn: parent; text: root.item?.v ? (Media.seconds(root.item) ? Media.clock(Media.seconds(root.item)) : "Video") : ""; color: "white"; font { pixelSize: 11; weight: Font.DemiBold } }
    }
    Rectangle { anchors.fill: parent; color: "black"; opacity: touch.pressed ? 0.25 : 0 }
    MouseArea { id: touch; anchors.fill: parent; onClicked: root.tapped() }
}
