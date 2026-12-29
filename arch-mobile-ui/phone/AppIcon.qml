import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import qs
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets

Item {
    id: root
    required property var app
    property bool label: true
    property bool onWallpaper: false
    property int tile: Ui.tile
    signal held()
    readonly property bool coming: root.app?.pending ?? false // being installed
    readonly property real job: Store.jobs[root.app?.key ?? ""] ?? -1
    implicitWidth: 78
    implicitHeight: label ? tile + 26 : tile

    Item {
        id: box
        readonly property real size: root.tile
        width: size; height: size
        anchors.horizontalCenter: parent.horizontalCenter
        transform: Jelly { body: box; grow: -0.1; down: touch.pressed; finger: Qt.point(touch.mouseX - box.x, touch.mouseY) }
        Tile {
            id: art
            size: root.tile
            opacity: Ui.zoom?.shown && Ui.zoom.app?.id === root.app?.id ? 0 : root.coming ? 0.45 : 1
            Behavior on opacity { enabled: root.coming; NumberAnimation { duration: 300 } }
            icon: root.app?.icon ?? ""
        }
        // Pressed icons get darker
        Rectangle { anchors.fill: parent; radius: box.size * 0.27; color: "black"; opacity: touch.pressed && art.opacity > 0 ? 0.28 : 0; Behavior on opacity { NumberAnimation { duration: 120 } } }
        Ring { visible: root.coming; anchors.centerIn: parent; width: root.tile * 0.62; height: width; line: 4; value: root.job }
    }
    // New texts
    Rectangle {
        readonly property int count: root.app?.id === "phone-messages" ? Mobile.unread : 0
        visible: count > 0
        x: box.x + box.width - width + 7; y: -7
        width: Math.max(22, n.implicitWidth + 12); height: 22; radius: 11; color: "#ff3b30"
        StyledText { id: n; anchors.centerIn: parent; text: parent.count; color: "white"; font { pixelSize: 13; weight: Font.DemiBold } }
    }
    StyledText {
        visible: root.label
        anchors { top: box.bottom; topMargin: 5; left: parent.left; right: parent.right; leftMargin: 2; rightMargin: 2 }
        horizontalAlignment: Text.AlignHCenter
        elide: Text.ElideRight
        text: root.coming ? (root.job < 0 ? "Waiting…" : root.job < 100 ? "Loading…" : "Installing…") : root.app?.name ?? ""
        font { pixelSize: Appearance.font.pixelSize.smaller - (root.tile < 54 ? 1 : 0); weight: Font.Medium }
        color: root.onWallpaper ? "white" : Appearance.m3colors.m3onSurface
        style: root.onWallpaper ? Text.Raised : Text.Normal
        styleColor: Appearance.colors.colShadow
    }
    MouseArea { id: touch; anchors.fill: parent; onClicked: { const a = box.mapToItem(null, 0, 0), b = box.mapToItem(null, box.size, box.size); Ui.launch(root.app, Qt.rect(a.x, a.y, b.x - a.x, b.y - a.y)); } onPressAndHold: root.held() }
}
