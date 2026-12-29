import QtQuick
import Quickshell
import Quickshell.Wayland
import qs

// ChargePill.qml over the apps; the lock screen has its own.
PanelWindow {
    screen: Ui.screen
    anchors { bottom: true; left: true; right: true }
    margins.bottom: Ui.keyboardUp ? 290 : 104
    implicitHeight: 110
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "phone-charge"
    color: "transparent"
    mask: Region {}
    visible: !Power.locked && (Charge.shown || pill.k > 0)
    ChargePill { id: pill; anchors.horizontalCenter: parent.horizontalCenter; y: 10 }
}
