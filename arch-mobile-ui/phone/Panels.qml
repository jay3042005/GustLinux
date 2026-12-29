import QtQuick
import Quickshell
import Quickshell.Wayland
import qs
import qs.modules.common
import "swipe.js" as Swipe

PanelWindow {
    screen: Ui.screen
    id: win
    // A closed panel stays a window, one pixel high and without touch. Hiding it would delete it, and
    // drawing everything anew holds up the next opening for 100 ms.
    readonly property bool shown: Ui.progress > 0.001 || Ui.dragging
    anchors { top: true; left: true; right: true }
    implicitHeight: shown ? screen.height : 1
    mask: shown ? null : nothing
    Region { id: nothing }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "phone-panels"
    WlrLayershell.keyboardFocus: Ui.page === "wifi" ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
    color: "transparent"

    Item {
        id: all
        width: win.width; height: win.screen.height
        // The notifications come down like a curtain, the control center fades in over what is there.
        readonly property bool curtain: Ui.panel === "notifs"
        readonly property real p: Math.max(0, Math.min(1, Ui.progress))
        y: curtain ? (p - 1) * height : 0
        // Sideways: 0 the notifications, 1 the control center
        readonly property real turn: Math.max(0, Math.min(1, turning.value))
        Swing { id: turning; damp: 1; rest: 0.0015 }
        Connections { target: Ui; function onPanelChanged() { const to = Ui.panel === "control" ? 1 : 0; if (Ui.progress > 0.05) turning.go(to); else turning.hold(to); } }
        Frost { id: frost }
        // Control center
        ShaderEffect { visible: !all.curtain; anchors.fill: parent; property var source: frost.soft; opacity: Math.min(1, all.p * 1.15) }
        Rectangle { visible: !all.curtain; anchors.fill: parent; color: "black"; opacity: (0.12 + 0.22 * all.turn) * all.p }
        // Notifications: a sheet of glass. Its edge follows the speed of the pull and swings back.
        ShaderEffect {
            visible: all.curtain
            width: all.width; height: all.height + 44
            // The bulge and the round corners are gone where the edge meets the end of the screen.
            property real free: Math.max(0, Math.min(1, all.p * 8, (1 - all.p) * 8))
            property real edge: all.height
            property real bow: bulge.value * free
            property real pull: Ui.fingerX
            property real sky: all.y
            property real radius: 44 * free
            property real lift: Math.min(1, all.p * 8)
            property real dim: 0.12 + 0.22 * all.turn
            property real lamp: Ui.dragging ? 1 : 0
            Behavior on lamp { NumberAnimation { duration: 260 } }
            property size size: Qt.size(width, height)
            property size area: Qt.size(all.width, all.height)
            property var soft: frost.soft
            property var sharp: frost.sharp
            fragmentShader: Qt.resolvedUrl("shaders/curtain.frag.qsb")
        }
        Swing { id: bulge; time: 0.4; damp: 0.42; rest: 0.2 }
        FrameAnimation {
            running: all.curtain && all.p > 0 && all.p < 1
            property real last
            property real v     // points per second, smoothed
            onRunningChanged: { last = all.p; v = 0; if (!running) bulge.hold(0); }
            onTriggered: {
                v += ((all.p - last) * all.height / Math.max(0.005, frameTime) - v) * 0.3;
                last = all.p;
                bulge.go(30 * Math.tanh(v / 900) + (Ui.dragging ? 7 : 0));
            }
        }
        MouseArea { anchors.fill: parent; onClicked: if (Ui.page !== "") Ui.page = ""; else Ui.close() }

        // Up closes, sideways clears the notification under the finger or turns to the other panel.
        // All of it is decided here, so a quick flick never lands on the wrong one.
        DragHandler {
            id: hand
            target: null
            property string way
            property var card: null
            property var track: []      // Qt clears the translation before active turns false
            property point from
            property real base
            readonly property var notifs: Ui.panel === "notifs" ? below.item : null
            onActiveTranslationChanged: {
                if (!active) return;
                const t = activeTranslation;
                if (!way) {
                    if (Math.max(Math.abs(t.x), Math.abs(t.y)) < 8) return;
                    from = Qt.point(t.x, t.y); track = [];
                    const at = centroid.pressPosition;
                    if (Math.abs(t.x) > Math.abs(t.y)) {
                        card = notifs?.cardAt(at.x, at.y) ?? null;
                        way = card ? "card" : Ui.page === "" ? "turn" : "none";
                        if (card) { notifs.only(card); card.begin(); } else base = turning.value;
                    } else {
                        way = Ui.page !== "" ? "page" : notifs?.scrolls(at.y, t.y) ? "scroll" : "up";
                        if (way === "up") Ui.dragging = true; else if (way === "scroll") base = notifs.scrolled();
                    }
                }
                track = [...track.filter(s => Date.now() - s[0] < 200), [Date.now(), t.x, t.y]];
                const dx = t.x - from.x, dy = t.y - from.y;
                if (way === "card") card?.pull(dx);
                else if (way === "turn") turning.hold(Math.max(0, Math.min(1, base - dx / all.width)));
                else if (way === "scroll") notifs?.scroll(base - dy);
                else if (way === "up") { Ui.fingerX = centroid.position.x; Ui.pull(1 + dy / Ui.reach); }
            }
            onActiveChanged: {
                if (active) { way = ""; card = null; return; }
                if (!way || !track.length) { Ui.dragging = false; return; }
                const v = Swipe.speed(track, Date.now(), 80);
                if (way === "card") card?.letGo(v.x * 1000);
                else if (way === "turn") {
                    const to = turning.value - v.x * 160 / all.width > 0.5 ? 1 : 0;
                    Ui.panel = to ? "control" : "notifs";
                    turning.go(to, -v.x * 1000 / all.width);
                } else if (way === "scroll") notifs?.fling(v.y * 1000);
                else if (way === "page") { if (track[track.length - 1][2] < -50) Ui.page = ""; }
                else if (way === "up") { Ui.dragging = false; Ui.letGo(v.y * 1000 / Ui.reach, 0.8); }
            }
        }
        // Both are built and drawn once after the start and then kept.
        component Part: Loader {
            property string name
            property int side
            width: all.width; height: all.height
            x: (side - all.turn) * all.width
            visible: Math.abs(side - all.turn) < 1 || kept.step === 1
            active: visible || kept.step > 0
            asynchronous: Ui.panel !== name
        }
        Timer { id: kept; property int step; interval: 4000; running: step < 2; repeat: true; onTriggered: step++ }
        Part { name: "control"; side: 1; source: "ControlCenter.qml" }
        Part { id: below; name: "notifs"; side: 0; source: "Notifs.qml" }
    }
}
