import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import qs
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import "swipe.js" as Swipe

PanelWindow {
    screen: Ui.screen
    id: win
    anchors { top: true; left: true; right: true }
    implicitHeight: 32
    exclusiveZone: 32
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "phone-status"
    color: Ui.onHome ? "transparent" : Appearance.m3colors.m3background
    readonly property color ink: Ui.onHome && !(Ui.zoom?.k > 0.6 && !Ui.recents) ? "white" : Appearance.m3colors.m3onBackground

    // While recording the time gives way to a red mark; a tap on it stops.
    Rectangle {
        id: rec
        x: 20; anchors.verticalCenter: parent.verticalCenter
        visible: Rec.busy
        width: mark.width + 32; height: 24; radius: 12; color: "#ff3b30"
        Rectangle { x: 10; anchors.verticalCenter: parent.verticalCenter; width: 8; height: 8; radius: 4; color: "white" }
        StyledText { id: mark; x: 23; anchors.verticalCenter: parent.verticalCenter; text: Rec.clock; color: "white"; font { pixelSize: Appearance.font.pixelSize.small; weight: Font.DemiBold } }
    }
    StyledText { visible: !rec.visible; x: 30; anchors.verticalCenter: parent.verticalCenter; text: DateTime.shortTime; color: win.ink; font { pixelSize: Appearance.font.pixelSize.normal; weight: Font.DemiBold } }
    StatusIcons { anchors { right: parent.right; rightMargin: 24; verticalCenter: parent.verticalCenter } ink: win.ink }
    // The finger keeps this surface, so the panel follows it all the way down.
    MouseArea {
        anchors.fill: parent
        property real startY
        property var track: []
        onPressed: e => { startY = e.y; track = []; }
        onPositionChanged: e => {
            if (!Ui.dragging) {
                if (e.y - startY < 8) return;
                Ui.page = "";
                Ui.panel = e.x < width / 2 ? "notifs" : "control";
                Ui.dragging = true;
                startY = e.y;
            }
            track = [...track.filter(s => Date.now() - s[0] < 200), [Date.now(), 0, e.y]];
            Ui.fingerX = e.x;
            Ui.pull((e.y - startY) / Ui.reach);
        }
        onReleased: if (Ui.dragging) { Ui.dragging = false; Ui.letGo(Swipe.speed(track, Date.now(), 80).y * 1000 / Ui.reach, 0.25); }
        onClicked: e => { if (rec.visible && !track.length && e.x < rec.x + rec.width + 12) Rec.stop(); }
        onCanceled: { Ui.dragging = false; Ui.close(); }
    }
}
