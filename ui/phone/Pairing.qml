import QtQuick
import Quickshell
import Quickshell.Bluetooth

// For devices paired anywhere: here, in the laptop's desktop or in a terminal.
Scope {
    id: root
    // Not pairable means that the key is not kept: the device is unknown after a restart, and controllers are refused at once.
    // Nobody can pair from outside: the phone is not discoverable and has no agent that would say yes.
    readonly property var adapter: Bluetooth.defaultAdapter
    // Something else may switch it off, like bluetoothctl when it ends.
    Connections {
        target: root.adapter
        function onPairableChanged() { soon.restart(); }
        function onEnabledChanged() { soon.restart(); }
    }
    onAdapterChanged: soon.restart()
    Timer { id: soon; interval: 500; running: true; onTriggered: if (root.adapter?.enabled && !root.adapter.pairable) root.adapter.pairable = true }

    // Only trusted devices may come back by themselves.
    Instantiator {
        model: Bluetooth.devices
        delegate: QtObject {
            required property var modelData
            readonly property bool paired: modelData.paired
            property bool ready: false
            onPairedChanged: if (ready && paired) { modelData.trusted = true; modelData.connect(); }
            Component.onCompleted: { ready = true; if (paired && !modelData.trusted) modelData.trusted = true; }
        }
    }
}
