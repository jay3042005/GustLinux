pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs
import qs.modules.common

// The App Store: list of apps, what is installed, and the line of things being installed.
// The work is done by phone-store (Flatpak, Flathub), one job at a time.
Singleton {
    id: root
    readonly property string home: Quickshell.env("HOME")
    property var apps: []            // most used first
    property var byId: ({})
    property var installed: ({})     // id -> { ref, size, version }
    property var runtimes: []
    property var updates: []
    property bool wanted: false      // the list is only read when the store gets built
    readonly property bool loading: fetch.running && !apps.length
    property string problem: ""

    property string tab: "today"
    property string page: ""         // id of the app shown, "" none

    // Jobs: id -> percent, below 0 while waiting. "*" are the updates.
    property var jobs: ({})
    property var queue: []           // { what, id, ref }
    property var pending: []         // stand-ins on the home screen until the real app is there
    readonly property bool busy: queue.length > 0

    readonly property var real: new Set(DesktopEntries.applications.values.map(a => a.id))
    function has(a) { return !!installed[a.id] || real.has(a.desk); }
    function keyOf(desk) { return Object.keys(installed).find(k => (byId[k]?.desk ?? k) === desk) ?? ""; }

    function setJob(id, p) { const j = Object.assign({}, jobs); if (p === undefined) delete j[id]; else j[id] = p; jobs = j; }
    function install(a) {
        if (jobs[a.id] !== undefined) return;
        problem = "";
        setJob(a.id, -1);
        pending = [...pending, { id: a.desk, key: a.id, ref: a.ref, name: a.name, icon: a.icon, genericName: "", pending: true }];
        // On the first page while it has room, so it can be seen.
        const pins = Config.options.phone.pinned;
        if (pins.length < HomeGrid.first && !pins.includes(a.desk)) Config.options.phone.pinned = [...pins, a.desk];
        add({ what: "install", id: a.id, ref: a.ref });
    }
    function remove(id) { if (installed[id] && jobs[id] === undefined) { setJob(id, -1); add({ what: "remove", id: id, ref: installed[id].ref }); } }
    function updateAll() { if (jobs["*"] === undefined) { setJob("*", -1); add({ what: "update", id: "*", ref: "" }); } }
    function cancel(id) {
        if (queue[0]?.id === id) { worker.cancelled = true; worker.running = false; return; }
        queue = queue.filter(q => q.id !== id);
        drop(id, true);
    }
    function add(q) { queue = [...queue, q]; save(); next(); }
    function next() {
        if (worker.running || !queue.length) return;
        worker.cancelled = false; worker.fault = "";
        worker.command = ["phone-store", queue[0].what, queue[0].ref];
        worker.running = true;
    }
    // The stand-in goes. unpin: the app does not come.
    function drop(id, unpin) {
        const p = pending.find(p => p.key === id);
        if (unpin && p) forget(p.id);
        pending = pending.filter(p => p.key !== id);
        setJob(id, undefined);
        save();
    }
    function forget(desk) { for (const l of ["pinned", "dock"]) if (Config.options.phone[l].includes(desk)) Config.options.phone[l] = Config.options.phone[l].filter(i => i !== desk); }

    Process {
        id: worker
        property bool cancelled
        property string fault
        stdout: SplitParser { onRead: l => { try { const o = JSON.parse(l); if (o.p !== undefined && root.queue.length) root.setJob(root.queue[0].id, o.p); if (o.error) worker.fault = o.error; } catch (e) {} } }
        onExited: code => {
            const q = root.queue[0];
            root.queue = root.queue.slice(1);
            if (code !== 0 && !cancelled) {
                const name = root.byId[q.id]?.name ?? (q.id === "*" ? "The updates" : q.id);
                root.problem = /resolve|network|connect|timed out|unreachable/i.test(fault) ? "No connection to the store. Check Wi-Fi and try again." : name + ": " + (fault || "something went wrong");
                Quickshell.execDetached(["notify-send", "-a", "App Store", q.what === "remove" ? "Not removed" : "Not installed", root.problem]);
            }
            if (q.what === "install" && code === 0) { root.setJob(q.id, 100); arrive.ids = [...arrive.ids, q.id]; arrive.tries = 0; arrive.start(); }
            else {
                if (q.what === "remove" && code === 0) root.forget(root.byId[q.id]?.desk ?? q.id);
                root.drop(q.id, q.what === "install");
            }
            if (q.what === "update") root.updates = code === 0 ? [] : root.updates;
            list.running = true;
            root.save();
            root.next();
        }
    }
    // The real icon shows up a moment after the installation.
    Timer {
        id: arrive
        property var ids: []
        property int tries: 0
        interval: 250; repeat: true
        onTriggered: {
            tries++;
            for (const id of ids) { const p = root.pending.find(p => p.key === id); if (!p || root.real.has(p.id) || tries > 40) { ids = ids.filter(i => i !== id); root.drop(id, false); } }
            if (!ids.length) stop();
        }
    }

    // What was still being installed goes on after a restart.
    FileView {
        id: state
        path: root.home + "/.local/state/phone/store.json"
        printErrors: false
        onLoaded: { try { const old = JSON.parse(text()); for (const a of old) if (!root.pending.some(p => p.key === a.id)) root.install(a); } catch (e) {} }
    }
    function save() { state.setText(JSON.stringify(queue.filter(q => q.what === "install" && pending.some(p => p.key === q.id)).map(q => { const p = pending.find(p => p.key === q.id); return { id: q.id, ref: q.ref, desk: p.id, name: p.name, icon: p.icon }; }))); }

    Process {
        id: list
        command: ["phone-store", "list"]
        stdout: StdioCollector { onStreamFinished: { try { const o = JSON.parse(text); root.installed = o.apps; root.runtimes = o.runtimes; } catch (e) {} } }
    }
    Timer { interval: 6000; running: true; onTriggered: list.running = true }

    FileView {
        id: index
        path: root.wanted ? root.home + "/.cache/phone-store/apps.json" : ""
        printErrors: false
        onLoaded: { try { const a = JSON.parse(text()), m = {}; for (const x of a) m[x.id] = x; root.byId = m; root.apps = a; } catch (e) {} }
    }
    Process { id: fetch; command: ["phone-store", "catalog"]; stdout: StdioCollector { onStreamFinished: if (text) index.reload(); } onExited: code => root.problem = code === 0 || root.apps.length ? "" : "No connection to the store. Check Wi-Fi and try again." }
    Process { id: look; command: ["phone-store", "updates"]; stdout: StdioCollector { onStreamFinished: { try { root.updates = JSON.parse(text).updates ?? []; } catch (e) {} } } }
    function refresh() { if (!fetch.running) fetch.running = true; if (!busy && !look.running) look.running = true; }

    readonly property var kinds: [["", "All"], ["Network", "Web & chat"], ["AudioVideo", "Music & video"], ["Graphics", "Photos & art"], ["Office", "Office"], ["Education", "Learning"], ["Utility", "Tools"], ["Development", "Coding"], ["System", "System"]]
    function kind(a) { return a.cats.includes("Game") ? "Game" : kinds.find(k => k[0] && a.cats.includes(k[0]))?.[1] ?? "App"; }
    function size(b) { return b >= 1e9 ? (b / 1e9).toFixed(1) + " GB" : Math.max(1, Math.round(b / 1e6)) + " MB"; }
}
