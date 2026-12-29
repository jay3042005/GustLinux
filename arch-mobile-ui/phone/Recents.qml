import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import qs
import qs.modules.common
import qs.modules.common.widgets
import "swipe.js" as Swipe

// Recent apps, part of the home screen. Sideways goes through them, up throws one away and ends it.
Item {
    id: root
    property real shown: 0          // 0 .. 1
    Component.onDestruction: Ui.recentsReady = false
    readonly property var order: Ui.windows.filter(w => w.wayland).slice().sort((a, b) => {
        const h = i => { const k = Ui.history.indexOf(i.workspace?.id ?? 0); return k < 0 ? 999 : k; };
        return h(a) - h(b);
    })
    // Thrown away: the others close the gap at once, the window goes a moment later.
    property var thrown: []
    readonly property var live: order.filter(w => !thrown.includes(w))
    onOrderChanged: if (thrown.some(w => !order.includes(w))) thrown = thrown.filter(w => order.includes(w))
    onLiveChanged: {
        if (!live.length && thrown.length) empty.restart();
        else if (!wiping && roll.goal > live.length - 1) roll.go(Math.max(0, live.length - 1));
    }
    property bool wiping: false     // Close All: the gaps stay open
    // Taking a picture holds everything up for up to 50 ms, so that waits until nothing moves.
    // Until then the cards show their last one.
    readonly property bool calm: Ui.recents && shown >= 1 && !Ui.zoom.flying && !hand.pressed && !roll.running && thrown.length === 0
    readonly property bool wanted: Ui.recents || shown > 0 || Ui.zoom.dragging
    signal opened()
    onWantedChanged: { wiping = false; if (wanted) { roll.goal = 0; roll.hold(0); opened(); } else Ui.recentsReady = false; }

    // Which card is in the middle: 0 the latest, higher ones are older and lie to the left.
    readonly property real step: 266
    Swing { id: roll; time: 0.44; damp: 1; rest: 0.002 }
    function each(f) { for (let i = 0; i < cards.count; i++) { const c = cards.itemAt(i); if (c) f(c); } }
    function cardAt(x, y) {
        let best = null;
        if (y > 84 && y < 690) each(c => { if (c.visible && !c.leaving && x > c.edge && x < c.edge + 252 * c.small && (!best || c.slot < best.slot)) best = c; });
        return best;
    }
    function wipe() {
        wiping = true;
        let n = 0;
        each(c => { if (c.leaving) return; if (c.visible) c.leave(-2200, 55 * n++); else c.finish(); });
    }
    Timer { id: empty; interval: 260; onTriggered: if (Ui.recents && !root.live.length) Ui.home() }

    // One finger area for everything. The direction is decided once and kept, so a thumb that
    // moves in an arc still throws the card instead of turning to the next one.
    MouseArea {
        id: hand
        anchors.fill: parent
        property var track: []
        property string way
        property var card: null
        property point from
        property real base
        property bool stopped        // the touch only stopped the movement
        function now(e) { return [Date.now(), e.x - from.x, e.y - from.y]; }
        onPressed: e => {
            way = ""; from = Qt.point(e.x, e.y); track = [[Date.now(), 0, 0]];
            stopped = roll.running && Math.abs(roll.v) > 0.4;
            card = root.cardAt(e.x, e.y);
        }
        onPositionChanged: e => {
            let s = now(e);
            if (!way) {
                if (Math.hypot(s[1], s[2]) < 7) return;
                way = card && Math.abs(s[2]) > Math.abs(s[1]) * 0.6 ? "throw" : "side";
                from = Qt.point(e.x, e.y); track = []; s = now(e);
                base = way === "throw" ? card.up : roll.value;
                if (way === "side") roll.hold(base);
            }
            track = [...track.filter(q => s[0] - q[0] < 200), s];
            if (way === "throw") card?.pull(base + s[2]);
            else {
                const at = base + s[1] / root.step, end = Math.max(0, root.live.length - 1);
                roll.hold(at < 0 ? at * 0.35 : at > end ? end + (at - end) * 0.35 : at);
            }
        }
        onReleased: {
            if (!way) return;
            const v = Swipe.speed(track, Date.now(), 80);
            if (way === "throw") card?.letGo(v.y * 1000);
            else {
                // At most two cards further than where the finger left it.
                const to = Math.round(roll.value + Math.max(-2, Math.min(2, v.x * 190 / root.step)));
                roll.go(Math.max(0, Math.min(root.live.length - 1, to)), v.x * 1000 / root.step);
            }
        }
        onCanceled: { if (way === "throw") card?.letGo(0); else if (way) roll.go(Math.max(0, Math.min(root.live.length - 1, Math.round(roll.value)))); }
        onClicked: { if (way || stopped) return; if (card) card.open(); else Ui.home(); }
    }

    Item {
        y: 96; width: parent.width; height: 600
        transform: Translate { x: -110 * (1 - root.shown) }
        Repeater {
            id: cards
            model: ScriptModel { values: root.order } // keeps the cards when the order is worked out again
            delegate: Item {
                id: card
                required property var modelData
                readonly property var app: Ui.entry(modelData)
                readonly property int spot: root.live.indexOf(modelData)
                property int slot: 0
                onSpotChanged: if (spot >= 0 && !root.wiping) slot = spot
                Component.onCompleted: { slot = Math.max(0, spot); ready = true; }
                property bool ready: false
                property real at: slot
                Behavior on at { enabled: card.ready && root.shown >= 1 && root.wanted; Glide { duration: 400 } }
                // Cards to the left slide under the one in front and get smaller, like a fanned out stack.
                readonly property real t: at - roll.value
                readonly property real under: Math.max(0, t)
                readonly property real small: 1 - 0.07 * Math.min(3, under)
                readonly property real edge: (root.width - 252) / 2 - t * root.step + under * 150 + 126 * (1 - small)
                visible: under < 3.4 && t > -1.5 && up > -760
                z: -slot
                x: edge; width: 252; height: 600
                transform: Scale { origin.y: 307; xScale: card.small; yScale: card.small }

                // ---- up
                readonly property real up: lift.value
                property bool leaving: false
                Swing { id: lift; time: card.leaving ? 0.36 : 0.42; damp: card.leaving ? 1 : 0.8; onValueChanged: if (card.leaving && value < -640) card.finish() }
                function pull(y) { if (!leaving) lift.hold(y < 0 ? y : 26 * (1 - Math.exp(-y / 90))); }
                // Counted is where the card would come to rest: a flick is as good as a pull.
                function letGo(v) { if (leaving) return; if (v < 250 && up + v * 0.17 < -85) leave(v); else lift.go(0, v); }
                function leave(v, wait) {
                    leaving = true;
                    if (wait) { later.v = v; later.interval = wait; later.start(); } else go(v);
                }
                function go(v) { root.thrown = [...root.thrown, modelData]; lift.go(-900, Math.min(v, -900)); }
                Timer { id: later; property real v; onTriggered: card.go(v) }
                function finish() {
                    if (stays.running) return;
                    leaving = true; lift.hold(-900); stays.start();
                    if (!root.thrown.includes(modelData)) root.thrown = [...root.thrown, modelData];
                    Ui.quit(modelData);
                }
                // Something kept it alive after all.
                Timer { id: stays; interval: 5000; onTriggered: { card.leaving = false; root.thrown = root.thrown.filter(w => w !== card.modelData); lift.go(0); } }
                function open() {
                    if (!modelData.workspace) return;
                    if (Config.options.phone.fastLaunch && app && !Ui.own.includes(app.id)) {
                        Ui.recents = false; Ui.go(modelData.workspace.id); return;
                    }
                    const p = shot.mapToItem(null, 0, 0);
                    if (app) Ui.zoom.rise(app, modelData, Qt.rect(p.x, p.y, 252 * small, 530 * small)); else Ui.go(modelData.workspace.id);
                }

                Item {
                    y: card.up; width: parent.width; height: parent.height
                    opacity: 1 - Math.max(0, Math.min(1, (-card.up - 260) / 380))
                    Row {
                        x: 8; spacing: 8
                        Tile { size: 32; icon: card.app?.icon ?? "" }
                        StyledText { anchors.verticalCenter: parent.verticalCenter; width: 196; elide: Text.ElideRight; opacity: 1 - Math.min(1, card.under * 1.6); font.weight: Font.DemiBold; color: "white"; text: card.app?.name ?? card.modelData.title }
                    }
                    ClippingRectangle {
                        id: shot
                        y: 42
                        width: 252; height: 530
                        radius: 36
                        color: Appearance.m3colors.m3surfaceContainer
                        // Hidden while Zoom.qml draws this very card on its way in or out.
                        visible: !(Ui.zoom.shown && Ui.zoom.ready && Ui.zoom.toplevel === card.modelData)
                        ScreencopyView {
                            id: picture
                            anchors.horizontalCenter: parent.horizontalCenter
                            captureSource: null; live: false; constraintSize: Qt.size(252, 530)
                            onHasContentChanged: if (card.slot === 0) Ui.recentsReady = hasContent
                        }
                        // One new picture for each time the recent apps are opened, the ones in sight first.
                        property bool fresh: false
                        Connections { target: root; function onOpened() { shot.fresh = false; } }
                        Timer {
                            interval: 1 + card.slot * 120
                            running: root.calm && !shot.fresh && Math.abs(card.t) < 3.4
                            onTriggered: {
                                // The first card takes over from Zoom.qml, which waits for a new picture.
                                shot.fresh = true;
                                if (picture.captureSource && !(card.slot === 0 && Ui.zoom.shown)) { picture.captureFrame(); return; }
                                picture.captureSource = null; picture.captureSource = card.modelData.wayland;
                            }
                        }
                    }
                }
            }
        }
    }
    StyledText { visible: opacity > 0; opacity: cards.count === 0 ? 1 : 0; anchors.centerIn: parent; text: "No Recent Apps"; color: "white"; font { pixelSize: Appearance.font.pixelSize.larger; weight: Font.DemiBold } Behavior on opacity { NumberAnimation { duration: 200 } } }
    Glass {
        visible: opacity > 0
        opacity: root.live.length > 0 && !root.wiping ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 160 } }
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 54 }
        width: 116; height: 42; radius: 21
        dark: true
        id: all
        transform: Jelly { id: jelly; body: all; down: wipe.pressed; finger: Qt.point(wipe.mouseX - 6, wipe.mouseY - 6) }
        glow: jelly.part; finger: jelly.finger
        StyledText { anchors.centerIn: parent; text: "Close All"; color: "white"; font.weight: Font.DemiBold }
        MouseArea { id: wipe; anchors { fill: parent; margins: -6 } onClicked: root.wipe() }
    }
}
