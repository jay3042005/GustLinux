import QtQuick
import Quickshell
import Quickshell.Networking
import Quickshell.Wayland
import qs
import qs.modules.common
import qs.modules.common.widgets

// Asks for the password of a Wi-Fi network. A window of its own that only knows the name, so what is
// typed stays while the list of networks changes. Ui.wifiAsk opens it, empty closes it.
PanelWindow {
    id: win
    screen: Ui.screen
    anchors { top: true; bottom: true; left: true; right: true }
    exclusiveZone: 0                // ends above the on-screen keyboard
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "phone-wifi-ask"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand      // Exclusive would keep every touch from the on-screen keyboard
    color: "transparent"
    visible: Ui.wifiAsk !== "" && !Power.locked
    readonly property var net: (Sys.wifi?.networks.values ?? []).find(n => n.name === Ui.wifiAsk) ?? null
    property bool busy: false
    property string fault: ""
    property bool waiting: false    // to try as soon as the network is in the list
    readonly property bool ready: !busy && word.text.length >= 8

    function write() { word.forceActiveFocus(); Ui.keyboard("show"); }
    function join() {
        if (!ready) return;
        fault = ""; busy = waiting = true; limit.restart(); attempt();
    }
    function attempt() {
        if (!waiting || !net || again.running) return;
        // A saved password that did not work goes first, or it would be used again.
        if (net.known) { net.forget(); again.start(); return; }
        waiting = false; net.connectWithPsk(word.text);
    }
    onNetChanged: attempt()
    function failed(why) {
        if (!busy) return;
        busy = waiting = false; limit.stop(); again.stop(); fault = why;
        if (net?.known) net.forget();
        write();
    }
    function close() {
        if (busy && net) { net.disconnect(); if (net.known) net.forget(); }
        Ui.wifiAsk = ""; Ui.keyboard("hide");
    }
    Connections {
        target: Ui
        function onWifiAskChanged() { word.text = ""; win.fault = ""; win.busy = win.waiting = false; show.toggled = false; limit.stop(); again.stop(); }
    }
    Connections {
        target: win.net
        function onConnectedChanged() { if (win.net?.connected) { win.busy = false; win.close(); } }
        function onConnectionFailed(reason) { win.failed(reason === ConnectionFailReason.WifiNetworkLost ? "The network is out of reach" : "Wrong password, or the network did not answer"); }
    }
    Timer { id: again; interval: 700; onTriggered: win.attempt() }
    Timer { id: limit; interval: 40000; onTriggered: win.failed(win.waiting ? "The network is out of reach" : "The network did not answer") }
    onVisibleChanged: if (visible) focusing.start()
    Timer { id: focusing; interval: 120; onTriggered: win.write() }

    Rectangle { anchors.fill: parent; color: "black"; opacity: 0.45; MouseArea { anchors.fill: parent } }
    Rectangle {
        anchors.centerIn: parent
        width: Math.min(parent.width - 40, 320); height: all.height + 36; radius: 28
        color: Appearance.m3colors.m3surfaceContainer
        Column {
            id: all
            x: 18; y: 20; width: parent.width - 36
            spacing: 12
            StyledText { width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight; text: Ui.wifiAsk; color: Appearance.m3colors.m3onSurface; font { pixelSize: 18; weight: Font.DemiBold } }
            StyledText {
                width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; font.pixelSize: Appearance.font.pixelSize.smaller
                color: win.fault ? Appearance.colors.colError : Appearance.colors.colSubtext
                text: win.busy ? "Connecting…" : win.fault || "Enter the Wi-Fi password"
            }
            Rectangle {
                width: parent.width; height: 48; radius: 24
                color: Appearance.m3colors.m3surfaceContainerHighest
                MouseArea { anchors.fill: parent; onClicked: win.write() }
                TextInput {
                    id: word
                    anchors { fill: parent; leftMargin: 18; rightMargin: 52 }
                    verticalAlignment: Text.AlignVCenter
                    color: Appearance.m3colors.m3onSurface; selectionColor: Appearance.colors.colPrimary
                    font { family: Appearance.font.family.main; pixelSize: Appearance.font.pixelSize.normal }
                    readOnly: win.busy
                    echoMode: show.toggled ? TextInput.Normal : TextInput.Password
                    inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
                    clip: true
                    onAccepted: win.join()
                    TapHandler { gesturePolicy: TapHandler.DragThreshold; onTapped: win.write() }
                }
                IconButton { id: show; size: 40; anchors { right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter } symbol: toggled ? "visibility_off" : "visibility"; colBackground: "transparent"; onClicked: toggled = !toggled }
            }
            Row {
                width: parent.width; spacing: 10
                GelButton { width: (parent.width - 10) / 2; implicitHeight: 46; height: 46; onClicked: win.close(); StyledText { anchors.centerIn: parent; text: "Cancel"; color: Appearance.m3colors.m3onSurface; font.weight: Font.Medium } }
                GelButton { width: (parent.width - 10) / 2; implicitHeight: 46; height: 46; enabled: win.ready; colBackground: Appearance.colors.colPrimary; onClicked: win.join(); StyledText { anchors.centerIn: parent; text: "Join"; color: Appearance.m3colors.m3onPrimary; font.weight: Font.DemiBold } }
            }
        }
    }
}
