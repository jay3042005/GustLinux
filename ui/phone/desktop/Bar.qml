import QtQuick
import Quickshell
import Quickshell.Wayland
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets

PanelWindow {
    id: win
    anchors { top: true; left: true; right: true }
    implicitHeight: 30
    exclusiveZone: 30
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "desk-bar"
    color: Qt.rgba(0, 0, 0, 0.42)

    component Word: StyledText { color: "white"; font { pixelSize: 13; weight: Font.DemiBold } }
    component Part: Rectangle {
        id: part
        property bool on: false
        signal clicked()
        anchors.verticalCenter: parent.verticalCenter
        height: 24; radius: 7
        color: Qt.rgba(1, 1, 1, on ? 0.26 : mouse.containsMouse ? 0.15 : 0)
        MouseArea { id: mouse; anchors.fill: parent; hoverEnabled: true; onClicked: part.clicked() }
    }

    Row {
        x: 8; height: parent.height; spacing: 4
        Part { width: 32; on: Work.open === "apps"; onClicked: Work.toggle("apps"); MaterialSymbol { anchors.centerIn: parent; text: "search"; iconSize: 18; color: "white" } }
        Part { width: 32; on: Work.open === "windows"; onClicked: Work.toggle("windows"); MaterialSymbol { anchors.centerIn: parent; text: "select_window"; iconSize: 18; color: "white" } }
        Word {
            anchors.verticalCenter: parent.verticalCenter; leftPadding: 8; rightPadding: 8
            width: Math.min(implicitWidth, 340); elide: Text.ElideRight
            text: Work.front ? Ui.entry(Work.front)?.name ?? Work.front.title : "Desktop"
        }
    }
    // The five desktops. A dot is an empty one.
    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        height: parent.height; spacing: 3
        Repeater {
            model: 5
            Part {
                id: space
                required property int index
                readonly property int at: 101 + index
                readonly property bool used: Work.windows.some(w => w.workspace?.id === at)
                width: 26; on: Work.space === at
                onClicked: Work.go(at)
                Word { anchors.centerIn: parent; visible: space.on || space.used; text: space.index + 1; opacity: space.on ? 1 : 0.7 }
                Rectangle { anchors.centerIn: parent; visible: !space.on && !space.used; width: 5; height: 5; radius: 3; color: "white"; opacity: 0.55 }
            }
        }
    }
    Part {
        anchors { right: parent.right; rightMargin: 8 }
        width: right.width + 20; on: Work.open === "panel"; onClicked: Work.toggle("panel")
        Row {
            id: right
            anchors.centerIn: parent
            spacing: 12
            Rectangle { anchors.verticalCenter: parent.verticalCenter; visible: Sys.notifications.values.length > 0; width: count.implicitWidth + 10; height: 17; radius: 9; color: "#ff3b30"; Word { id: count; anchors.centerIn: parent; text: Sys.notifications.values.length; font.pixelSize: 11 } }
            StatusIcons { anchors.verticalCenter: parent.verticalCenter }
            Word { anchors.verticalCenter: parent.verticalCenter; text: Qt.formatDate(DateTime.clock.date, "ddd d MMM") + "  " + DateTime.time }
        }
    }
}
