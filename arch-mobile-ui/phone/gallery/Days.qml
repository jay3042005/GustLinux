import QtQuick
import qs
import qs.modules.common
import qs.modules.common.widgets

// Small pictures in rows of three, under the day they are from.
Item {
    id: root
    property string title
    property string empty
    property var items: []
    property bool back: false
    signal leave()
    readonly property int columns: Math.max(3, Math.floor(width / 130))
    readonly property real cell: (width - 2 * (columns - 1)) / columns
    // A row: a day (text) or the numbers of its pictures
    readonly property var rows: {
        const out = [];
        let day = "", row = null;
        items.forEach((i, n) => {
            const d = Media.day(i.t);
            if (d !== day) { day = d; out.push(d); row = null; }
            if (!row || row.length === columns) out.push(row = []);
            row.push(n);
        });
        return out;
    }
    onRowsChanged: { const y = list.contentY; list.model = rows; list.forceLayout(); list.contentY = Math.max(list.originY, Math.min(y, Math.max(list.originY, list.originY + list.contentHeight - list.height + list.bottomMargin))); }

    ListView {
        id: list
        anchors.fill: parent
        clip: true
        bottomMargin: 84
        cacheBuffer: 500
        header: Item {
            width: list.width; height: 64
            IconButton { id: arrow; visible: root.back; x: 12; y: 12; size: 40; symbol: "arrow_back"; onClicked: root.leave() }
            StyledText { x: root.back ? 64 : 18; y: 12; width: parent.width - x - 14; height: 40; elide: Text.ElideRight; text: root.title; font { family: Appearance.font.family.title; pixelSize: root.back ? 24 : 32; weight: Font.Bold } color: Appearance.m3colors.m3onBackground }
        }
        delegate: Item {
            id: line
            required property var modelData
            readonly property bool head: typeof modelData === "string"
            width: list.width; height: head ? 40 : root.cell + 2
            StyledText { visible: line.head; x: 16; anchors { bottom: parent.bottom; bottomMargin: 8 } text: line.head ? line.modelData : ""; color: Appearance.m3colors.m3onBackground; font { pixelSize: Appearance.font.pixelSize.normal; weight: Font.DemiBold } }
            Row {
                spacing: 2
                Repeater {
                    model: line.head ? [] : line.modelData
                    Thumb { required property int modelData; width: root.cell; height: root.cell; item: root.items[modelData] ?? null; onTapped: Media.open(root.items, modelData) }
                }
            }
        }
    }
    Column {
        visible: Media.known && !root.items.length
        anchors.centerIn: parent; width: parent.width - 70; spacing: 10
        MaterialSymbol { anchors.horizontalCenter: parent.horizontalCenter; text: "photo_library"; iconSize: 48; color: Appearance.colors.colSubtext }
        StyledText { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; text: root.empty; color: Appearance.colors.colSubtext }
    }
}
