import QtQuick
import qs
import qs.modules.common
import qs.modules.common.widgets

// One app in a list of the store.
Item {
    id: root
    required property var app
    property bool last: false
    height: 74
    MouseArea { id: tap; anchors.fill: parent; onClicked: Store.page = root.app.id }
    Rectangle { anchors.fill: parent; radius: Appearance.rounding.normal; color: Appearance.colors.colLayer2; opacity: tap.pressed ? 1 : 0 }
    Tile { id: pic; x: 4; anchors.verticalCenter: parent.verticalCenter; size: 54; icon: root.app.icon }
    Column {
        anchors { left: pic.right; leftMargin: 12; right: get.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
        StyledText { width: parent.width; elide: Text.ElideRight; text: root.app.name; color: Appearance.m3colors.m3onSurface; font { pixelSize: Appearance.font.pixelSize.normal; weight: Font.Medium } }
        StyledText { width: parent.width; elide: Text.ElideRight; text: root.app.sum; color: Appearance.colors.colSubtext; font.pixelSize: Appearance.font.pixelSize.smaller }
        Row {
            visible: root.app.fit; spacing: 3
            MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; text: "smartphone"; iconSize: 12; color: Appearance.colors.colPrimary }
            StyledText { text: "Fits your phone"; color: Appearance.colors.colPrimary; font.pixelSize: 10 }
        }
    }
    GetButton { id: get; app: root.app; anchors { right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter } }
    Rectangle { visible: !root.last; anchors { left: pic.right; leftMargin: 12; right: parent.right; bottom: parent.bottom } height: 1; color: Appearance.colors.colOutlineVariant; opacity: 0.4 }
}
