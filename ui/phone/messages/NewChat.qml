import QtQuick
import qs
import qs.modules.common
import qs.modules.common.widgets

// A text to a new number. While typing, conversations that fit are offered.
Rectangle {
    id: root
    color: Appearance.m3colors.m3background
    MouseArea { anchors.fill: parent }
    Connections { target: Texts; function onWritingChanged() { if (Texts.writing) { to.text = ""; line.text = ""; later.start(); } else to.leave(); } }
    Component.onCompleted: if (Texts.writing) later.start()
    Timer { id: later; interval: 450; onTriggered: to.take() }
    IconButton { id: back; x: 12; y: 10; symbol: "chevron_left"; onClicked: Texts.writing = false }
    StyledText { anchors { horizontalCenter: parent.horizontalCenter; verticalCenter: back.verticalCenter } text: "New Message"; color: Appearance.m3colors.m3onBackground; font { pixelSize: Appearance.font.pixelSize.large; weight: Font.DemiBold } }
    Field { id: to; y: 68; x: 12; width: parent.width - 24; single: true; hint: "To: phone number"; hints: Qt.ImhDialableCharactersOnly; onAccepted: line.take(); onTextChanged: Texts.problem = "" }
    ListView {
        id: list
        anchors { top: to.bottom; topMargin: 8; left: parent.left; right: parent.right; bottom: line.top }
        clip: true
        model: { const t = to.text.trim().toLowerCase(); return Texts.chats.filter(c => !t || (c.name + " " + c.number).toLowerCase().includes(t) || (t.replace(/\D/g, "").length > 3 && c.peer.includes(t.replace(/\D/g, "").replace(/^(0|63)/, "")))); }
        delegate: Item {
            id: row
            required property var modelData
            width: list.width; height: 58
            Face { x: 18; y: 9; width: 40; chat: row.modelData }
            StyledText { x: 70; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 86; elide: Text.ElideRight; text: Texts.title(row.modelData); color: Appearance.m3colors.m3onBackground }
            MouseArea { anchors.fill: parent; onClicked: Texts.open(row.modelData.peer) }
        }
    }
    Compose { id: line; anchors { left: parent.left; right: parent.right; bottom: parent.bottom } ready: to.text.replace(/\D/g, "").length > 1; onSend: t => { Texts.send(to.text, t); } }
}
