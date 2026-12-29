import QtQuick
import qs.modules.common
import qs.modules.common.widgets

// Every folder with pictures or videos is an album; the newest is on its cover.
GridView {
    id: root
    signal picked(string folder)
    readonly property var folders: {
        const found = new Map();
        for (const i of Media.items) { const f = Media.folderOf(i), a = found.get(f); if (a) a.n++; else found.set(f, { f: f, n: 1, cover: i }); }
        return [...found.values()];
    }
    leftMargin: 14; rightMargin: 4; bottomMargin: 84
    clip: true
    readonly property int columns: Math.max(2, Math.floor(width / 200))
    cellWidth: Math.floor((width - 18) / columns); cellHeight: cellWidth + 38
    model: folders
    header: Item { width: root.width; height: 64; StyledText { x: 4; y: 12; height: 40; text: "Albums"; font { family: Appearance.font.family.title; pixelSize: 32; weight: Font.Bold } color: Appearance.m3colors.m3onBackground } }
    delegate: Item {
        id: album
        required property var modelData
        width: root.cellWidth; height: root.cellHeight
        Thumb { id: cover; width: parent.width - 10; height: width; item: album.modelData.cover; onTapped: root.picked(album.modelData.f) }
        StyledText { anchors { top: cover.bottom; topMargin: 4 } width: cover.width; elide: Text.ElideRight; text: Media.nameOf(album.modelData.f); color: Appearance.m3colors.m3onBackground; font { pixelSize: Appearance.font.pixelSize.small; weight: Font.DemiBold } }
        StyledText { anchors { top: cover.bottom; topMargin: 21 } text: album.modelData.n; color: Appearance.colors.colSubtext; font.pixelSize: Appearance.font.pixelSize.smallie }
    }
}
