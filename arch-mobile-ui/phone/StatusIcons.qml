import QtQuick
import qs
import qs.services
import qs.modules.common.widgets

// Bluetooth, mobile network, Wi-Fi and battery, right end of the status bar.
Row {
    id: root
    property color ink: "white"
    spacing: 6
    MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; visible: BluetoothStatus.connected; text: "bluetooth_connected"; iconSize: 16; fill: 1; color: root.ink }
    SignalBars { anchors.verticalCenter: parent.verticalCenter; ink: root.ink }
    MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; visible: !Mobile.online; text: Sys.wifiIcon(Sys.network); iconSize: 18; fill: 1; color: root.ink }
    BatteryPill { anchors.verticalCenter: parent.verticalCenter; ink: root.ink }
}
