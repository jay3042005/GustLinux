import QtQuick
import qs
import qs.modules.common
import qs.modules.common.widgets

// All conversations, the newest first. Holding one offers to delete it.
Item {
    id: root
    property string asking: ""
    ListView {
        id: list
        anchors.fill: parent
        clip: true
        bottomMargin: 96
        model: Texts.chats
        header: Column {
            width: list.width; topPadding: 12; bottomPadding: 6
            StyledText { x: 18; height: 46; text: "Messages"; font { family: Appearance.font.family.title; pixelSize: 32; weight: Font.Bold } color: Appearance.m3colors.m3onBackground }
            StyledText { visible: text !== ""; x: 18; width: parent.width - 36; wrapMode: Text.Wrap; bottomPadding: 8; text: Texts.trouble ? Texts.trouble + (Texts.status.modem === "off" ? ". Turn it on in Settings." : "") : ""; color: Appearance.colors.colError; font.pixelSize: Appearance.font.pixelSize.small }
        }
        delegate: Item {
            id: row
            required property var modelData
            required property int index
            readonly property bool open: root.asking === modelData.peer
            width: list.width; height: 78 + (open ? 54 : 0)
            clip: true
            Behavior on height { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
            Rectangle { width: parent.width; height: 78; color: Appearance.m3colors.m3onSurface; opacity: tap.pressed ? 0.07 : 0; Behavior on opacity { NumberAnimation { duration: 120 } } }
            Rectangle { visible: row.index > 0; x: 82; width: parent.width - 82; height: 0.5; color: Appearance.colors.colOutlineVariant }
            Rectangle { visible: row.modelData.unread > 0; x: 7; y: 34; width: 10; height: 10; radius: 5; color: "#0a84ff" }
            Face { x: 22; y: 15; width: 48; chat: row.modelData }
            StyledText { x: 82; y: 13; width: at.x - x - 8; elide: Text.ElideRight; text: Texts.title(row.modelData); color: Appearance.m3colors.m3onBackground; font { pixelSize: Appearance.font.pixelSize.normal; weight: Font.DemiBold } }
            StyledText { id: at; anchors { right: parent.right; rightMargin: 16 } y: 15; readonly property string day: Texts.day(row.modelData.time); text: day === "Today" ? Texts.clock(row.modelData.time) : day; color: Appearance.colors.colSubtext; font.pixelSize: Appearance.font.pixelSize.smallie }
            StyledText {
                x: 82; y: 34; width: parent.width - 98; height: 38; wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight; textFormat: Text.PlainText
                text: row.modelData.state === "failed" ? "Not sent" : row.modelData.text
                color: row.modelData.state === "failed" ? Appearance.colors.colError : Appearance.colors.colSubtext
                font.pixelSize: Appearance.font.pixelSize.small
            }
            MouseArea { id: tap; width: parent.width; height: 78; onClicked: { if (root.asking) root.asking = ""; else Texts.open(row.modelData.peer); } onPressAndHold: root.asking = row.modelData.peer }
            Row {
                y: 80; x: 82; spacing: 8; visible: row.height > 80
                component Answer: Rectangle { id: a; property string word; property color ink; signal tapped(); width: w.width + 34; height: 40; radius: 20; color: Appearance.m3colors.m3surfaceContainerHigh; StyledText { id: w; anchors.centerIn: parent; text: a.word; color: a.ink; font.weight: Font.DemiBold } MouseArea { anchors.fill: parent; onClicked: a.tapped() } }
                Answer { word: "Delete All"; ink: Appearance.colors.colError; onTapped: { Texts.tell({ do: "remove", peer: row.modelData.peer }); root.asking = ""; } }
                Answer { word: "Cancel"; ink: Appearance.m3colors.m3onSurface; onTapped: root.asking = "" }
            }
        }
    }
    Column {
        visible: Texts.known && !Texts.chats.length
        anchors.centerIn: parent; width: parent.width - 70; spacing: 10
        MaterialSymbol { anchors.horizontalCenter: parent.horizontalCenter; text: "chat_bubble"; iconSize: 48; color: Appearance.colors.colSubtext }
        StyledText { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; text: "No messages yet"; color: Appearance.colors.colSubtext }
    }
    IconButton { anchors { right: parent.right; bottom: parent.bottom; rightMargin: 20; bottomMargin: 26 } size: 56; symbol: "edit_square"; ink: "white"; colBackground: "#34c759"; onClicked: { Texts.problem = ""; Texts.writing = true; } }
}
