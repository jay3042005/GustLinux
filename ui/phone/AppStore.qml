import QtQuick
import QtQuick.Layouts
import Quickshell
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets

// The App Store. A normal window, so it behaves like every other app.
FloatingWindow {
    id: win
    title: "App Store"
    visible: Ui.storeOpen
    updatesEnabled: Ui.seen(title)
    onClosed: Ui.storeOpen = false
    color: Appearance.m3colors.m3background
    onVisibleChanged: if (visible) Store.refresh(); else Store.page = ""
    property bool fit: true          // only apps made for a small screen
    property string kind: ""
    property string term: ""

    function pick(ok, n) { const out = []; for (const a of Store.apps) if (ok(a) && out.push(a) >= n) break; return out; }
    readonly property bool built: Store.apps.length > 0
    readonly property var phone: pick(a => a.fit && !a.cats.includes("Game"), 40)
    readonly property var stars: phone.filter(a => a.shot)
    readonly property var star: stars[Math.floor(DateTime.clock.date.getTime() / 86400000) % Math.max(1, stars.length)] ?? null
    readonly property var games: pick(a => a.fit && a.cats.includes("Game"), 5)
    readonly property var hot: Store.apps.filter(a => a.hot !== undefined && a.fit).sort((a, b) => a.hot - b.hot).slice(0, 5)
    readonly property var fresh: Store.apps.filter(a => a.new !== undefined && a.fit).sort((a, b) => a.new - b.new).slice(0, 5)
    readonly property var mine: Object.keys(Store.installed).map(i => Store.byId[i]).filter(a => a).sort((a, b) => a.name.localeCompare(b.name))
    readonly property var shown: {
        if (Store.tab === "search") {
            const t = term.trim().toLowerCase();
            if (t.length < 2) return [];
            const rate = a => { const n = a.name.toLowerCase(); return n === t ? 0 : n.startsWith(t) ? 1 : n.includes(t) ? 2 : a.sum.toLowerCase().includes(t) ? 3 : 9; };
            return Store.apps.map(a => [rate(a), a]).filter(x => x[0] < 9).sort((x, y) => x[0] - y[0] || y[1].fit - x[1].fit || y[1].rank - x[1].rank).slice(0, 60).map(x => x[1]);
        }
        const game = Store.tab === "games";
        if (!game && Store.tab !== "apps") return [];
        return Store.apps.filter(a => a.cats.includes("Game") === game && (!fit || a.fit) && (game || !kind || a.cats.includes(kind)));
    }

    component Title: StyledText { font { family: Appearance.font.family.title; pixelSize: 32; weight: Font.Bold } color: Appearance.m3colors.m3onBackground }
    component Chip: Rectangle {
        id: chip
        property string text
        property bool on
        signal tapped()
        width: word.width + 26; height: 34; radius: 17
        color: on ? Appearance.colors.colPrimary : Appearance.colors.colLayer1
        StyledText { id: word; anchors.centerIn: parent; text: chip.text; color: chip.on ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer1; font { pixelSize: Appearance.font.pixelSize.smallie; weight: Font.Medium } }
        transform: Jelly { body: chip; down: press.pressed; finger: Qt.point(press.mouseX, press.mouseY) }
        MouseArea { id: press; anchors.fill: parent; onClicked: chip.tapped() }
    }
    component Shelf: Rectangle {
        id: shelf
        property string name
        property var list
        property string more: ""
        visible: list.length > 0
        width: parent?.width ?? 0
        height: rows.height + 58
        radius: 24
        color: Appearance.colors.colLayer1
        StyledText { x: 16; y: 14; text: shelf.name; color: Appearance.m3colors.m3onSurface; font { pixelSize: Appearance.font.pixelSize.larger; weight: Font.DemiBold } }
        StyledText { visible: shelf.more !== ""; anchors { right: parent.right; rightMargin: 16 } y: 17; text: "See all"; color: Appearance.colors.colPrimary; font { pixelSize: Appearance.font.pixelSize.smallie; weight: Font.Medium } MouseArea { anchors { fill: parent; margins: -10 } onClicked: Store.tab = shelf.more } }
        Column { id: rows; x: 10; y: 46; width: parent.width - 20; Repeater { model: shelf.list; StoreRow { required property var modelData; required property int index; width: rows.width; app: modelData; last: index === shelf.list.length - 1 } } }
    }

    Loader {
        anchors.fill: parent
        // Built once in the background, like Settings.
        active: Ui.storeOpen || prepared
        asynchronous: !Ui.storeOpen
        property bool prepared: false
        Timer { interval: 8000; running: true; onTriggered: { Store.wanted = true; parent.prepared = true; } }
        onLoaded: Store.wanted = true
        sourceComponent: Item {
            Item { id: front; width: parent.width; height: parent.height
            // Today
            Flickable {
                anchors { left: parent.left; right: parent.right; top: parent.top; bottom: parent.bottom }
                visible: Store.tab === "today"
                clip: true
                contentHeight: day.height + 96
                Column {
                    id: day
                    x: 14; y: 12; width: parent.width - 28
                    spacing: 12
                    Column {
                        x: 4
                        StyledText { text: Qt.formatDate(DateTime.clock.date, "dddd, d MMMM").toUpperCase(); color: Appearance.colors.colSubtext; font { pixelSize: 11; weight: Font.DemiBold } }
                        Title { text: "Today" }
                    }
                    Rectangle {
                        visible: win.star !== null
                        width: parent.width; height: 330
                        radius: 28
                        color: Appearance.colors.colPrimaryContainer
                        MouseArea { anchors.fill: parent; onClicked: Store.page = win.star.id }
                        Column {
                            x: 18; y: 16; width: parent.width - 36
                            StyledText { text: "APP OF THE DAY"; color: Appearance.colors.colOnPrimaryContainer; opacity: 0.75; font { pixelSize: 11; weight: Font.Bold } }
                            StyledText { width: parent.width; elide: Text.ElideRight; text: win.star?.sum ?? ""; maximumLineCount: 2; wrapMode: Text.Wrap; color: Appearance.colors.colOnPrimaryContainer; font { family: Appearance.font.family.title; pixelSize: 20; weight: Font.DemiBold } }
                        }
                        Image { anchors { left: parent.left; right: parent.right; bottom: foot.top; margins: 14; bottomMargin: 6 } height: 164; source: win.star?.shot.src ?? ""; fillMode: Image.PreserveAspectFit; asynchronous: true }
                        Item {
                            id: foot
                            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 14 }
                            height: 46
                            Tile { id: face; size: 44; icon: win.star?.icon ?? "" }
                            StyledText { anchors { left: face.right; leftMargin: 10; right: take.left; rightMargin: 8; verticalCenter: parent.verticalCenter } elide: Text.ElideRight; text: win.star?.name ?? ""; color: Appearance.colors.colOnPrimaryContainer; font.weight: Font.DemiBold }
                            Loader { id: take; active: win.star !== null; anchors { right: parent.right; verticalCenter: parent.verticalCenter } sourceComponent: GetButton { app: win.star; strong: true } }
                        }
                    }
                    Shelf { name: "Made for your phone"; list: win.phone.slice(0, 6); more: "apps" }
                    Shelf { name: "Games"; list: win.games; more: "games" }
                    Shelf { name: "Popular right now"; list: win.hot }
                    Shelf { name: "New"; list: win.fresh }
                }
            }

            // Games, Apps, Search
            Item {
                anchors { left: parent.left; right: parent.right; top: parent.top; bottom: parent.bottom }
                visible: ["games", "apps", "search"].includes(Store.tab)
                Title { x: 18; y: 12; text: ({ games: "Games", apps: "Apps", search: "Search" })[Store.tab] ?? "" }
                Chip { visible: Store.tab !== "search"; anchors { right: parent.right; rightMargin: 14 } y: 14; text: "Fits phone"; on: win.fit; onTapped: win.fit = !win.fit }
                ListView {
                    id: chips
                    visible: Store.tab === "apps"
                    y: 60; width: parent.width; height: 34
                    orientation: ListView.Horizontal; spacing: 6; leftMargin: 14; rightMargin: 14
                    model: Store.kinds
                    delegate: Chip { required property var modelData; text: modelData[1]; on: win.kind === modelData[0]; onTapped: { win.kind = modelData[0]; all.positionViewAtBeginning(); } }
                }
                Rectangle {
                    id: field
                    visible: Store.tab === "search"
                    x: 14; y: 60; width: parent.width - 28; height: 48; radius: 24
                    color: Appearance.m3colors.m3surfaceContainerHigh
                    MaterialSymbol { x: 14; anchors.verticalCenter: parent.verticalCenter; text: "search"; iconSize: 20; color: Appearance.colors.colSubtext }
                    TextInput {
                        id: ask
                        anchors { fill: parent; leftMargin: 44; rightMargin: 48 }
                        verticalAlignment: Text.AlignVCenter
                        color: Appearance.m3colors.m3onSurface; selectionColor: Appearance.colors.colPrimary
                        font { family: Appearance.font.family.main; pixelSize: Appearance.font.pixelSize.normal }
                        inputMethodHints: Qt.ImhNoPredictiveText
                        clip: true
                        onTextChanged: slow.restart()
                        TapHandler { gesturePolicy: TapHandler.DragThreshold; onTapped: Ui.keyboard("show") }
                        onActiveFocusChanged: if (activeFocus) Ui.keyboard("show")
                        onAccepted: { focus = false; Ui.keyboard("hide"); }
                        Timer { id: slow; interval: 150; onTriggered: win.term = ask.text }
                        StyledText { anchors.verticalCenter: parent.verticalCenter; visible: !ask.text; text: "Games, apps and more"; color: Appearance.colors.colSubtext }
                    }
                    IconButton { visible: ask.text !== ""; size: 38; anchors { right: parent.right; rightMargin: 5; verticalCenter: parent.verticalCenter } symbol: "close"; colBackground: "transparent"; onClicked: { ask.text = ""; ask.forceActiveFocus(); } }
                }
                ListView {
                    id: all
                    anchors { fill: parent; leftMargin: 12; rightMargin: 12; topMargin: Store.tab === "games" ? 58 : Store.tab === "apps" ? 102 : 116 }
                    clip: true; bottomMargin: 80
                    reuseItems: true
                    model: win.shown
                    delegate: StoreRow { required property var modelData; required property int index; width: ListView.view.width; app: modelData; last: index === ListView.view.count - 1 }
                }
                StyledText { visible: Store.tab === "search" && win.term.trim().length > 1 && !all.count; anchors.horizontalCenter: parent.horizontalCenter; y: 150; text: "Nothing found"; color: Appearance.colors.colSubtext }
            }

            // Installed apps and updates
            Item {
                anchors { left: parent.left; right: parent.right; top: parent.top; bottom: parent.bottom }
                visible: Store.tab === "updates"
                Title { x: 18; y: 12; text: "Your apps" }
                Rectangle {
                    id: news
                    x: 14; y: 60; width: parent.width - 28; height: 62
                    radius: 24
                    color: Appearance.colors.colLayer1
                    StyledText { x: 16; anchors.verticalCenter: parent.verticalCenter; text: Store.jobs["*"] !== undefined ? "Updating…" : Store.updates.length ? Store.updates.length + (Store.updates.length === 1 ? " update" : " updates") : "Everything is up to date"; font.weight: Font.Medium }
                    GelButton {
                        visible: Store.updates.length > 0 && Store.jobs["*"] === undefined
                        anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                        implicitWidth: 96; implicitHeight: 34; radius: 17; colBackground: Appearance.colors.colPrimary
                        onClicked: Store.updateAll()
                        Item { anchors.fill: parent; StyledText { anchors.centerIn: parent; text: "Update all"; color: Appearance.colors.colOnPrimary; font { pixelSize: Appearance.font.pixelSize.smallie; weight: Font.Bold } } }
                    }
                    Ring { visible: Store.jobs["*"] !== undefined; width: 30; height: 30; anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter } color: Appearance.colors.colPrimary; value: Store.jobs["*"] ?? -1 }
                }
                ListView {
                    anchors { fill: parent; leftMargin: 12; rightMargin: 12; topMargin: 132 }
                    clip: true; bottomMargin: 80
                    model: win.mine
                    delegate: StoreRow { required property var modelData; required property int index; width: ListView.view.width; app: modelData; last: index === ListView.view.count - 1 }
                }
                StyledText { visible: !win.mine.length; anchors.horizontalCenter: parent.horizontalCenter; y: 170; text: "Apps you get from the store show up here"; color: Appearance.colors.colSubtext }
            }

            // First time, or no connection
            Column {
                visible: !win.built && Store.tab !== "updates"
                anchors.centerIn: parent; width: parent.width - 60; spacing: 14
                Ring { visible: Store.loading; anchors.horizontalCenter: parent.horizontalCenter; width: 40; height: 40; color: Appearance.colors.colPrimary }
                StyledText { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; color: Appearance.colors.colSubtext; text: Store.loading ? "Getting the list of apps. The first time takes about a minute." : Store.problem }
            }

            }
            TabGlass {
                tabs: [["today", "today", "Today"], ["games", "sports_esports", "Games"], ["apps", "layers", "Apps"], ["search", "search", "Search"], ["updates", "download_for_offline", "Your Apps"]]
                current: Store.tab
                dots: ({ updates: Store.updates.length })
                onPicked: id => { const again = Store.tab === id; Store.page = ""; Store.tab = id; if (again && id === "search") ask.forceActiveFocus(); else { ask.focus = false; Ui.keyboard("hide"); } }
            }
            // An app glides in from the right.
            QtObject { id: hold; property var app: null; readonly property var want: Store.byId[Store.page] ?? null; onWantChanged: if (want) app = want }
            PageStack {
                open: hold.want !== null
                ready: hold.app !== null
                under: front
                onBack: Store.page = ""
                page: StorePage { app: hold.app }
            }
        }
    }
}
