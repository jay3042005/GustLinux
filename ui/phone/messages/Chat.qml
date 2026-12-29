import QtQuick
import Quickshell
import qs
import qs.modules.common
import qs.modules.common.widgets

// One conversation. Holding a message offers to copy or delete it.
Rectangle {
    id: root
    color: Appearance.m3colors.m3background
    property int held: 0        // number of the message whose choices are shown
    property bool naming: false
    MouseArea { anchors.fill: parent }
    Connections { target: Texts; function onPeerChanged() { root.held = 0; root.naming = false; Texts.problem = ""; if (Texts.peer) line.text = ""; else line.leave(); } }

    ListView {
        id: list
        anchors { top: parent.top; bottom: line.top; left: parent.left; right: parent.right }
        topMargin: 76; bottomMargin: 6
        clip: true
        // Newest first and from the bottom up: it opens at the end and stays there.
        verticalLayoutDirection: ListView.BottomToTop
        model: ScriptModel { objectProp: "id"; values: Texts.messages.slice().reverse() }
        delegate: Item {
            id: row
            required property var modelData
            required property int index
            readonly property var before: Texts.messages[Texts.messages.length - 2 - index] ?? null
            readonly property bool mine: modelData.box === "out"
            readonly property bool gap: !before || modelData.time - before.time > 3600
            readonly property bool open: root.held === modelData.id
            width: list.width; height: all.height
            Column {
                id: all
                width: parent.width; topPadding: row.gap ? 14 : row.before.box === row.modelData.box ? 2 : 9
                StyledText { visible: row.gap; width: parent.width; horizontalAlignment: Text.AlignHCenter; bottomPadding: 8; text: Texts.day(row.modelData.time) + " " + Texts.clock(row.modelData.time); color: Appearance.colors.colSubtext; font { pixelSize: 12; weight: Font.Medium } }
                Rectangle {
                    x: row.mine ? parent.width - width - 14 : 14
                    width: word.width + 28; height: word.height + 18; radius: 19
                    color: row.mine ? "#34c759" : Appearance.m3colors.m3surfaceContainerHigh
                    opacity: row.modelData.state === "sending" ? 0.6 : 1
                    StyledText {
                        id: word
                        x: 14; y: 9; width: Math.min(implicitWidth, row.width * 0.74 - 28)
                        wrapMode: Text.Wrap; textFormat: Text.PlainText
                        text: row.modelData.text
                        color: row.mine ? "white" : Appearance.m3colors.m3onSurface
                        font.pixelSize: Appearance.font.pixelSize.normal
                    }
                    MouseArea { anchors.fill: parent; onClicked: root.held = 0; onPressAndHold: root.held = row.open ? 0 : row.modelData.id }
                }
                StyledText {
                    visible: text !== ""
                    x: 18; width: parent.width - 36; horizontalAlignment: row.mine ? Text.AlignRight : Text.AlignLeft; wrapMode: Text.Wrap; topPadding: 3
                    text: row.modelData.state === "failed" ? "Not sent. " + row.modelData.problem : row.modelData.state === "sending" ? "Sending…" : row.open ? Texts.day(row.modelData.time) + " " + Texts.clock(row.modelData.time) + (row.mine ? ", sent" : "") : ""
                    color: row.modelData.state === "failed" ? Appearance.colors.colError : Appearance.colors.colSubtext; font.pixelSize: 12
                }
                Row {
                    visible: row.open || row.modelData.state === "failed"
                    x: row.mine ? parent.width - width - 14 : 14
                    topPadding: 6; bottomPadding: 6; spacing: 8
                    component Answer: Rectangle { id: a; property string word; property color ink: Appearance.colors.colPrimary; signal tapped(); width: w.width + 28; height: 36; radius: 18; color: Appearance.m3colors.m3surfaceContainerHigh; StyledText { id: w; anchors.centerIn: parent; text: a.word; color: a.ink; font { weight: Font.DemiBold; pixelSize: Appearance.font.pixelSize.small } } MouseArea { anchors.fill: parent; onClicked: { a.tapped(); root.held = 0; } } }
                    Answer { visible: row.modelData.state === "failed"; word: "Try Again"; onTapped: Texts.tell({ do: "again", id: row.modelData.id }) }
                    Answer { visible: row.open; word: "Copy"; onTapped: Quickshell.clipboardText = row.modelData.text }
                    Answer { visible: row.open; word: "Delete"; ink: Appearance.colors.colError; onTapped: Texts.tell({ do: "remove", id: row.modelData.id }) }
                }
            }
        }
    }
    Rectangle { width: parent.width; height: 84; gradient: Gradient { GradientStop { position: 0.75; color: Appearance.m3colors.m3background } GradientStop { position: 1; color: Qt.alpha(Appearance.m3colors.m3background, 0) } } }
    IconButton { id: back; x: 12; y: 10; symbol: "chevron_left"; onClicked: Texts.close() }
    // The name: a tap gives the number one.
    Item {
        visible: !root.naming
        anchors { left: back.right; right: parent.right; rightMargin: 56 } y: 6; height: 54
        Column {
            anchors.centerIn: parent
            StyledText { anchors.horizontalCenter: parent.horizontalCenter; width: Math.min(implicitWidth, 230); elide: Text.ElideRight; text: Texts.title(Texts.chat); color: Appearance.m3colors.m3onBackground; font { pixelSize: Appearance.font.pixelSize.large; weight: Font.DemiBold } }
            StyledText { anchors.horizontalCenter: parent.horizontalCenter; text: Texts.chat?.name ? Texts.pretty(Texts.chat.number) : "Add name"; color: Texts.chat?.name ? Appearance.colors.colSubtext : Appearance.colors.colPrimary; font.pixelSize: 12 }
        }
        MouseArea { anchors.fill: parent; onClicked: { root.naming = true; name.text = Texts.chat?.name ?? ""; name.take(); } }
    }
    Field {
        id: name
        visible: root.naming
        anchors { left: back.right; leftMargin: 10; right: parent.right; rightMargin: 12 } y: 11
        single: true; hint: "Name"; pad: 46
        onAccepted: { Texts.tell({ do: "name", peer: Texts.shown, name: text }); root.naming = false; leave(); }
        IconButton { anchors { right: parent.right; rightMargin: 2; verticalCenter: parent.verticalCenter } size: 36; symbol: "check"; colBackground: "transparent"; onClicked: name.accepted() }
    }
    // Names like SMART or GCash take no answers.
    readonly property bool oneWay: /[a-z]/i.test(Texts.chat?.number ?? "")
    Compose { id: line; visible: !root.oneWay; anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: visible ? implicitHeight : 34; ready: Texts.shown !== ""; onSend: t => { Texts.send(Texts.chat?.number ?? Texts.shown, t); line.text = ""; } }
    StyledText { visible: root.oneWay; anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 8 } text: "You cannot answer this sender"; color: Appearance.colors.colSubtext; font.pixelSize: 12 }
}
