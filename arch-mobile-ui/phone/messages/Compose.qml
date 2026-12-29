import QtQuick
import qs
import qs.modules.common
import qs.modules.common.widgets

// The line at the bottom: the text, how many messages it costs, and the arrow.
Item {
    id: root
    property alias text: field.text
    property bool ready: true
    signal send(string text)
    readonly property bool full: field.text.trim() !== "" && ready
    implicitHeight: field.height + 20 + (note.visible ? note.height + 6 : 0)
    function take() { field.take(); }
    function leave() { field.leave(); }
    Rectangle { anchors.fill: parent; color: Appearance.m3colors.m3background }
    StyledText {
        id: note
        visible: text !== ""
        x: 24; y: 6; width: parent.width - 48; wrapMode: Text.Wrap
        text: Texts.problem || Texts.trouble || (field.text && Texts.cost > 1 ? "Sent as " + Texts.cost + " texts" : "")
        color: Texts.problem || Texts.trouble ? Appearance.colors.colError : Appearance.colors.colSubtext
        font.pixelSize: Appearance.font.pixelSize.smallie
    }
    Field {
        id: field
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 12; bottomMargin: 10 }
        hint: "Text Message"; pad: 46
        onTextChanged: { Texts.problem = ""; count.restart(); }
        Timer { id: count; interval: 250; onTriggered: Texts.tell({ do: "cost", text: field.text }) }
        Rectangle {
            anchors { right: parent.right; rightMargin: 5; bottom: parent.bottom; bottomMargin: 5 }
            width: 32; height: 32; radius: 16
            visible: field.text.trim() !== ""
            color: "#34c759"; opacity: root.full ? 1 : 0.4
            MaterialSymbol { anchors.centerIn: parent; text: "arrow_upward"; iconSize: 21; color: "white"; fill: 1 }
            MouseArea { anchors { fill: parent; margins: -8 } enabled: root.full; onClicked: { root.send(field.text.trim()); } }
        }
    }
}
