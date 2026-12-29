import QtQuick
import Quickshell
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets

Item {
    id: root
    readonly property real p: Ui.progress
    // For Panels.qml, which has the finger
    function cardAt(x, y) { const q = list.mapFromItem(root, x, y); return q.y < 0 || q.y > list.height ? null : list.itemAt(q.x, q.y + list.contentY); }
    function each(f) { for (let i = 0; i < list.count; i++) { const c = list.itemAtIndex(i); if (c) f(c, i); } }
    function only(card) { each(c => { if (c !== card && c.s !== 0) c.shutUp(); }); }
    readonly property real end: Math.max(0, list.contentHeight - list.height)
    function scrolls(y, dy) { return y > list.y && end > 0 && (dy < 0 ? list.contentY < end - 1 : list.contentY > 1); }
    function scrolled() { roll.stop(); return list.contentY; }
    function scroll(y) { roll.hold(y < 0 ? y * 0.4 : y > end ? end + (y - end) * 0.4 : y); }
    function fling(v) { roll.go(Math.max(0, Math.min(end, list.contentY - v * 0.28)), -v); }
    Swing { id: roll; time: 0.7; damp: 1; onValueChanged: list.contentY = value }
    onEndChanged: if (roll.value > end) roll.go(end) // cards were cleared
    StatusIcons { anchors { right: parent.right; rightMargin: 24 } y: 8 }
    BigClock { id: clock; anchors.horizontalCenter: parent.horizontalCenter; y: 54; size: 84; transformOrigin: Item.Top; scale: 0.72 + 0.28 * root.p }
    Item {
        id: head
        anchors { left: parent.left; right: parent.right; top: clock.bottom; margins: 20; topMargin: 14 }
        height: 36
        visible: opacity > 0
        opacity: list.count > 0 ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 220 } }
        StyledText { anchors.verticalCenter: parent.verticalCenter; text: "Notification Center"; color: "white"; font { pixelSize: Appearance.font.pixelSize.larger; weight: Font.Bold } }
        IconButton { size: 32; anchors { right: parent.right; verticalCenter: parent.verticalCenter } symbol: "close"; visible: Sys.notifications.values.length > 0; ink: "white"; colBackground: Qt.rgba(1, 1, 1, 0.18); onClicked: {
            // One after the other into the clock; those out of sight just go.
            const seen = [];
            root.each((c, i) => { if (c.notif.ongoing) return; seen.push(c.notif); c.leave(i * 55); });
            Sys.notifications.values.filter(n => !seen.includes(n)).forEach(n => n.dismiss());
        } }
    }
    ListView {
        id: list
        anchors { top: head.bottom; topMargin: 8; left: parent.left; right: parent.right; bottom: parent.bottom; bottomMargin: 44 }
        clip: contentY > 1
        interactive: false
        model: ScriptModel { values: [...Sys.notifications.values.slice().reverse(), ...Desk.cards, ...Behind.cards] } // keeps the cards that stay
        delegate: NotifCard {
            required property var modelData
            required property int index
            width: ListView.view.width - 24; gap: 8
            notif: modelData; dark: true
            clock: Qt.point(root.width / 2, 118)
            // They come down close together and spread out on arrival.
            transform: Translate { x: 12; y: -26 * (1 - root.p) * Math.min(8, index) }
        }
        addDisplaced: Transition { Spring { property: "y" } }
    }
    StyledText { visible: opacity > 0; anchors { horizontalCenter: parent.horizontalCenter; top: clock.bottom; topMargin: 60 } text: "No Notifications"; color: "white"; opacity: list.count === 0 ? 0.7 : 0; Behavior on opacity { NumberAnimation { duration: 260 } } font.weight: Font.Medium }
}
