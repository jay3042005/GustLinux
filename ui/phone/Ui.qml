pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import "appfit.js" as Fit
import qs
import qs.modules.common

// Workspace 1 is the home screen. Every app gets a workspace of its own.
Singleton {
    id: root
    property string panel: ""      // "", notifs, control
    property bool recents: false   // drawn on the home screen, so app cards can glide into it
    property bool keyboardUp: false
    property bool peek: false      // a finger holds an app where letting go opens the recent apps
    property bool recentsReady: false
    readonly property real progress: Math.max(0, Math.min(1, curtain.value))   // 0 closed .. 1 open
    property bool dragging: false
    property real fingerX: 180      // where the curtain is pulled
    // How far a finger goes from closed to open: the notifications come down like a curtain.
    readonly property int reach: panel === "notifs" ? 760 : 340
    property string page: ""       // page inside the control center: "", wifi, power
    property string wifiAsk: ""    // the network whose password is asked for
    property real drawer: 0        // the search page
    property var zoom: null        // Zoom.qml, the opening and closing of apps
    signal firstPage()
    property var launching: null
    property var history: []
    // The phone's own screen; a laptop's desktop is a second one with the workspaces from 101 on.
    readonly property var screen: Quickshell.screens.find(s => s.name === "DSI-1") ?? Quickshell.screens[0]
    readonly property int workspace: Hyprland.monitors.values.find(m => m.name === "DSI-1")?.activeWorkspace?.id ?? 1
    readonly property var all: Hyprland.toplevels.values
    readonly property var windows: Desk.on || all.some(far) ? all.filter(w => !far(w)) : all
    function far(w) { return (w.workspace?.id ?? 0) > 100; }
    // Workspace 1 belongs to the launcher. A stale toplevel must not paint app bars over it.
    readonly property bool onHome: workspace === 1 || !windows.some(w => w.workspace?.id === workspace)
    readonly property var apps: [...DesktopEntries.applications.values.filter(a => !a.noDisplay && !hidden.includes(a.id)), ...Store.pending.filter(p => !Store.real.has(p.id))]
        .sort((a, b) => a.name.localeCompare(b.name))
    readonly property var hidden: ["foot", "foot-server", "footclient", "xgps", "xgpsspeed", "org.freedesktop.Xwayland", "org.gnupg.pinentry-qt",
        "org.gnome.Loupe", "org.gnome.Snapshot", // our Gallery and Camera do their work
        "org.quickshell", "org.gnome.Settings", "mobi.phosh.MobileSettings", "org.gnome.Tecla", "python3.13", "sm.puri.OSK0", "sm.puri.Squeekboard", "avahi-discover", "bssh", "bvnc", "qv4l2", "qvidcap"]

    // Icons drawn for this phone (ui/make-icons.py)
    readonly property var drawn: ["deepin-app-store", "preferences-system", "phone-server", "phone-gallery", "phone-camera", "phone-messages", "org.gnome.Nautilus", "org.gnome.Calculator", "org.gnome.Console",
        "org.gnome.TextEditor", "org.gnome.Loupe", "org.gnome.Snapshot", "htop", "io.missioncenter.MissionCenter", "hwloc"]
    readonly property int tile: HomeGrid.tile
    // Qt reads the list of icons once, so an app installed later would keep the stand-in icon
    // until the next start. The icons of Flatpak apps are therefore taken from their files.
    property var iconFiles: ({})
    function iconSource(name) {
        return !name ? "" : name[0] === "/" ? "file://" + name : iconFiles[name] ?? Quickshell.iconPath(name, "application-x-executable");
    }
    Connections { target: DesktopEntries.applications; function onValuesChanged() { iconWait.restart(); } }
    Timer { id: iconWait; interval: 400; running: true; onTriggered: iconScan.running = true }
    Process {
        id: iconScan
        command: ["sh", "-c", "cd ~/.local/share/flatpak/exports/share/icons/hicolor && printf '%s\\n' $PWD/scalable/apps/* $PWD/256x256/apps/* $PWD/128x128/apps/*"]
        stdout: StdioCollector { onStreamFinished: {
            const found = {}; // the last one wins: 128 is the size that is drawn
            for (const f of text.split("\n")) if (f) found[f.slice(f.lastIndexOf("/") + 1).replace(/\.(png|svg)$/, "")] = "file://" + f;
            if (JSON.stringify(found) !== JSON.stringify(root.iconFiles)) root.iconFiles = found;
        } }
    }

    // The panel hangs on the finger and goes on with its speed (v: whole panels per second).
    Swing { id: curtain; damp: 1; rest: 0.0015 }
    function pull(at) { curtain.hold(Math.max(0, Math.min(1, at))); }
    function settle(to, v) { if (curtain.running || curtain.value !== to) curtain.go(to, v); }
    // Where letting go leads: thrown counts more than the place.
    function letGo(v, enough) { settle(v > 0.7 || (v > -0.7 && progress > enough) ? 1 : 0, v); }
    Behavior on drawer { Glide {} }

    // The home screen: dock, first page, then every other app.
    // An app the dock has no room for stays on the pages.
    readonly property var dockApps: find(Config.options.phone.dock).slice(0, HomeGrid.slots)
    readonly property var pages: {
        const free = apps.filter(a => !dockApps.includes(a));
        const mine = find(Config.options.phone.pinned).filter(a => free.includes(a));
        return HomeGrid.split(mine, free.filter(a => !mine.includes(a)));
    }
    // Ids, not the apps: the entry of an app that is removed is deleted, and a list that still
    // holds it crashes the program. For the same reason this asks `apps` again instead of using `pages`.
    property var recent: []
    readonly property var suggested: {
        if (!drawer) return [];
        const chosen = find([...new Set([...recent, ...Config.options.phone.pinned, ...Config.options.phone.dock])]).slice(0, 8);
        for (const a of apps) {
            if (chosen.length === 8) break;
            if (!chosen.includes(a)) chosen.push(a);
        }
        return chosen;
    }
    function closeSearch() { drawer = 0; keyboard("hide"); }

    // Follows the app list, which is still empty at start.
    readonly property var byId: new Map(apps.map(a => [a.id, a]))
    function find(ids) { return ids.map(i => byId.get(i)).filter(a => a); }
    function keyboard(what) { Quickshell.execDetached(["phone-keyboard", what]); }
    function go(id) { heading = id; Hyprland.dispatch(`hl.dsp.focus({ workspace = ${id} })`); }
    // The workspace that is in front or about to be. Every animation makes Qt redraw all windows of
    // this program, and for one that is not on the screen it waits 100 ms with everything standing still.
    property int heading: 1
    function seen(title) {
        const at = windows.find(w => w.title === title && w.wayland?.appId === "org.quickshell")?.workspace?.id;
        return at === undefined || at === heading;
    }
    function used() { return [...new Set(windows.map(w => w.workspace?.id ?? 1))].filter(i => i > 1); }
    function free() { const u = used(); let i = 2; while (u.includes(i)) i++; return i; }
    function openRecents() {
        const w = onHome ? null : windows.find(w => w.workspace?.id === workspace);
        close(); drawer = 0;
        if (zoom.dragging) { recents = true; zoom.lie(); }
        else if (w) { zoom.prepare(w); shrink.then = () => { recents = true; zoom.lie(); }; shrink.tries = 0; shrink.start(); }
        else { keyboard("hide"); recents = true; }
    }
    function open(name) { if (name === "recents") { openRecents(); return; } page = ""; panel = name; settle(1); }
    onPanelShownChanged: if (panelShown) keyboard("hide"); else page = ""
    readonly property bool panelShown: progress > 0
    function close() { settle(0); }
    function home() {
        const w = onHome ? null : windows.find(w => w.workspace?.id === workspace);
        close(); drawer = 0;
        if (recents) { recents = false; return; }
        if (!w) keyboard("hide"); // else on leaving: the app must not change size while its picture is taken
        if (launching) { if (!begin.running) late = [...late, launching.id]; launching = null; zoom.close(); }
        if (zoom.dragging) zoom.close();
        else if (w) { zoom.prepare(w); shrink.then = () => zoom.close(); shrink.tries = 0; shrink.start(); }
        else if (zoom.flying && zoom.opening) zoom.close();
        else if (workspace !== 1) go(1);
        else firstPage();
    }
    // Leaves the app as soon as its picture is there.
    Timer { id: shrink; property int tries; property var then; interval: 16; repeat: true; onTriggered: if (root.zoom.ready || ++tries > 12) { stop(); root.go(1); then(); } }
    property bool settingsOpen: false
    property string settingsPage: ""   // "" is the list
    property bool storeOpen: false
    function store(id) { if (id) Store.page = id; launch(DesktopEntries.byId("phone-store")); }
    property bool serverOpen: false
    readonly property var own: ["phone-settings", "phone-store", "phone-server"] // drawn by this program
    function settings(page) { settingsPage = page; launch(DesktopEntries.byId("phone-settings")); }
    // The Messages app at one conversation
    property string textsTo: ""
    function texts(peer) {
        const app = DesktopEntries.byId("phone-messages");
        if (windows.some(w => entry(w)?.id === app.id)) Quickshell.execDetached(["phone-messages", peer]);
        else textsTo = peer;
        launch(app);
    }
    function entry(w) {
        const id = w.wayland?.appId ?? "";
        return id === "org.quickshell" ? DesktopEntries.byId(({ "App Store": "phone-store", "HomeLinux": "phone-server" })[w.title] ?? "phone-settings") : DesktopEntries.heuristicLookup(id);
    }
    function launch(app, start) {
        if (!app || launching?.id === app.id) return;
        if (app.pending) { store(app.key); return; }
        close();
        recents = false;
        if (drawer > 0) closeSearch();
        remember.desktopId = app.id; remember.restart();
        const running = windows.find(w => w.workspace && entry(w)?.id === app.id);
        const fast = Config.options.phone.fastLaunch && !own.includes(app.id);
        if (running) {
            if (onHome && !fast) zoom.open(app, running, start); else go(running.workspace.id);
            return;
        }
        launching = app; late = late.filter(i => i !== app.id);
        const animated = onHome;
        go(free());
        if (animated) zoom.open(app, null, start); else zoom.cover(app);
        // External processes can start while their icon is still growing. Built-ins share this UI thread.
        begin.stop();
        if (fast) run(app);
        else { begin.interval = 320; begin.start(); }
    }
    Timer { id: remember; property string desktopId; interval: 1500; onTriggered: root.recent = [desktopId, ...root.recent.filter(i => i !== desktopId)].slice(0, 8) }
    Timer { id: begin; onTriggered: {
        const app = root.launching;
        if (!app) return;
        if (root.zoom.dragging || (root.own.includes(app.id) && root.zoom.flying && root.zoom.k < 0.99)) { interval = 30; restart(); }
        else root.run(app);
    } }
    // wide: for the laptop's screen, where nothing has to shrink
    function execute(app, url, wide) {
        let args = wide ? app.command : Fit.command(app, Config.options.phone, screen.width, screen.devicePixelRatio || 2);
        if (app.id === "org.gnome.Calculator") args = ["env", "GTK_IM_MODULE=gtk-im-context-simple", ...args];
        if (url) args = [...args, url];
        Quickshell.execDetached({ command: args, workingDirectory: app.workingDirectory });
    }
    function run(app, wide) {
        if (app.runInTerminal) Quickshell.execDetached(["foot", "-a", app.id, "-e", ...app.command]);
        else if (app.id === "phone-settings") settingsOpen = true;
        else if (app.id === "phone-store") storeOpen = true;
        else if (app.id === "phone-server") serverOpen = true;
        else if (app.id === "phone-messages") { Quickshell.execDetached(["phone-messages", textsTo]); textsTo = ""; }
        else execute(app, "", wide);
        giveUp.restart();
    }
    // Swiped away: the window is asked to close, and a moment later the program is ended, also when it
    // would go on in the background. Not while another window of the same program is open.
    function quit(w) {
        const id = w.wayland?.appId ?? "", pid = w.lastIpcObject?.pid ?? 0;
        w.wayland?.close();
        if (pid > 0 && id !== "org.quickshell" && id !== "xdg-desktop-portal-gtk" && !all.some(o => o !== w && o.lastIpcObject?.pid === pid)) Quickshell.execDetached(["phone-quit", String(pid), "0.8"]);
    }
    // The desktop ended: its windows become apps of the phone, one screen for each app.
    function bring() {
        const u = used(), to = {}, orders = [];
        for (const w of all.filter(far)) {
            const id = w.wayland?.appId || w.address, at = `window = "address:0x${w.address}"`;
            if (!to[id]) { let i = 2; while (u.includes(i)) i++; u.push(i); to[id] = i; }
            if (w.lastIpcObject?.fullscreen) orders.push(`hl.dsp.window.fullscreen_state({ internal = 0, client = 0, ${at} })`);
            if (w.lastIpcObject?.floating) orders.push(`hl.dsp.window.float({ action = "disable", ${at} })`);
            orders.push(`hl.dsp.window.move({ workspace = ${to[id]}, ${at}, follow = false })`);
        }
        if (orders.length) Quickshell.execDetached(["hyprctl", "eval", orders.map(o => `hl.dispatch(${o})`).join("; ")]);
    }
    // A web page in the browser. The browser gets a screen of its own like any app that is started.
    function web(url) {
        const b = DesktopEntries.byId("firefox-esr"), running = windows.find(w => entry(w)?.id === b.id);
        execute(b, url);
        if (running) { go(running.workspace.id); return; }
        launching = b; go(free()); zoom.cover(b); giveUp.restart();
    }
    // From the app in front, or from the one whose card is under the finger. Says if there is one.
    function next(step, from) {
        const u = used().sort((a, b) => a - b);
        const i = u.indexOf(from ?? workspace);
        const n = i < 0 ? (step > 0 ? 0 : u.length - 1) : i + step;
        // Only this one slides, so the zoom can switch without being seen.
        if (n < 0 || n >= u.length) return false;
        heading = u[n]; Quickshell.execDetached(["hyprctl", "eval", `hl.animation({ leaf = "workspaces", enabled = true, speed = 3.5, bezier = "phone", style = "slide" }); hl.dispatch(hl.dsp.focus({ workspace = ${u[n]} }))`]);
        still.restart();
        return true;
    }
    Timer { id: still; interval: 600; onTriggered: Quickshell.execDetached(["hyprctl", "eval", `hl.animation({ leaf = "workspaces", enabled = false })`]) }
    // set("phone.iconStyle", "tinted")
    function set(path, value) {
        const keys = path.split("."), last = keys.pop();
        keys.reduce((o, k) => o[k], Config.options)[last] = value;
    }
    function togglePin(list, id) {
        const p = Config.options.phone[list].slice(), i = p.indexOf(id);
        if (i >= 0) p.splice(i, 1);
        else if (list === "dock" && p.length >= HomeGrid.slots) p[HomeGrid.slots - 1] = id;
        else p.push(id);
        Config.options.phone[list] = p;
    }

    onWorkspaceChanged: { heading = workspace; if (workspace === 1) keyboard("hide"); history = [workspace, ...history.filter(i => i !== workspace)]; drawer = 0; if (workspace !== 1) recents = false; tidy.restart(); }
    onWindowsChanged: tidy.restart()
    // The app of a window. Dialogs of system helpers have none and stay where they opened.
    function owner(w) { return dialog(w) ? "" : entry(w)?.id ?? ""; }
    // The file picker belongs to Files, but it stays with the app that asked for it.
    function dialog(w) { return ["org.gnome.Nautilus", "xdg-desktop-portal-gtk"].includes(w.wayland?.appId) && (w.lastIpcObject?.floating ?? false) && w.workspace?.id !== 1; }
    // Apps that were left before their window came. They stay in the background when it does.
    property var late: []
    // Which screen a window was opened from by another program, like the file picker. Closing it leads back there.
    property var cameFrom: ({})
    // Runs after window lists and workspaces have settled. A slow app opens on whatever screen
    // is in front by then, so every window that is not alone with its own app gets a new one.
    // One that another program opened, like a document from Files, comes to the front.
    Timer {
        id: tidy
        interval: 120
        onTriggered: {
            const first = {};
            for (const w of root.windows) {
                const at = w.workspace?.id, app = root.owner(w);
                // A new window gets its name a moment after it appears.
                if (at === undefined || !w.wayland?.appId) restart();
                // Whether it floats is known a little later.
                if (w.lastIpcObject?.floating === undefined) { Hyprland.refreshToplevels(); restart(); return; }
                if (at === undefined || !app) continue;
                if (at !== 1 && !first[at]) first[at] = app;
                if (first[at] === app) continue;
                const mine = root.launching?.id === app;
                const follow = mine || (!root.launching && at === root.workspace && !root.late.includes(app));
                if (mine) root.launching = null;
                root.late = root.late.filter(i => i !== app);
                const to = root.free();
                root.cameFrom[to] = mine ? 0 : at;
                Hyprland.dispatch(`hl.dsp.window.move({ workspace = ${to}, window = "address:0x${w.address}", follow = ${follow} })`);
                tidy.restart();
                return;
            }
            if (!root.onHome) { if (root.launching) { root.launching = null; root.zoom.covered(); } }
            else if (!root.launching && root.workspace !== 1) {
                const back = root.cameFrom[root.workspace];
                root.go(root.used().includes(back) ? back : 1);
            }
            const u = root.used();
            for (const k in root.cameFrom) if (!u.includes(Number(k))) delete root.cameFrom[k];
        }
    }
    Timer { id: giveUp; interval: 20000; onTriggered: if (root.launching) { root.launching = null; root.zoom.close(); tidy.restart(); } }
}
