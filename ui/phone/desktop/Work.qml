pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs
import qs.modules.common

// What the parts of the laptop's desktop share. Its windows are on the workspaces 101 to 105 of the screen DESK.
Singleton {
    id: root
    property string open: ""        // "", apps, windows, panel
    readonly property var screens: Quickshell.screens.filter(s => s.name === "DESK")
    onScreensChanged: if (!screens.length) open = ""
    function toggle(what) { open = screens.length && open !== what ? what : ""; }

    readonly property var windows: Ui.all.filter(Ui.far)
    readonly property int space: Hyprland.monitors.values.find(m => m.name === "DESK")?.activeWorkspace?.id ?? 101
    readonly property var front: windows.find(w => w === Hyprland.activeToplevel && w.workspace?.id === space) ?? null
    function idOf(w) { return Ui.entry(w)?.id ?? w.wayland?.appId ?? ""; }
    // Kept in the dock, then what else is running. Ids and not apps, see Ui.recent.
    readonly property var kept: Config.options.phone.deskDock.filter(i => Ui.byId.has(i))
    readonly property var others: [...new Set(windows.map(idOf))].filter(i => i && !kept.includes(i))
    function keep(id) {
        const all = Config.options.phone.deskDock;
        Config.options.phone.deskDock = all.includes(id) ? all.filter(i => i !== id) : [...all, id];
    }

    function at(w) { return `window = "address:0x${w.address}"`; }
    function go(space) { open = ""; Hyprland.dispatch(`hl.dsp.focus({ workspace = ${space} })`); }
    function focus(w) { open = ""; Hyprland.dispatch(`hl.dsp.focus({ ${at(w)} })`); }
    function close(w) { w.wayland?.close(); }
    // A click in the dock: the app's window, its next one if it is in front already, or a new one.
    // An app that is open on the phone comes over.
    function start(id) {
        open = "";
        const app = Ui.byId.get(id);
        const mine = windows.filter(w => idOf(w) === id);
        if (mine.length) { focus(mine[(mine.indexOf(front) + 1) % mine.length]); return; }
        const there = Ui.windows.find(w => idOf(w) === id);
        if (there) Hyprland.dispatch(`hl.dsp.window.move({ workspace = ${space}, ${at(there)}, follow = true })`);
        else if (app) another(app);
    }
    function another(app) {
        go(space);                  // it opens on the screen that has the focus
        if (app.pending) { Store.page = app.key; start("phone-store"); }
        else Ui.run(app, true);
    }
    function settings(page) { Ui.settingsPage = page; start("phone-settings"); }
    function shot() { open = ""; Quickshell.execDetached(["phone-screenshot", "area"]); }
}
