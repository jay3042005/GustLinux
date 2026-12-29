import QtQuick
import qs
import qs.modules.common
import qs.modules.common.widgets

Over {
    name: "apps"
    page: FocusScope {
        id: root
        focus: true
        readonly property string term: search.text.trim().toLowerCase()
        // Names that begin with it come first.
        readonly property var found: {
            if (!term) return Ui.apps;
            const rank = a => a.name.toLowerCase().startsWith(term) ? 0 : a.name.toLowerCase().includes(term) ? 1 : (a.genericName + " " + (a.keywords ?? []).join(" ")).toLowerCase().includes(term) ? 2 : 3;
            return Ui.apps.filter(a => rank(a) < 3).sort((a, b) => rank(a) - rank(b));
        }
        Glass {
            id: box
            anchors.centerIn: parent
            width: Math.min(760, parent.width - 80); height: Math.min(520, parent.height - 130)
            radius: 28; solid: 0.8
            MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }
            MaterialSymbol { x: 22; y: 17; text: "search"; iconSize: 24; color: box.ink; opacity: 0.7 }
            TextInput {
                id: search
                x: 58; y: 0; width: parent.width - 80; height: 58
                focus: true; clip: true
                verticalAlignment: Text.AlignVCenter
                color: box.ink; selectionColor: Appearance.colors.colPrimary
                font { family: Appearance.font.family.main; pixelSize: 19 }
                onTextChanged: grid.currentIndex = 0
                onAccepted: grid.pick()
                Keys.onPressed: e => {
                    const n = grid.count, step = { [Qt.Key_Down]: grid.columns, [Qt.Key_Up]: -grid.columns, [Qt.Key_Tab]: 1, [Qt.Key_Backtab]: -1, [Qt.Key_Right]: search.text ? 0 : 1, [Qt.Key_Left]: search.text ? 0 : -1 }[e.key] ?? 0;
                    if (!step || !n) return;
                    e.accepted = true;
                    const to = grid.currentIndex + step;
                    if (Math.abs(step) === 1) grid.currentIndex = (to + n) % n;
                    else if (to >= 0) grid.currentIndex = Math.min(to, n - 1);
                }
                StyledText { anchors.verticalCenter: parent.verticalCenter; visible: !search.text; text: "Search"; color: box.ink; opacity: 0.5; font.pixelSize: 19 }
            }
            Rectangle { y: 58; width: parent.width; height: 1; color: box.ink; opacity: 0.12 }
            GridView {
                id: grid
                readonly property int columns: Math.max(1, Math.floor(width / 104))
                function pick() { const a = root.found[currentIndex]; if (a) Work.start(a.id); }
                anchors { fill: parent; margins: 14; topMargin: 68 }
                cellWidth: Math.floor(width / columns); cellHeight: 98
                clip: true; reuseItems: true
                boundsBehavior: Flickable.StopAtBounds
                highlightMoveDuration: 0
                highlight: Rectangle { radius: 16; color: box.ink; opacity: 0.13 }
                model: root.found
                delegate: Item {
                    id: cell
                    required property var modelData
                    required property int index
                    width: grid.cellWidth; height: grid.cellHeight
                    Tile { anchors.horizontalCenter: parent.horizontalCenter; y: 12; size: 52; icon: cell.modelData?.icon ?? "" }
                    StyledText { x: 4; y: 70; width: parent.width - 8; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight; text: cell.modelData?.name ?? ""; color: box.ink; font.pixelSize: 12 }
                    MouseArea { anchors.fill: parent; hoverEnabled: true; onPositionChanged: grid.currentIndex = cell.index; onClicked: { grid.currentIndex = cell.index; grid.pick(); } }
                }
            }
            StyledText { anchors.centerIn: parent; visible: !root.found.length; text: "No Results"; color: box.ink; opacity: 0.6 }
        }
    }
}
