pragma Singleton
import QtQuick
import Quickshell
import qs
import qs.modules.common
import "homegrid.js" as Grid

// The layout of the home screen, for this screen and the choices in Settings.
Singleton {
    readonly property var phone: Config.options.phone
    readonly property var now: Grid.fit(Ui.screen?.width ?? 360, Ui.screen?.height ?? 800, phone.homeGrid, phone.homeNames, phone.cards)
    readonly property int tile: now.tile
    readonly property int columns: now.columns
    readonly property int rows: now.rows
    readonly property int across: now.across   // width and height of the place of one app
    readonly property int down: now.down
    readonly property int left: now.left
    readonly property bool cards: now.cards    // wanted, and there is room for them
    readonly property int first: now.first     // apps on the first page
    readonly property int each: now.each       // and on every other
    readonly property int dock: now.dock       // its height
    readonly property int slots: now.slots     // apps in it
    readonly property int slot: now.slot       // width of one of them
    function split(pinned, others) { return Grid.split(pinned, others, first, each); }
}
