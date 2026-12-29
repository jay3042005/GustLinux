import QtQuick
import Quickshell
import Quickshell.Widgets
import qs
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets

// Pull down on the home screen: search the apps.
Item {
    id: root
    signal held(var app)
    anchors.fill: parent
    visible: Ui.drawer > 0
    opacity: Math.min(1, Ui.drawer * 1.4)
    onVisibleChanged: if (visible) { search.forceActiveFocus(); Ui.keyboard("show"); } else { search.text = ""; search.focus = false; }

    readonly property string term: search.text.trim().toLowerCase()
    readonly property var found: term ? Ui.apps.filter(a => (a.name + " " + a.genericName).toLowerCase().includes(term)) : Ui.suggested
    MouseArea {
        anchors.fill: parent
        property real from
        onPressed: e => from = e.y
        onReleased: e => { if (Math.abs(e.y - from) < 10 || from - e.y > 40) Ui.closeSearch(); }
    }

    Item {
        anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: 42 }
        height: parent.height
        transform: Translate { y: -50 * (1 - Ui.drawer) }
        Glass {
            id: field
            anchors { top: parent.top; left: parent.left; right: parent.right; margins: 16; topMargin: 0 }
            height: 50; radius: 25; solid: 0.35
            MaterialSymbol { x: 15; anchors.verticalCenter: parent.verticalCenter; text: "search"; iconSize: 22; color: field.ink; opacity: 0.8 }
            TextInput {
                id: search
                anchors { fill: parent; leftMargin: 46; rightMargin: 50 }
                verticalAlignment: Text.AlignVCenter
                color: field.ink
                selectionColor: Appearance.colors.colPrimary
                font { family: Appearance.font.family.main; pixelSize: Appearance.font.pixelSize.normal }
                clip: true
                TapHandler { gesturePolicy: TapHandler.DragThreshold; onTapped: Ui.keyboard("show") }
                onAccepted: if (root.term && root.found.length) Ui.launch(root.found[0])
                StyledText { anchors.verticalCenter: parent.verticalCenter; visible: !search.text; text: "Search"; color: field.ink; opacity: 0.6; font.pixelSize: Appearance.font.pixelSize.normal }
            }
            IconButton { size: 40; anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter } symbol: "close"; ink: field.ink; colBackground: "transparent"; onClicked: if (search.text) search.text = ""; else Ui.closeSearch() }
        }
        Glass {
            id: box
            anchors { top: field.bottom; topMargin: 12; left: parent.left; right: parent.right; margins: 16 }
            visible: root.found.length > 0
            readonly property int columns: Math.max(1, Math.floor((width - 8) / (Ui.tile + 12)))
            height: Math.min(Math.max(1, Math.min(3, Math.floor((root.height * 0.6 - 150) / results.cellHeight))), Math.ceil(root.found.length / columns)) * results.cellHeight + 44
            radius: 32; solid: 0.2
            StyledText { x: 18; y: 12; text: root.term ? "Apps" : "Suggestions"; color: box.ink; opacity: 0.7; font { pixelSize: Appearance.font.pixelSize.smallie; weight: Font.Medium } }
            GridView {
                id: results
                x: 4; y: 40; width: parent.width - 8; height: parent.height - 44
                cellWidth: Math.floor(width / box.columns); cellHeight: Ui.tile + 36
                clip: true
                model: root.found
                onModelChanged: positionViewAtBeginning()
                delegate: AppIcon {
                    required property var modelData
                    width: results.cellWidth; height: results.cellHeight
                    app: modelData; onWallpaper: box.ink == "#ffffff"; onHeld: root.held(app)
                }
            }
        }
        StyledText { visible: !root.found.length; anchors { top: field.bottom; topMargin: 40; horizontalCenter: parent.horizontalCenter } text: "No Results"; color: "white" }
    }
}
