pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs
import qs.modules.common

// Turns the screen with the phone. As on an iPhone only apps turn; the home screen, the recent apps and the lock
// screen stay upright. The sensor is asked only while an app is in front.
Singleton {
    id: root
    property string edge: "normal"      // the edge that is up, in the words of iio-sensor-proxy
    readonly property bool wanted: !Config.options.phone.rotationLock && Power.on && !Power.locked && !Ui.onHome && !Ui.recents && !Desk.on && !fixed
    // The camera draws its picture for an upright phone.
    readonly property bool fixed: Ui.windows.some(w => w.workspace?.id === Ui.workspace && w.wayland?.appId === "phone-camera")
    // Not under a finger or in the middle of a flight, and not while the recorder has one size of picture.
    readonly property bool busy: Rec.on || Ui.dragging || (Ui.zoom?.touched ?? false) || (Ui.zoom?.dragging ?? false) || (Ui.zoom?.flying ?? false)
    readonly property int goal: !wanted ? 0 : edge === "left-up" ? 1 : edge === "right-up" ? 3 : 0
    property int now: 0
    onGoalChanged: soon.restart()
    onBusyChanged: if (!busy) soon.restart()
    onWantedChanged: if (!wanted) edge = "normal"
    Timer { id: soon; interval: root.wanted ? 250 : 30; onTriggered: root.turn() }
    function turn() {
        if (busy || now === goal) return;
        now = goal;
        Quickshell.execDetached(["hyprctl", "eval", `hl.monitor({ output = "DSI-1", mode = "720x1600@${Config.options.phone.refreshRate}", position = "0x0", scale = 2, transform = ${now} }); hl.config({ input = { touchdevice = { output = "DSI-1", transform = ${now} } } })`]);
    }
    // After a restart of this program, or a reload of Hyprland's settings, the screen is upright whatever it was.
    Component.onCompleted: { now = -1; soon.restart(); }
    function again() { now = -1; soon.restart(); }

    Process {
        id: sensor
        running: root.wanted
        command: ["stdbuf", "-oL", "monitor-sensor", "--accel"]
        stdout: SplitParser { onRead: l => { const m = l.match(/orientation(?: changed)?: (normal|left-up|right-up)/); if (m) root.edge = m[1]; } }
    }
}
