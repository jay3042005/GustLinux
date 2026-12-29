import QtQuick
import Quickshell
import Quickshell.Networking
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets

// Switches, sound and the notifications, below the right end of the bar.
Over {
    name: "panel"; dim: 0
    page: FocusScope {
        id: root
        focus: true
        property bool power: false
        component Word: StyledText { color: box.ink; font { pixelSize: 13; weight: Font.DemiBold } }
        component Switch: Item {
            id: item
            property string symbol
            property string name
            property bool on: false
            property color tone: "#0a84ff"
            signal clicked()
            width: 80; height: 78
            Rectangle { id: disc; anchors.horizontalCenter: parent.horizontalCenter; width: 48; height: 48; radius: 24; color: item.on ? item.tone : Qt.alpha(box.ink, over.containsMouse ? 0.22 : 0.13); MaterialSymbol { anchors.centerIn: parent; text: item.symbol; iconSize: 24; fill: 1; color: item.on ? "white" : box.ink } }
            Word { anchors { top: disc.bottom; topMargin: 5 } width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight; text: item.name; font { pixelSize: 11; weight: Font.Medium } }
            MouseArea { id: over; anchors.fill: parent; hoverEnabled: true; onClicked: item.clicked() }
        }
        Glass {
            id: box
            anchors { right: parent.right; top: parent.top; margins: 8; topMargin: 36 }
            width: 356; height: Math.min(col.height + 28, parent.height - 50)
            radius: 26; solid: 0.86
            MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }
            Column {
                id: col
                x: 14; y: 14; width: parent.width - 28; spacing: 10
                Grid {
                    columns: 4; spacing: 2
                    Switch { symbol: Sys.wifiIcon(Sys.network); name: Networking.wifiEnabled ? Sys.network?.name ?? "Wi-Fi" : "Wi-Fi"; on: Networking.wifiEnabled; onClicked: Networking.wifiEnabled = !Networking.wifiEnabled }
                    Switch { symbol: "bluetooth"; name: BluetoothStatus.firstActiveDevice?.name ?? "Bluetooth"; on: BluetoothStatus.enabled; onClicked: BluetoothStatus.togglePower() }
                    Switch { symbol: "dark_mode"; name: "Dark"; tone: "#5e5ce6"; on: Config.options.appearance.dark; onClicked: Config.options.appearance.dark = !on }
                    Switch { symbol: Desk.sound ? "computer" : "smartphone"; name: Desk.sound ? "Laptop Sound" : "Phone Sound"; tone: "#34c759"; on: Desk.sound; onClicked: Config.options.phone.deskSound = !on }
                    Switch { symbol: "screenshot_region"; name: "Screenshot"; onClicked: Work.shot() }
                    Switch { symbol: "settings"; name: "Settings"; onClicked: Work.settings("") }
                    Switch { symbol: "cast_connected"; name: "Disconnect"; onClicked: { Work.open = ""; Desk.stop(); } }
                    Switch { symbol: "power_settings_new"; name: "Power"; tone: "#ff3b30"; on: root.power; onClicked: root.power = !root.power }
                }
                Rectangle { visible: root.power; width: parent.width; height: 150; radius: 20; color: Qt.rgba(0, 0, 0, 0.55); PowerButtons { visible: root.power; anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: 14 } } }
                VolumeSlider { height: 36 }
                Item {
                    width: parent.width; height: 24
                    Word { anchors.verticalCenter: parent.verticalCenter; text: list.count ? "Notifications" : "No Notifications"; opacity: 0.7 }
                    Word { visible: list.count > 0; anchors { right: parent.right; verticalCenter: parent.verticalCenter } text: "Clear"; MouseArea { anchors { fill: parent; margins: -8 } onClicked: Sys.notifications.values.slice().forEach(n => n.dismiss()) } }
                }
                ListView {
                    id: list
                    width: parent.width; height: Math.min(contentHeight, root.height - y - 90)
                    visible: count > 0; clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    model: ScriptModel { values: Sys.notifications.values.slice().reverse() }
                    delegate: NotifCard { required property var modelData; width: ListView.view.width; gap: 8; notif: modelData; own: true; clock: Qt.point(root.width - 90, 15) }
                }
            }
        }
    }
}
