import QtQuick
import Quickshell
import Quickshell.Wayland
import qs
import qs.modules.common
import "swipe.js" as Swipe

Scope {
// Keeps the bottom edge free for the line. Hyprland gives lower layers their place first, so this
// has to be below the keyboard, or the keyboard takes the edge and pushes the line up.
PanelWindow {
    screen: Ui.screen
    anchors { bottom: true; left: true; right: true }
    implicitHeight: 22
    exclusiveZone: 22
    WlrLayershell.layer: WlrLayer.Background
    WlrLayershell.namespace: "phone-edge"
    color: "transparent"
    mask: Region {}
}
// Only there to be measured: the keyboard makes it shorter.
PanelWindow {
    screen: Ui.screen
    anchors { bottom: true; left: true; top: true }
    implicitWidth: 1
    exclusiveZone: 0
    WlrLayershell.layer: WlrLayer.Background
    WlrLayershell.namespace: "phone-probe"
    color: "transparent"
    mask: Region {}
    onHeightChanged: Ui.keyboardUp = height > 50 && height < Ui.screen.height - 100
}
PanelWindow {
    screen: Ui.screen
    id: win
    anchors { bottom: true; left: true; right: true }
    implicitHeight: 44
    mask: Region { item: area }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    visible: !Power.locked
    WlrLayershell.namespace: "phone-gesture"
    color: "transparent"
    Rectangle {
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: 22
        color: (Ui.onHome && !Ui.keyboardUp) || Ui.progress > 0 ? "transparent" : Appearance.m3colors.m3background
    }

    Rectangle {
        id: pill
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.horizontalCenterOffset: area.pressed ? Math.max(-60, Math.min(60, area.dx * 0.5)) : 0
        y: 31 + (area.pressed ? Math.max(-9, Math.min(0, area.dy * 0.12)) : 0)
        // A drop: longer while a finger pulls it, thinner the longer it gets.
        width: 134 + (area.pressed ? 8 + Math.min(26, Math.abs(area.dx) * 0.16) : 0)
        height: area.pressed ? 6 - Math.min(1.5, Math.abs(area.dx) * 0.01) : 5
        radius: height / 2
        border { width: 0.5; color: Qt.rgba(0.5, 0.5, 0.5, 0.3) }
        color: Ui.progress > 0.5 || (Ui.onHome && !Ui.keyboardUp && !(Ui.zoom?.k > 0.6 && !Ui.recents)) ? "white" : Appearance.m3colors.m3onBackground
        opacity: area.pressed ? 1 : 0.9
        Behavior on color { ColorAnimation { duration: 200 } }
        Behavior on y { Spring {} }
        Behavior on width { Spring {} }
        Behavior on anchors.horizontalCenterOffset { Spring {} }
    }
    // As on iOS: the app follows the finger. Stopping for a moment shows the other apps beside it;
    // letting go then opens the recent apps. What letting go means is decided in swipe.js.
    // Not a MouseArea: that one drops the finger whenever a window of this process (Settings)
    // gains or loses the focus.
    MultiPointTouchArea {
        id: area
        // Taller than the line, fingers land above it. Not over the keys of the keyboard.
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: Ui.keyboardUp ? 22 : 44
        maximumTouchPoints: 1
        touchPoints: TouchPoint { id: finger }
        property bool pressed: false
        property real dx: 0
        property real dy: 0
        property point start
        property bool done
        property real begun          // where going sideways started, so the app does not jump
        property real peak           // the highest point
        property real heldAt         // where the finger stopped
        property int still           // ticks without real movement; ticks, so a hitch does not count as resting
        property string mode         // app: one is in front; flight: one is just opening; recents; home
        property var track: []       // where the finger was, [ms, x, y]
        onPressed: {
            start = Qt.point(finger.x, finger.y); dx = dy = peak = heldAt = 0; done = false; still = 0; track = [[Date.now(), 0, 0]];
            const w = Ui.zoom.gliding ? Ui.zoom.settle() : Ui.onHome || Ui.progress > 0 ? null : Ui.windows.find(w => w.workspace?.id === Ui.workspace);
            mode = Ui.recents ? "recents" : Ui.zoom.shown && (Ui.launching || (Ui.zoom.flying && Ui.zoom.opening)) ? "flight" : w ? "app" : "home";
            Ui.zoom.touched = true;
            if (mode === "app") Ui.zoom.prepare(w);
            pressed = true;
        }
        onUpdated: { dx = finger.x - start.x; dy = finger.y - start.y; track.push([Date.now(), dx, dy]); follow(); }
        function follow() {
            if (done) return;
            peak = Math.min(peak, dy);
            if (!Ui.zoom.dragging && (mode === "flight" || (mode === "app" && (Ui.zoom.ready || dy < -40))) && dy < -12 && Swipe.upward(dx, dy)) { Ui.zoom.grab(); Ui.keyboard("hide"); Ui.go(1); }
            if (Ui.zoom.dragging) Ui.zoom.drag(dx, dy);
            // Sideways the app comes along, with the one beside it.
            else if (mode === "app" && Ui.zoom.ready && (Ui.zoom.siding || (Math.abs(dx) > 14 && !Swipe.upward(dx, dy)))) {
                if (!Ui.zoom.siding) { begun = dx < 0 ? -14 : 14; Ui.keyboard("hide"); Ui.go(1); }
                Ui.zoom.side(dx - begun);
            }
        }
        Timer {
            interval: 16; repeat: true; running: area.pressed && !area.done
            onTriggered: {
                const now = Date.now();
                area.track = [...area.track.filter(s => now - s[0] < 300), [now, area.dx, area.dy]];
                area.follow();
                area.still = Swipe.resting(area.track, now) ? area.still + 1 : 0;
                if (Ui.zoom.dragging) {
                    if (area.dy > -70 || (Ui.peek && area.dy < area.heldAt - 60)) Ui.peek = false;
                    else if (area.still >= 3 && Ui.zoom.toplevel) { Ui.peek = true; area.heldAt = area.dy; }
                } else if (area.mode === "home" && area.dy < -60 && area.still >= 3) { area.done = true; Ui.openRecents(); }
            }
        }
        onReleased: letGo()
        onCanceled: letGo()
        function letGo() {
            if (!pressed) return;
            pressed = false;
            if (!done) {
                done = true;
                const now = Date.now(), v = Swipe.speed(track, now, 80), what = Swipe.end(track, now, peak, Ui.peek), step = what === "left" ? 1 : what === "right" ? -1 : 0;
                if (Ui.zoom.siding && (what === "home" || what === "recents")) Ui.zoom.grab();
                if (Ui.zoom.siding) Ui.zoom.sideEnd(step, v.x * 1000);
                else if (Ui.zoom.dragging) {
                    Ui.zoom.toss(v.x * 600, v.y * 1000);
                    if (what === "recents") Ui.openRecents();
                    else if (what === "home") Ui.home();
                    else if (step && Ui.zoom.toplevel && Ui.next(step, Ui.zoom.toplevel.workspace.id)) { Ui.zoom.dragging = false; Ui.zoom.covered(); }
                    else Ui.zoom.back();
                } else if (what === "home") Ui.home();
                else {
                    if (mode === "app") Ui.zoom.covered(); // the picture taken for the swipe
                    if (step && mode !== "recents") Ui.next(step);
                }
            }
            Ui.peek = false;
            Ui.zoom.touched = false;
        }
    }
}
}
