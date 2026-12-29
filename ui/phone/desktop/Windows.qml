import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import qs
import qs.modules.common.widgets

// All windows of the five desktops, one picture each.
Over {
    name: "windows"; dim: 0.6
    page: FocusScope {
        id: root
        readonly property var all: Work.windows.slice().sort((a, b) => a.workspace.id - b.workspace.id)
        property int chosen: Math.max(0, all.indexOf(Work.front))
        readonly property int columns: Math.max(1, Math.ceil(Math.sqrt(all.length)))
        readonly property int lines: Math.max(1, Math.ceil(all.length / columns))
        focus: true
        Keys.onPressed: e => {
            const n = all.length, step = { [Qt.Key_Tab]: 1, [Qt.Key_Right]: 1, [Qt.Key_Backtab]: -1, [Qt.Key_Left]: -1, [Qt.Key_Down]: columns, [Qt.Key_Up]: -columns }[e.key];
            if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) { if (all[chosen]) Work.focus(all[chosen]); }
            else if (step && n) { const to = chosen + step; chosen = Math.abs(step) === 1 ? (to + n) % n : to >= 0 && to < n ? to : chosen; }
            else return;
            e.accepted = true;
        }
        StyledText { anchors.centerIn: parent; visible: !root.all.length; text: "No Windows"; color: "white"; opacity: 0.7; font.pixelSize: 18 }
        Grid {
            id: grid
            anchors.centerIn: parent
            columns: root.columns; spacing: 26
            readonly property real cellWidth: Math.min(560, (root.width - 100) / root.columns - spacing)
            readonly property real cellHeight: Math.min(cellWidth * 0.62, (root.height - 100) / root.lines - spacing - 34)
            Repeater {
                model: ScriptModel { values: root.all }
                Item {
                    id: card
                    required property var modelData
                    required property int index
                    readonly property bool chosen: root.chosen === index
                    width: grid.cellWidth; height: grid.cellHeight + 34
                    ClippingRectangle {
                        id: shot
                        anchors { horizontalCenter: parent.horizontalCenter; bottom: title.top; bottomMargin: 8 }
                        width: view.hasContent ? view.width : parent.width * 0.7; height: view.hasContent ? view.height : grid.cellHeight * 0.8
                        radius: 12; color: "#2c2c2e"
                        ScreencopyView { id: view; anchors.centerIn: parent; captureSource: card.modelData.wayland; live: false; constraintSize: Qt.size(grid.cellWidth, grid.cellHeight) }
                        Tile { anchors.centerIn: parent; visible: !view.hasContent; size: 64; icon: Ui.entry(card.modelData)?.icon ?? "" }
                    }
                    Rectangle { anchors { fill: shot; margins: -4 } visible: card.chosen; radius: 16; color: "transparent"; border { width: 3; color: "white" } }
                    Row {
                        id: title
                        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom }
                        height: 26; spacing: 8
                        Tile { size: 24; icon: Ui.entry(card.modelData)?.icon ?? "" }
                        StyledText { anchors.verticalCenter: parent.verticalCenter; width: Math.min(implicitWidth, grid.cellWidth - 80); elide: Text.ElideRight; text: card.modelData.title; color: "white"; font { pixelSize: 13; weight: Font.Medium } }
                    }
                    MouseArea { anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.LeftButton | Qt.MiddleButton; onPositionChanged: root.chosen = card.index; onClicked: e => { if (e.button === Qt.MiddleButton) Work.close(card.modelData); else Work.focus(card.modelData); } }
                    IconButton { anchors { right: shot.right; top: shot.top; margins: 6 } visible: card.chosen; size: 28; symbol: "close"; ink: "white"; colBackground: Qt.rgba(0, 0, 0, 0.6); onClicked: Work.close(card.modelData) }
                }
            }
        }
    }
}
