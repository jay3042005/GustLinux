pragma Singleton
import QtQuick
import Quickshell
import qs

// The cable goes in: the charge is shown for a moment. In use it is a capsule at the bottom (ChargePill.qml),
// with the screen off the screen comes on for it and goes dark again (ChargeFace.qml).
Singleton {
    id: root
    property bool shown: false
    readonly property bool limited: Sys.chargeLimit < 100 && (Sys.battery >= Sys.chargeLimit || (Sys.supply === "Not charging" && Sys.battery > Sys.chargeLimit - 5))
    readonly property bool warm: Sys.supply === "Not charging" && Sys.batteryTemp >= 47
    readonly property bool cold: Sys.supply === "Not charging" && Sys.batteryTemp < 6
    readonly property bool full: Sys.supply === "Full" || (Sys.battery >= 100 && !Sys.charging)
    readonly property bool flows: Sys.charging && !limited
    readonly property string word: full ? "Fully charged" : warm ? "Paused, battery too warm" : cold ? "Paused, battery too cold" : limited ? (Sys.charging ? "Stopping" : "Paused") + " at the " + Sys.chargeLimit + "% limit"
        : flows ? "Charging" : Sys.supply === "Not charging" ? "Plugged in, not charging" : "Plugged in"
    readonly property color tone: full || flows ? "#34c759" : warm || cold ? "#ff9f0a" : "#d1d1d6"

    // Only going from out to in counts, so nothing shows when this program starts with the cable in. The charging
    // chip switches its input off for up to 5 s in a charger check, every 30 s with a charger it does not know.
    // That looks like pulling the cable: a gap that short, soon after the last one, is not a new plug.
    property real outAt: 0
    property real inAt: 0
    Connections {
        target: Sys
        function onPluggedChanged() {
            const now = Date.now();
            if (!Sys.plugged) { root.outAt = now; if (root.shown) pulled.restart(); return; }
            const loose = now - root.outAt < 6000 && now - root.inAt < 45000;
            root.inAt = now;
            pulled.stop();
            if (!loose) root.show();
        }
    }
    function show() { shown = true; hide.restart(); Power.glance(); }
    function finish() { shown = false; hide.stop(); Power.blank(); }
    Timer { id: hide; interval: 4400; onTriggered: root.finish() }
    Timer { id: pulled; interval: 700; onTriggered: root.finish() }
    // Charging starts a moment after the plug.
    Timer { interval: 700; repeat: true; running: root.shown; onTriggered: Sys.readPower() }
    // The power key, or a finger on the screen: the phone is in use, or was switched off.
    Connections { target: Power; function onOnChanged() { root.shown = false; hide.stop(); pulled.stop(); } }
}
