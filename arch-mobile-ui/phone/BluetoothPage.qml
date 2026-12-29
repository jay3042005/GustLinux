import QtQuick
import Quickshell.Bluetooth
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets

// Bluetooth devices: known ones first, new ones appear while the page is open.
Item {
    id: root
    readonly property var adapter: Bluetooth.defaultAdapter
    property var wanted: null        // being paired; Pairing.qml connects it
    property var failed: null
    property bool seen: true         // false: its window is in the background
    readonly property bool scan: visible && seen && Power.on && BluetoothStatus.enabled
    onScanChanged: if (adapter) adapter.discovering = scan
    Component.onCompleted: if (scan) adapter.discovering = true
    Component.onDestruction: if (scan) adapter.discovering = false
    // Here and not in the row, which is made anew when the list changes its order.
    Connections {
        target: root.wanted
        function onPairingChanged() { if (!root.wanted.pairing && !root.wanted.paired) { root.failed = root.wanted; root.wanted = null; } }
    }
    onVisibleChanged: { wanted = null; failed = null; }

    ListView {
        id: list
        anchors.fill: parent
        clip: true
        // Devices without a name are beacons of all kinds, nothing to connect to.
        model: BluetoothStatus.friendlyDeviceList.filter(d => d.paired || BluetoothStatus.isConnected(d) || (d.deviceName ?? "") !== "")
        delegate: Rectangle {
            id: row
            required property var modelData
            required property int index
            readonly property bool connected: BluetoothStatus.isConnected(modelData)
            readonly property bool busy: modelData.pairing || modelData.state === BluetoothDeviceState.Connecting || modelData.state === BluetoothDeviceState.Disconnecting
            readonly property color ink: Appearance.m3colors.m3onSurface
            width: ListView.view.width
            height: 60
            topLeftRadius: index === 0 ? 24 : 0
            topRightRadius: topLeftRadius
            bottomLeftRadius: index === ListView.view.count - 1 ? 24 : 0
            bottomRightRadius: bottomLeftRadius
            color: Appearance.m3colors.m3surfaceContainerLow
            Rectangle { visible: row.index > 0; x: 52; width: parent.width - 52; height: 0.5; color: Appearance.colors.colOutlineVariant }
            MouseArea {
                anchors.fill: parent
                onClicked: {
                    const d = row.modelData;
                    root.failed = null;
                    if (row.busy) return;
                    if (row.connected) d.disconnect();
                    else if (d.paired) d.connect();
                    else { root.wanted = d; d.pair(); }
                }
            }
            MaterialSymbol {
                x: 16; y: 19; iconSize: 22; fill: 1; color: row.ink
                text: { const i = row.modelData.icon ?? ""; return i.includes("head") ? "headphones" : i.includes("audio") ? "speaker" : i.includes("phone") ? "smartphone" : i.includes("keyboard") ? "keyboard" : i.includes("mouse") ? "mouse" : i.includes("gaming") ? "sports_esports" : i.includes("computer") ? "computer" : "bluetooth"; }
            }
            Column {
                x: 52; y: 11; width: parent.width - 110
                StyledText { width: parent.width; elide: Text.ElideRight; text: row.modelData.name; color: row.ink; font.weight: Font.Medium }
                StyledText {
                    readonly property bool bad: root.failed === row.modelData
                    width: parent.width; elide: Text.ElideRight; font.pixelSize: Appearance.font.pixelSize.smaller; color: bad ? Appearance.colors.colError : row.connected ? Appearance.colors.colPrimary : Appearance.colors.colSubtext
                    text: bad ? "Could not pair" : row.modelData.pairing ? "Pairing…" : row.busy ? "Working…" : row.connected ? "Connected" + (BluetoothStatus.hasBattery(row.modelData) ? ", " + Math.round(row.modelData.battery * 100) + "% battery" : "") : row.modelData.paired ? "Saved, tap to connect" : "Tap to pair"
                }
            }
            IconButton { visible: row.modelData.paired; size: 38; anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter } symbol: "delete"; colBackground: "transparent"; onClicked: row.modelData.forget() }
        }
    }
    StyledText {
        anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: 40 }
        visible: list.count === 0
        horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap
        color: Appearance.colors.colSubtext
        text: !BluetoothStatus.available ? "Bluetooth is not ready yet" : !BluetoothStatus.enabled ? "Bluetooth is off" : "Looking for devices…\nPut yours into pairing mode."
    }
}
