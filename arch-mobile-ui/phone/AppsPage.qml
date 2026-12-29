import QtQuick
import qs
import qs.modules.common
import qs.modules.common.widgets

// Settings > Apps: every app with its size.
Column {
    id: root
    property var info: ({})
    signal picked(string id)
    readonly property var apps: Ui.apps.filter(a => !a.pending)
    width: parent?.width ?? 0
    spacing: 20
    Section {
        footer: root.apps.length + " apps. Get more in the App Store."
        Repeater {
            model: root.apps.map(a => a.id) // ids, not the apps: the entry of an app that is removed is deleted
            Item {
                id: line
                required property string modelData
                readonly property var app: Ui.byId.get(modelData) ?? null
                readonly property var about: root.info[modelData] ?? ({})
                width: parent.width; height: 60
                Rectangle { x: -16; width: parent.width + 32; height: parent.height; radius: 24; color: Appearance.m3colors.m3onSurface; opacity: tap.pressed ? 0.10 : 0; Behavior on opacity { NumberAnimation { duration: 120 } } }
                Hairline { inset: 54 }
                Tile { id: pic; anchors.verticalCenter: parent.verticalCenter; size: 40; icon: line.app?.icon ?? "" }
                StyledText { anchors { left: pic.right; leftMargin: 14; right: size.left; rightMargin: 8; verticalCenter: parent.verticalCenter } elide: Text.ElideRight; text: line.app?.name ?? ""; color: Appearance.m3colors.m3onSurface; font.pixelSize: Appearance.font.pixelSize.normal }
                StyledText { id: size; anchors { right: arrow.left; rightMargin: 2; verticalCenter: parent.verticalCenter } text: line.about.size ? Store.size(line.about.size + (line.about.data ?? 0)) : ""; color: Appearance.colors.colSubtext; font.pixelSize: Appearance.font.pixelSize.small }
                MaterialSymbol { id: arrow; anchors { right: parent.right; rightMargin: -6; verticalCenter: parent.verticalCenter } text: "chevron_right"; iconSize: 22; color: Appearance.colors.colSubtext; opacity: 0.7 }
                MouseArea { id: tap; anchors { fill: parent; leftMargin: -16; rightMargin: -16 } onClicked: root.picked(line.modelData) }
            }
        }
    }
}
