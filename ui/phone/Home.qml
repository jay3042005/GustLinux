import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import qs
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets

PanelWindow {
    screen: Ui.screen
    id: win
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Bottom
    WlrLayershell.namespace: "phone-home"
    // Exclusive takes the keyboard for Search, but would then keep every touch from the on-screen keyboard.
    WlrLayershell.keyboardFocus: Ui.drawer <= 0 ? WlrKeyboardFocus.None : taking.running ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.OnDemand
    readonly property bool searching: Ui.drawer > 0
    onSearchingChanged: if (searching) taking.restart()
    Timer { id: taking; interval: 400 }
    color: "black"
    property var menuApp: null
    property bool sure: false
    onMenuAppChanged: { sure = false; if (menuApp) { const r = place(menuApp); held.app = menuApp; held.from = Ui.drawer > 0 || !r ? Qt.rect((width - Ui.tile) / 2, 230, Ui.tile, Ui.tile) : r; } }

    Image {
        id: paper
        anchors.fill: parent
        source: "file://" + Config.options.background.wallpaperPath
        sourceSize: Qt.size(720, 1600)
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        scale: 1 + 0.08 * zoom.k
    }
    Frost { id: frost }

    // Where an app sits, and brings its page to the front. null: not on the home screen.
    function place(app) {
        let at = null;
        for (let n = 0; n < docked.count; n++) if (docked.itemAt(n)?.app.id === app.id) at = docked.itemAt(n);
        if (!at) {
            const page = Ui.pages.findIndex(p => p.some(a => a.id === app.id));
            if (page < 0) return null;
            pager.currentIndex = page; // first: the other way round the view can stay where it was
            pager.positionViewAtIndex(page, ListView.Beginning);
            pager.forceLayout();
            at = pager.itemAtIndex(page)?.icon(app.id) ?? null;
        }
        if (!at) return null;
        const p = at.mapToItem(desk, (at.width - at.tile) / 2, 0);
        return Qt.rect(p.x, p.y, at.tile, at.tile);
    }

    Item {
        id: desk
        anchors.fill: parent
        readonly property real gone: Math.max(Ui.recents ? 0 : zoom.siding ? 1 : zoom.k, Ui.drawer, recent.p)
        // After unlocking, the icons land from above.
        property real landed: Power.locked ? 0 : 1
        Behavior on landed { enabled: !Power.locked; Glide {} }
        opacity: (1 - gone) * Math.min(1, landed * 1.6)
        scale: (1 - 0.12 * zoom.k) * (1.28 - 0.28 * landed) * (1 - 0.06 * Math.max(Ui.drawer, recent.p))
        // Kept as one picture, also while it is not seen: fading thirty icons one by one, and
        // building them again on the way back, cost the first frames of every movement.
        layer { enabled: true; smooth: true }

        MouseArea { anchors.fill: parent; onPressAndHold: Ui.settings("style") }
        DragHandler {
            enabled: desk.gone < 1
            target: null
            property vector2d moved  // Qt clears the translation before active turns false
            onActiveTranslationChanged: if (active) moved = activeTranslation
            xAxis.enabled: false
            onActiveChanged: if (!active && moved.y > 40) Ui.drawer = 1
        }

        // Pages of apps. The first one also has the clock and the cards.
        ListView {
            id: pager
            anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: 44; bottom: pill.top; bottomMargin: 6 }
            orientation: ListView.Horizontal
            snapMode: ListView.SnapOneItem
            highlightRangeMode: ListView.StrictlyEnforceRange
            highlightMoveDuration: 300; highlightMoveVelocity: -1
            preferredHighlightBegin: 0; preferredHighlightEnd: 0
            cacheBuffer: Math.ceil(width)
            model: Ui.pages.length
            Connections { target: Ui; function onFirstPage() { pager.currentIndex = 0; } }
            delegate: Item {
                id: page
                required property int index
                // 1: a page to the right, 0: in front, -1: a page to the left. While a page moves its icons
                // pull apart, the ones in front run ahead, and they close up again when it comes to rest.
                readonly property real away: Math.max(-1, Math.min(1, index - pager.contentX / Math.max(1, pager.width)))
                width: pager.width; height: pager.height
                function icon(id) { for (let n = 0; n < icons.count; n++) if (icons.itemAt(n)?.app.id === id) return icons.itemAt(n); return null; }
                Loader {
                    active: page.index === 0 && HomeGrid.cards
                    anchors { left: parent.left; right: parent.right; top: parent.top; bottom: grid.top; topMargin: 6; bottomMargin: 14 }
                    sourceComponent: Widgets { frost: frost; shift: -pager.contentX }
                }
                Grid {
                    id: grid
                    x: HomeGrid.left
                    y: page.index === 0 ? page.height - height : 8
                    columns: HomeGrid.columns
                    Repeater {
                        id: icons
                        model: Ui.pages[page.index] ?? []
                        AppIcon {
                            required property var modelData
                            required property int index
                            readonly property int column: index % HomeGrid.columns
                            app: modelData; width: HomeGrid.across; height: HomeGrid.down; onWallpaper: true
                            label: Config.options.phone.homeNames || coming
                            transform: Translate { x: page.away * (66 / (HomeGrid.columns - 1) * (page.away > 0 ? column : HomeGrid.columns - 1 - column) + 5 * Math.floor(index / HomeGrid.columns)) }
                            onHeld: win.menuApp = app
                        }
                    }
                }
            }
        }

        // Search, or the page dots while the pages move
        Glass {
            id: pill
            frost: frost
            readonly property bool dots: pager.moving || linger.running
            anchors { horizontalCenter: parent.horizontalCenter; bottom: dock.top; bottomMargin: 12 }
            width: (dots ? marks.width : words.width) + 24; height: 28; radius: 14
            Behavior on width { Spring {} }
            Timer { id: linger; interval: 900 }
            Connections { target: pager; function onMovingChanged() { if (!pager.moving) linger.restart(); } }
            Row {
                id: words
                anchors.centerIn: parent; spacing: 4
                opacity: pill.dots ? 0 : 1
                Behavior on opacity { NumberAnimation { duration: 150 } }
                MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; text: "search"; iconSize: 16; color: pill.ink }
                StyledText { anchors.verticalCenter: parent.verticalCenter; text: "Search"; font { pixelSize: Appearance.font.pixelSize.smaller; weight: Font.Medium } color: pill.ink }
            }
            Row {
                id: marks
                // With many pages the dots move together, so that they stay on the screen.
                readonly property real step: Math.min(13, (desk.width - 72) / Math.max(1, Ui.pages.length))
                readonly property real dot: Math.min(7, step * 0.6)
                anchors.centerIn: parent; spacing: step - dot
                opacity: pill.dots ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 150 } }
                Repeater {
                    model: Ui.pages.length
                    Rectangle { width: marks.dot; height: width; radius: width / 2; color: pill.ink; opacity: 0.4 }
                }
            }
            // The mark flows from dot to dot with the finger.
            Rectangle {
                readonly property real at: Math.max(0, Math.min(Ui.pages.length - 1, pager.contentX / Math.max(1, pager.width)))
                readonly property real rest: at % 1
                readonly property real from: marks.step * (Math.floor(at) + Math.max(0, 2 * rest - 1))
                x: marks.x + from; anchors.verticalCenter: parent.verticalCenter
                width: marks.step * (Math.floor(at) + Math.min(1, 2 * rest)) - from + marks.dot; height: marks.dot; radius: height / 2
                color: pill.ink; opacity: marks.opacity
            }
            transform: Jelly { id: jelly; body: pill; down: look.pressed; finger: Qt.point(look.mouseX - 8, look.mouseY - 8) }
            glow: jelly.part; finger: jelly.finger
            MouseArea { id: look; anchors { fill: parent; margins: -8 } onClicked: Ui.drawer = 1 }
        }

        Glass {
            id: dock
            frost: frost
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 12; bottomMargin: 30 }
            height: HomeGrid.dock; radius: height * 0.44
            Row {
                anchors { horizontalCenter: parent.horizontalCenter; verticalCenter: parent.verticalCenter }
                Repeater {
                    id: docked
                    model: Ui.dockApps
                    AppIcon { required property var modelData; width: HomeGrid.slot; app: modelData; label: false; onHeld: win.menuApp = app }
                }
            }
        }
    }

    // The wallpaper turns to frosted glass behind the recent apps, the search and the menu.
    ShaderEffect { anchors.fill: parent; property var source: frost.soft; visible: opacity > 0; opacity: Math.max(recent.p, Math.min(1, Ui.drawer * 1.4), held.m) }
    Rectangle { anchors.fill: parent; visible: opacity > 0; color: "black"; opacity: 0.28 * Math.max(recent.p, Ui.drawer, held.m) }
    Loader {
        id: recent
        property real p: Ui.recents ? 1 : Ui.peek ? 0.6 : 0
        Behavior on p { Glide {} }
        anchors.fill: parent
        // Always there, so nothing has to load while the finger is moving.
        opacity: p
        visible: p > 0 || zoom.dragging
        sourceComponent: Recents { shown: recent.p; enabled: Ui.recents }
    }

    Search { onHeld: app => win.menuApp = app }
    Zoom { id: zoom; place: win.place; Component.onCompleted: Ui.zoom = zoom }

    // Long press menu: the icon stays where it is, the menu opens out of it.
    MouseArea {
        id: held
        property var app: null
        property rect from
        property real m: win.menuApp ? 1 : 0
        Behavior on m { Glide {} }
        readonly property bool above: from.y + from.height + 12 + pane.height > height - 40
        anchors.fill: parent
        visible: m > 0.01
        opacity: Math.min(1, m * 1.5)
        onClicked: win.menuApp = null
        Tile { x: held.from.x; y: held.from.y; size: held.from.width; icon: held.app?.icon ?? ""; scale: 1 + 0.14 * held.m }
        Glass {
            id: pane
            width: 252; height: menu.height + 12
            x: Math.max(14, Math.min(parent.width - width - 14, held.from.x + held.from.width / 2 - width / 2))
            y: Math.max(36, held.above ? held.from.y - height - 14 : held.from.y + held.from.height + 14)
            radius: 26; solid: 0.72
            transform: Scale { origin.x: held.from.x + held.from.width / 2 - pane.x; origin.y: held.above ? pane.height : 0; xScale: 0.3 + 0.7 * held.m; yScale: 0.3 + 0.7 * held.m }
            Column {
                id: menu
                anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: 6 }
                StyledText { x: 20; width: parent.width - 40; height: 36; elide: Text.ElideRight; text: held.app?.name ?? ""; color: pane.ink; opacity: 0.6; font { pixelSize: Appearance.font.pixelSize.smallie; weight: Font.DemiBold } }
                Repeater {
                    model: !held.app ? [] : held.app.pending ? [
                        { icon: "storefront", text: "Show in the App Store", run: a => Ui.store(a.key) },
                        { icon: "close", text: "Stop installing", run: a => Store.cancel(a.key) }
                    ] : [
                        { icon: "open_in_new", text: "Open", run: a => Ui.launch(a) },
                        { icon: "home", text: Config.options.phone.pinned.includes(held.app.id) ? "Move to Other Pages" : "Move to First Page", run: a => Ui.togglePin("pinned", a.id) },
                        { icon: "dock_to_bottom", text: Config.options.phone.dock.includes(held.app.id) ? "Remove from Dock" : "Add to Dock", run: a => Ui.togglePin("dock", a.id) },
                        ...(Store.keyOf(held.app.id) ? [{ icon: "delete", bad: true, text: win.sure ? "Tap again: app and data" : "Remove App", run: a => { if (win.sure) Store.remove(Store.keyOf(a.id)); else return win.sure = true; } }] : [])
                    ]
                    Item {
                        id: entry
                        required property var modelData
                        readonly property color ink: modelData.bad ? Appearance.colors.colError : pane.ink
                        width: menu.width; height: 46
                        Rectangle { anchors { fill: parent; leftMargin: 6; rightMargin: 6 } radius: 20; color: pane.ink; opacity: press.pressed ? 0.12 : 0 }
                        MaterialSymbol { x: 20; anchors.verticalCenter: parent.verticalCenter; text: entry.modelData.icon; iconSize: 21; color: entry.ink }
                        StyledText { x: 52; anchors.verticalCenter: parent.verticalCenter; text: entry.modelData.text; color: entry.ink }
                        MouseArea { id: press; anchors.fill: parent; onClicked: if (entry.modelData.run(held.app) !== true) win.menuApp = null }
                    }
                }
            }
        }
    }
}
