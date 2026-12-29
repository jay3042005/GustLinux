import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Widgets
import qs
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets

// Apps grow out of their icon and shrink back into it. The card is drawn on the home screen,
// under the app window, so the window can take over (and hand back) without a visible jump.
Item {
    id: root
    anchors.fill: parent
    visible: shown
    property var place: null         // app => its rectangle on the home screen
    property bool shown: false
    property var app: null
    property var toplevel: null      // null: a start screen with the icon
    property bool dragging: false
    readonly property rect full: Qt.rect(0, 0, width, height)
    property rect now: full
    property rect to
    property var done: null
    // 1 = lying in the recent apps, where the picture has no room for the status bar
    property real flat: 0
    property real flatTo
    readonly property rect slot: Qt.rect((width - 252) / 2, 138, 252, 530)
    // 0 = the icon, 1 = the whole screen
    readonly property real k: shown ? Math.max(0, Math.min(1, (now.width - Ui.tile) / Math.max(1, width - Ui.tile))) : 0
    function step(a, b, x) { return Math.max(0, Math.min(1, (x - a) / (b - a))); }
    function center(size) { return Qt.rect((width - size) / 2, (height - size) / 2, size, size); }

    // Springs instead of fixed times: they start with the speed the card already has (from the
    // finger or an earlier flight), so turning around half way or letting go never jumps.
    property var speed: [0, 0, 0, 0]     // centre x, centre y, width, height, in px per second
    readonly property bool flying: spring.running || lift.running
    property bool opening: false
    function fly(target, open, then, lie) {
        landed.stop(); lift.stop();
        if (!spring.running && !thrown) speed = [0, 0, 0, 0];
        thrown = false;
        opening = open; to = target; done = then; flatTo = lie ? 1 : 0;
        spring.start();
    }
    property bool thrown: false
    function toss(vx, vy) { speed = [vx, vy, 0, 0].map(v => Math.max(-2600, Math.min(2600, v))); thrown = true; }
    FrameAnimation {
        id: spring
        running: false
        onTriggered: {
            // A late frame slows the flight down a little instead of skipping a part of it.
            let left = Math.min(frameTime, 0.02) * Config.options.settings.animationSpeed;
            const n = root.now, g = root.to, v = root.speed.slice();
            const at = [n.x + n.width / 2, n.y + n.height / 2, n.width, n.height], goal = [g.x + g.width / 2, g.y + g.height / 2, g.width, g.height];
            const time = root.opening ? [0.50, 0.50, 0.54, 0.54] : [0.50, 0.58, 0.48, 0.48], damp = root.opening ? 0.94 : 0.8;
            while (left > 0) {
                const dt = Math.min(left, 0.004);
                left -= dt;
                for (let i = 0; i < 4; i++) {
                    const w = 6.2832 / time[i];
                    v[i] += (w * w * (goal[i] - at[i]) - 2 * damp * w * v[i]) * dt;
                    at[i] += v[i] * dt;
                }
            }
            root.speed = v;
            root.flat += (root.flatTo - root.flat) * Math.min(1, frameTime * 8 * Config.options.settings.animationSpeed);
            const w = Math.max(8, at[2]), h = Math.max(8, at[3]);
            root.now = Qt.rect(at[0] - w / 2, at[1] - h / 2, w, h);
            if (at.every((a, i) => Math.abs(a - goal[i]) < 0.8 && Math.abs(v[i]) < 40)) {
                stop();
                root.now = g; root.flat = root.flatTo; root.speed = [0, 0, 0, 0];
                if (!root.touched) root.land();
            }
        }
    }
    // While a finger is on the line the app window does not take over yet: it may be pulled away.
    property bool touched: false
    onTouchedChanged: if (!touched && !spring.running && !dragging) land()
    function land() { const f = done; done = null; if (f) f(); }
    // The finger takes the card, wherever it is. What it is away from the finger fades out.
    property rect gap
    property double grabbedAt
    function grab() { halt(); spring.stop(); lift.stop(); landed.stop(); rest.stop(); done = null; grabbedAt = 0; gap = now; flat = 0; dragging = true; }

    function open(a, w, start) {
        halt();
        if (!shown || app?.id !== a.id) { now = start ?? place(a) ?? center(Ui.tile); flat = 0; }
        app = a; shown = true; dragging = false; rest.stop(); landed.stop();
        // Taking a picture holds everything up for 50 ms. The one from closing the app is still
        // there; without one it is taken first, so that it never falls into the movement.
        if (w && !(toplevel === w && ready)) { spring.stop(); opening = true; toplevel = w; lift.tries = 0; lift.start(); return; }
        toplevel = w;
        fly(full, true, () => { if (w) { Ui.go(w.workspace.id); rest.restart(); } else if (!Ui.launching) rest.restart(); });
    }
    // From another app there is no icon to grow from.
    function cover(a) { halt(); spring.stop(); rest.stop(); app = a; toplevel = null; now = full; shown = true; dragging = false; }
    // The app window is there and covers the card.
    function covered() { if (!spring.running) rest.restart(); }
    Timer { id: rest; interval: 400; onTriggered: if (!root.dragging) { root.halt(); root.shown = false; root.toplevel = null; root.beside = null; } }

    // Takes the picture while the app is still in front.
    function prepare(w) {
        halt(); rest.stop(); spring.stop(); lift.stop();
        toplevel = null;
        app = Ui.entry(w); toplevel = w; now = full; flat = 0; shown = true; dragging = false;
    }
    function close() {
        halt();
        const target = app ? place(app) : null;
        dragging = false;
        fly(target ?? center(Ui.tile), false, () => { shown = false; });
    }
    function drag(dx, dy) {
        const f = step(0, 620, -dy), w = width * (1 - 0.6 * f), h = height * (1 - 0.6 * f);
        const r = Qt.rect((width - w) / 2 + dx * (0.4 + 0.4 * f), Math.max(20 * f, height + dy * 0.8 - h * 0.98 - 16 * f), w, h);
        if (!grabbedAt) { grabbedAt = Date.now(); gap = Qt.rect(gap.x - r.x, gap.y - r.y, gap.width - r.width, gap.height - r.height); }
        const a = Math.pow(1 - Math.min(1, (Date.now() - grabbedAt) / 220), 2);
        now = Qt.rect(r.x + gap.x * a, r.y + gap.y * a, r.width + gap.width * a, r.height + gap.height * a);
    }
    function back() { const w = toplevel; dragging = false; fly(full, true, () => { if (w) Ui.go(w.workspace.id); else if (Ui.launching) { Ui.go(Ui.free()); return; } rest.restart(); }); }
    // Into the recent apps. The card there takes over once it has its own picture.
    function lie() { dragging = false; fly(slot, true, () => { landed.tries = 0; landed.start(); }, true); }
    Timer { id: landed; property int tries; interval: 16; repeat: true; onTriggered: if (Ui.recentsReady || ++tries > 40) { stop(); root.shown = false; root.toplevel = null; root.flat = 0; } }
    // And from there to the whole screen, as soon as the picture is there.
    function rise(a, w, start) {
        halt();
        spring.stop(); landed.stop(); rest.stop();
        app = a; toplevel = null; toplevel = w; now = start; flat = 1; shown = true; dragging = false;
        lift.tries = 0; lift.start();
    }
    Timer { id: lift; property int tries; interval: 16; repeat: true; onTriggered: if (root.ready || ++tries > 12) { stop(); const w = root.toplevel; Ui.recents = false; root.fly(root.full, true, () => { if (w) Ui.go(w.workspace.id); rest.restart(); }); } }
    Tile {
        readonly property real s: Math.min(root.now.width, root.now.height) / Ui.tile
        x: root.now.x + root.now.width / 2 - Ui.tile / 2; y: root.now.y + root.now.height / 2 - Ui.tile / 2
        scale: Math.min(s, 3.2)
        visible: opacity > 0
        opacity: root.app ? 1 - root.step(0.12, 0.38, root.k) : 0
        icon: root.app?.icon ?? ""
    }
    // The picture, drawn once in its full size and only read by the card.
    ScreencopyView {
        id: shot
        captureSource: root.toplevel?.wayland ?? null
        live: false
        constraintSize: Qt.size(root.width, root.height - 54)
    }
    ShaderEffectSource { id: still; sourceItem: shot; hideSource: true; visible: false; width: shot.width; height: shot.height }
    readonly property var old: kept(toplevel)
    Card {
        at: root.now; whole: root.width; k: root.k; flat: root.flat; app: root.app
        opacity: root.step(0.02, 0.3, root.k)
        has: shot.hasContent || (root.old?.has ?? false)
        sheet: shot.hasContent || !root.old?.has ? shot : root.old.sheet
        picture: shot.hasContent || !root.old?.has ? still : root.old.still
    }

    // Swiping sideways on the line: the app moves with the finger and the one beside it comes along.
    property bool siding: false
    property int way: 0              // 1: the next app, it lies to the right
    property var beside: null
    property real shift: 0           // 1: one whole app to the right
    property real lean: 0            // how much smaller the cards are while they move
    readonly property bool gliding: glide.running
    readonly property var partner: kept(beside)
    function look(step) {
        const u = Ui.used().sort((a, b) => a - b), id = u[u.indexOf(toplevel?.workspace?.id) + step];
        way = step; beside = id === undefined ? null : Ui.windows.find(w => w.workspace?.id === id) ?? null;
    }
    function put() {
        const s = 1 - 0.08 * lean, w = width * s, h = height * s;
        now = Qt.rect((width - w) / 2 + shift * (w + 18), (height - h) / 2, w, h);
    }
    function side(dx) {
        if (!siding) { spring.stop(); lift.stop(); rest.stop(); done = null; way = 0; siding = true; }
        const step = dx < 0 ? 1 : -1;
        if (step !== way) look(step);
        shift = dx / (width + 18) * (beside ? 1 : 0.3);
        lean = 1 - Math.pow(1 - Math.min(1, Math.abs(dx) / 150), 2);
        put();
    }
    // step: 0 back to the app, 1 or -1 to the one beside it. v: points per second
    function sideEnd(step, v) {
        if (step && step !== way) look(step);
        glide.goal = beside ? -step : 0;
        glide.v = Math.max(-7, Math.min(7, v / (width + 18)));
        glide.start();
    }
    // The app that comes, at once: a finger is already there again.
    function settle() {
        const w = glide.goal ? beside : toplevel;
        glide.stop(); siding = false; Ui.go(w.workspace.id);
        return w;
    }
    function halt() { glide.stop(); siding = false; }
    FrameAnimation {
        id: glide
        property real goal
        property real v
        running: false
        onTriggered: {
            let left = Math.min(frameTime, 0.02) * Config.options.settings.animationSpeed;
            root.lean = Math.max(0, root.lean - root.lean * 9 * left);
            while (left > 0) {
                const dt = Math.min(left, 0.004), w = 6.2832 / 0.42;
                left -= dt;
                v += (w * w * (goal - root.shift) - 2 * 0.9 * w * v) * dt;
                root.shift += v * dt;
            }
            if (Math.abs(root.shift - goal) < 0.0015 && Math.abs(v) < 0.05 && root.lean < 0.01) {
                stop();
                root.shift = goal; root.lean = 0;
                if (goal) refresh.w = root.toplevel;
                Ui.go((goal ? root.beside : root.toplevel).workspace.id);
                rest.restart();
            }
            root.put();
        }
    }
    Card {
        readonly property real step: root.now.width + 18
        property real there: root.siding ? 1 : 0
        Behavior on there { enabled: !root.siding && root.dragging; NumberAnimation { duration: 180 } }
        visible: there > 0 && root.beside !== null
        opacity: there
        at: Qt.rect(root.now.x + root.way * step, root.now.y, root.now.width, root.now.height)
        whole: root.width; k: root.k; app: root.beside ? Ui.entry(root.beside) : null
        has: root.partner?.has ?? false; sheet: root.partner?.sheet ?? null; picture: root.partner?.still ?? still
    }

    // A picture of every app from when it was last in front. Taking one holds this program up for
    // 50 ms, so that happens when an app has been in front for a moment and nothing moves here.
    Repeater {
        id: album
        model: ScriptModel { values: Ui.windows.filter(w => w.wayland) }
        Item {
            required property var modelData
            readonly property bool has: copy.hasContent
            readonly property Item sheet: copy
            readonly property Item still: film
            function take() { if (copy.captureSource) copy.captureFrame(); else copy.captureSource = modelData.wayland; }
            ScreencopyView { id: copy; captureSource: null; live: false; constraintSize: Qt.size(root.width, root.height - 54) }
            ShaderEffectSource { id: film; sourceItem: copy; hideSource: true; visible: false; width: copy.width; height: copy.height }
        }
    }
    function kept(w) { for (let i = 0; w && i < album.count; i++) if (album.itemAt(i)?.modelData === w) return album.itemAt(i); return null; }
    Timer {
        id: refresh
        property var w: null         // the app that was just left
        interval: 1500
        onTriggered: {
            if (Ui.onHome || root.touched || root.shown) return;
            const front = Ui.windows.find(w => w.workspace?.id === Ui.workspace);
            root.kept(front)?.take();
            if (w && w !== front) root.kept(w)?.take();
            w = null;
        }
    }
    Connections { target: Ui; function onWorkspaceChanged() { refresh.restart(); } function onWindowsChanged() { refresh.restart(); } }
    readonly property bool ready: shot.hasContent
}
