import QtQuick
import Quickshell.Io
import qs.modules.common
import qs.modules.common.widgets

// A page of the viewer.
Item {
    id: root
    property var item: null
    property bool current: false
    property bool bars: true
    signal tapped()
    signal dismissed()
    readonly property bool video: item?.v ?? false
    readonly property bool busy: pinch.active || zoom > 1.01 || down.active || (film.item?.seeking ?? false)
    readonly property string measure: video ? film.item?.measure ?? "" : pic.item?.implicitWidth ? (pic.item.real.width + " x " + pic.item.real.height) : ""
    clip: true

    // zoom and place of the picture, from the middle
    property real zoom: 1
    property real px: 0
    property real py: 0
    readonly property real most: 8
    readonly property size fit: {
        const p = pic.item, w = p?.implicitWidth ?? 0, h = p?.implicitHeight ?? 0;
        if (!w || !h) return Qt.size(width, height);
        const f = Math.min(width / w, height / h);
        return Qt.size(w * f, h * f);
    }
    function hold() {
        const x = Math.max(0, (fit.width * zoom - width) / 2), y = Math.max(0, (fit.height * zoom - height) / 2);
        px = Math.max(-x, Math.min(x, px)); py = Math.max(-y, Math.min(y, py));
    }
    function calm() { zoom = 1; px = 0; py = 0; }
    onCurrentChanged: if (!current) calm()
    onWidthChanged: calm()

    Item {
        width: parent.width; height: parent.height
        x: root.px; y: root.py + (root.zoom <= 1.01 ? Math.max(0, down.activeTranslation.y) : 0)
        scale: root.zoom
        Behavior on scale { enabled: !pinch.active; NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

        Loader {
            id: pic
            anchors.fill: parent
            active: !root.video && root.item !== null
            sourceComponent: root.item?.p.toLowerCase().endsWith(".gif") ? moving : still
        }
        Component {
            id: still
            Image {
                readonly property size real: Qt.size(implicitWidth, implicitHeight)
                source: root.item.o ? (copy.path ? Media.url(copy.path) : "") : Media.url(root.item.p)
                fillMode: Image.PreserveAspectFit
                autoTransform: true
                asynchronous: true
                mipmap: true
            }
        }
        Component {
            id: moving
            AnimatedImage {
                readonly property size real: Qt.size(implicitWidth, implicitHeight)
                source: Media.url(root.item.p)
                fillMode: Image.PreserveAspectFit
                playing: root.current
                asynchronous: true
            }
        }
        Loader {
            id: film
            anchors.fill: parent
            active: root.video && root.current
            source: "Film.qml"
            onLoaded: item.source = Media.url(root.item.p)
        }
        Image { visible: root.video && !(film.item?.showing ?? false); anchors.fill: parent; source: root.video ? Media.small(root.item) : ""; fillMode: Image.PreserveAspectFit; opacity: 0.6 }
    }
    StyledText {
        visible: !root.video && (pic.item?.status === Image.Error || copy.failed)
        anchors.centerIn: parent; color: "white"; text: "This picture cannot be shown"
    }
    // Kinds Qt cannot read
    Process {
        id: copy
        property string path
        property bool failed: false
        running: (root.item?.o ?? false) && root.current && !path && !failed
        command: ["phone-gallery-index", "show", root.item?.p ?? ""]
        stdout: SplitParser { onRead: line => { copy.path = JSON.parse(line).show; copy.failed = !copy.path; } }
        onExited: if (!path) failed = true
    }

    PinchHandler {
        id: pinch
        enabled: !root.video
        target: null
        property real from: 1
        property point off
        onActiveChanged: { if (active) { from = root.zoom; off = Qt.point(root.px, root.py); } else if (root.zoom <= 1.01) root.calm(); else root.hold(); }
        onActiveScaleChanged: move()
        onActiveTranslationChanged: move()
        // What is between the fingers stays there.
        function move() {
            if (!active) return;
            const z = Math.max(0.7, Math.min(root.most, from * activeScale)), k = z / from;
            const cx = centroid.pressPosition.x - root.width / 2, cy = centroid.pressPosition.y - root.height / 2;
            root.zoom = z;
            root.px = cx - (cx - off.x) * k + activeTranslation.x;
            root.py = cy - (cy - off.y) * k + activeTranslation.y;
        }
    }
    DragHandler {
        id: pan
        enabled: root.zoom > 1.01 && !pinch.active
        target: null
        property point off
        onActiveChanged: if (active) off = Qt.point(root.px, root.py)
        onActiveTranslationChanged: if (active) { root.px = off.x + activeTranslation.x; root.py = off.y + activeTranslation.y; root.hold(); }
    }
    DragHandler {
        id: down
        enabled: root.zoom <= 1.01 && !pinch.active && !(film.item?.seeking ?? false)
        target: null
        xAxis.enabled: false
        yAxis.minimum: 0
        property real far: 0
        onActiveTranslationChanged: if (active) far = activeTranslation.y
        onActiveChanged: { if (active) far = 0; else if (far > 110) root.dismissed(); }
    }
    TapHandler {
        // A double tap goes closer, so a single one waits a moment.
        onTapped: (e, b) => {
            if (tapCount === 2 && !root.video) {
                one.stop();
                if (root.zoom > 1.01) { root.calm(); return; }
                root.zoom = 2.5;
                root.px = -(e.position.x - root.width / 2) * 1.5; root.py = -(e.position.y - root.height / 2) * 1.5;
                root.hold();
            } else one.restart();
        }
    }
    Timer { id: one; interval: root.video ? 0 : 220; onTriggered: root.tapped() }
    Binding { target: film.item; property: "bars"; value: root.bars; when: film.item !== null }
}
