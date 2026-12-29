import QtQuick
import Quickshell
import Quickshell.Widgets
import qs
import qs.modules.common
import qs.modules.common.widgets
import "swipe.js" as Swipe

// A notification. Pulled to the left, "Clear" grows out of the card and comes off like a drop; pulled
// further, or thrown, it clears at once. What is cleared shrinks into the clock.
Item {
    id: root
    required property var notif
    property bool passive: false    // on the lock screen: clearing only
    property bool own: false        // takes the finger itself; in the notification center Panels.qml does
    property bool lifts: false      // the banner: up puts it away
    property bool dark: Appearance.m3colors.darkmode
    property real solid: 0.4
    property real gap: 0            // room below it
    property point clock: Qt.point(180, 110)    // where it shrinks to, in the window
    signal gone()
    signal lifted()
    readonly property real s: slide.value
    readonly property real tall: Math.max(64, col.height + 26)
    property real shut: 0
    property bool leaving: false
    readonly property var action: root.passive ? null : root.notif?.actions.find(a => a.identifier === "default") ?? null
    implicitHeight: (tall + gap) * (1 - shut)
    z: leaving ? 1 : 0
    // An icon by name comes as a picture too; as an app icon it gets our drawing.
    readonly property string sent: root.notif?.image ?? ""
    readonly property string named: sent.startsWith("image://icon/") ? sent.slice(13).split("?")[0] : ""
    readonly property string app: named || root.notif?.appIcon || root.notif?.desktopEntry || ""
    readonly property string image: named ? "" : sent
    readonly property bool known: app !== "" && (Ui.drawn.includes(app) || Quickshell.iconPath(app, true) !== "")


    // ---- the finger
    property real base
    function begin() { base = slide.value; slide.hold(base); }
    function pull(dx) {
        const x = base + dx;
        slide.hold(x <= 0 ? x : root.action ? x : 60 * (1 - Math.exp(-x / 160)));
    }
    // v: points per second
    function letGo(v) {
        const end = slide.value + v * 0.16;
        if (root.leaving) return;
        if (end < -width * 0.6) leave();
        else if (end < -44) slide.go(-92, v);
        else { if (root.action && end > width * 0.5) use(); slide.go(0, v); }
    }
    function use() { root.action?.invoke(); if (root.action) Ui.close(); }
    function shutUp() { slide.go(0); }
    function leave(wait) {
        if (leaving) return;
        leaving = true;
        later.interval = wait ?? 0; later.start();
    }
    Timer { id: later; onTriggered: { const p = body.mapFromItem(null, root.clock.x, root.clock.y); root.way = Qt.point(p.x - body.width / 2, p.y - body.height / 2); fold.go(1); close.start(); } }
    Glide { id: close; target: root; property: "shut"; to: 1; duration: 420 }
    Swing { id: slide }
    // 1: a dot in the clock
    property point way
    readonly property real fold01: Math.max(0, Math.min(1, fold.value))
    property alias fold: fold
    Swing { id: fold; time: 0.46; damp: root.leaving ? 1 : 0.78; rest: 0.004; onArrived: if (root.leaving) { root.notif?.dismiss(); root.gone(); } }
    property alias lift: rise.value
    Swing { id: rise }
    DragHandler {
        enabled: root.own && !root.leaving
        target: null
        yAxis.enabled: root.lifts
        property string way
        property var track: []
        property point from
        onActiveTranslationChanged: {
            if (!active) return;
            const t = activeTranslation;
            if (!way) { way = Math.abs(t.x) > Math.abs(t.y) ? "side" : "up"; from = Qt.point(t.x, t.y); track = []; root.begin(); }
            track = [...track.filter(q => Date.now() - q[0] < 200), [Date.now(), t.x, t.y]];
            if (way === "side") root.pull(t.x - from.x); else { const y = t.y - from.y; rise.hold(y < 0 ? y : 40 * (1 - Math.exp(-y / 120))); }
        }
        onActiveChanged: {
            if (active) { way = ""; return; }
            if (!track.length) return;
            const v = Swipe.speed(track, Date.now(), 80);
            if (way === "side") root.letGo(v.x * 1000);
            else if (rise.value + v.y * 160 < -24) root.lifted();
            else rise.go(0, v.y * 1000);
        }
    }

    // ---- what one sees
    Item {
        id: body
        width: root.width; height: root.tall
        opacity: 1 - Math.max(0, root.fold01 - 0.6) / 0.4
        // The width goes first, then the rest: it is sucked in.
        transform: [
            Scale { origin.x: body.width / 2; origin.y: body.height / 2; xScale: 1 - 0.95 * Math.pow(Math.max(0, fold.value), 0.8) + Math.max(0, -fold.value) * 0.3; yScale: 1 - 0.85 * Math.max(0, fold.value) + Math.max(0, -fold.value) * 0.3 },
            Translate { x: root.way.x * root.fold01 * root.fold01; y: root.way.y * root.fold01 + rise.value }
        ]
        ShaderEffect {
            id: pane
            x: -16; width: parent.width + 32; height: parent.height
            readonly property real cover: root.solid + (1 - root.solid) * (0.10 + 0.72 * Config.options.phone.glass)
            readonly property color ink: root.dark || cover < 0.5 ? "white" : "black"
            // 0: the button is still a part of the card, 1: it has come off
            readonly property real off: Math.max(0, Math.min(1, (-root.s - 34) / 44))
            property real radius: 24
            property real shine: 0.75
            property real melt: 22 - 11 * off
            property size size: Qt.size(width, height)
            property vector4d one: Qt.vector4d(16 + root.s, 0, root.width, height)
            property vector4d two: { const x = root.width + root.s + 10 * off - 48 * (1 - off); return root.s < -1 ? Qt.vector4d(16 + x, 0, Math.max(0, root.width - x), height) : Qt.vector4d(0, 0, 0, 0); }
            property color tint: root.dark ? Qt.rgba(0.09, 0.09, 0.11, cover) : Qt.rgba(0.97, 0.97, 0.98, cover)
            property real glow: tap.pressed ? 1 : 0
            Behavior on glow { NumberAnimation { duration: 160 } }
            property point finger: Qt.point(tap.mouseX + 16, tap.mouseY)
            fragmentShader: Qt.resolvedUrl("shaders/melt.frag.qsb")
        }
        StyledText {
            readonly property real room: -root.s - 10
            visible: opacity > 0
            opacity: pane.off
            x: root.width - room + (room - width) / 2; anchors.verticalCenter: parent.verticalCenter
            scale: 0.7 + 0.3 * pane.off
            text: root.notif?.appName === "Desktop" && !Desk.on ? "Clear" : root.notif?.ongoing ? "Quit" : "Clear"; color: pane.ink; font.weight: Font.DemiBold
        }
        MouseArea {
            id: tap
            anchors.fill: parent
            enabled: !root.passive || root.s < -40
            onClicked: e => { if (root.s < -40 && e.x > root.width + root.s) root.leave(); else if (root.s !== 0) root.shutUp(); else root.use(); }
        }
        Item {
            x: root.s; width: parent.width; height: parent.height
            Item {
                x: 13; y: 13; width: 38; height: 38
                ClippingRectangle { anchors.fill: parent; visible: root.image !== ""; radius: 10; color: "transparent"; Image { anchors.fill: parent; source: root.image; sourceSize: Qt.size(76, 76); fillMode: Image.PreserveAspectCrop } }
                Tile { visible: root.image === "" && root.known; size: 38; icon: root.known ? root.app : "" }
                Badge { visible: root.image === "" && !root.known; size: 38; symbol: ({ Battery: "battery_android_full", Desktop: "desktop_windows" })[root.notif?.appName] ?? "notifications"; tone: ({ Battery: "#34c759", Desktop: "#0a84ff" })[root.notif?.appName] ?? "#ff3b30" }
            }
            Column {
                id: col
                anchors { left: parent.left; leftMargin: 62; right: parent.right; rightMargin: 16; top: parent.top; topMargin: 13 }
                spacing: 1
                StyledText { width: parent.width; elide: Text.ElideRight; text: root.notif?.summary ?? ""; color: pane.ink; font.weight: Font.DemiBold }
                StyledText { width: parent.width; elide: Text.ElideRight; visible: text !== ""; text: root.notif?.body ?? ""; textFormat: Text.PlainText; wrapMode: Text.Wrap; maximumLineCount: 4; color: pane.ink; opacity: 0.85; font.pixelSize: Appearance.font.pixelSize.smallie }
                Row {
                    spacing: 6
                    topPadding: 6
                    visible: buttons.count > 0 && !root.passive
                    Repeater {
                        id: buttons
                        model: (root.notif?.actions ?? []).filter(a => a.identifier !== "default")
                        Rectangle {
                            id: act
                            required property var modelData
                            width: words.width + 28; height: 32; radius: 16
                            color: Qt.alpha(pane.ink, tap.pressed ? 0.3 : 0.16)
                            transform: Jelly { body: act; down: tap.pressed; finger: Qt.point(tap.mouseX, tap.mouseY) }
                            StyledText { id: words; anchors.centerIn: parent; text: act.modelData.text; color: pane.ink; font { pixelSize: Appearance.font.pixelSize.smallie; weight: Font.DemiBold } }
                            MouseArea { id: tap; anchors.fill: parent; onClicked: act.modelData.invoke() }
                        }
                    }
                }
            }
        }
    }
}
