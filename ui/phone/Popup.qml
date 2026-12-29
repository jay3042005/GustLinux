import QtQuick
import Quickshell
import Quickshell.Wayland
import qs
import qs.modules.common

PanelWindow {
    screen: Ui.screen
    id: win
    anchors { top: true; left: true; right: true }
    margins { left: 10; right: 10 }
    mask: Region { item: card }
    exclusionMode: ExclusionMode.Ignore
    implicitHeight: card.tall + 90
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "phone-popup"
    color: "transparent"
    property bool there: false
    visible: there && Ui.progress === 0 && !Power.locked
    // Comes out of the clock in the top left corner and goes back into it.
    NotifCard {
        id: card
        y: 38; width: win.width
        notif: null; solid: 0.94; own: true; lifts: true
        clock: Qt.point(42, 16)
        function come(n) {
            notif = n; leaving = false; shut = 0; lift = 0; shutUp();
            way = Qt.point(42 - width / 2, 16 - y - tall / 2);
            if (!win.there) fold.hold(1);
            win.there = true; fold.go(0);
        }
        onLifted: Sys.popup = null
        onGone: win.there = false
        Connections { target: card.fold; function onArrived() { if (card.fold.goal === 1) { win.there = false; card.notif = null; } } }
    }
    Connections { target: Sys; function onPopupChanged() { if (Sys.popup) card.come(Sys.popup); else if (!card.leaving) card.fold.go(1); } }
    // Not while a finger holds it open.
    Timer { running: win.there && card.s === 0 && card.lift === 0; interval: 5000; onTriggered: Sys.popup = null }
    Connections { target: Sys.popup?.ongoing ? null : Sys.popup; ignoreUnknownSignals: true; function onClosed() { Sys.popup = null; } }
}
