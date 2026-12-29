import QtQuick
import Quickshell
import qs.modules.common
import qs.modules.common.widgets

// Restart and power off. The second tap confirms.
Row {
    id: power
    property string armed: ""
    onVisibleChanged: armed = ""
    Repeater {
        model: [{ icon: "restart_alt", text: "Restart", cmd: "reboot", tone: "#0a84ff" }, { icon: "power_settings_new", text: "Power Off", cmd: "poweroff", tone: "#ff3b30" }]
        Item {
            id: act
            required property var modelData
            readonly property bool armed: power.armed === modelData.cmd
            width: power.width / 2; height: 130
            Rectangle {
                id: disc
                anchors.horizontalCenter: parent.horizontalCenter
                width: 84; height: 84; radius: 42
                color: act.armed ? act.modelData.tone : Qt.alpha(act.modelData.tone, 0.85)
                border { width: act.armed ? 4 : 0.5; color: act.armed ? "white" : Qt.rgba(1, 1, 1, 0.4) }
                transform: Jelly { body: disc; down: touch.pressed; finger: Qt.point(touch.mouseX - disc.x, touch.mouseY) }
                scale: act.armed ? 1.1 : 1
                Behavior on scale { Spring {} }
                MaterialSymbol { anchors.centerIn: parent; text: act.modelData.icon; iconSize: 42; fill: 1; color: "white" }
            }
            StyledText { anchors { horizontalCenter: parent.horizontalCenter; top: disc.bottom; topMargin: 14 } text: act.armed ? "Tap again" : act.modelData.text; color: "white"; font.weight: Font.DemiBold }
            MouseArea { id: touch; anchors.fill: parent; onClicked: if (act.armed) Quickshell.execDetached(["systemctl", act.modelData.cmd]); else power.armed = act.modelData.cmd }
        }
    }
}
