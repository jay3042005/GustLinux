import QtQuick
import Quickshell
import Quickshell.Wayland
import qs

// A new notification, also here. Popup.qml puts it away on the phone, which ends it here too.
PanelWindow {
    id: win
    anchors { top: true; right: true }
    margins { top: 38; right: 8 }
    implicitWidth: 356; implicitHeight: card.tall
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "desk-banner"
    color: "transparent"
    readonly property var now: Desk.on && !Sys.popup?.ongoing ? Sys.popup : null
    visible: now !== null && Work.open !== "panel"
    NotifCard { id: card; width: parent.width; notif: win.now; solid: 0.94; own: true; onGone: Sys.popup = null }
}
