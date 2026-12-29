pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs

// The home server (Homedroid), for the HomeLinux app. phone-server is the link to it; it only runs
// while the app is open.
Singleton {
    id: root
    property bool known: false       // there was an answer
    property bool up: false
    property string state: ""       // of the whole server: active, inactive, activating, deactivating, failed
    property bool dns: false         // DNS for the house. It runs without the server too.
    property var status: ({ ip: "", cpu: 0, cpuTemp: 0, ram: 0, free: 0, down: 0, up: 0 })
    property var apps: []
    property var core: []
    property var job: ({ title: "", running: false, error: null, percent: -1, line: "" })
    property var logs: ({})          // service -> lines
    property string problem: ""
    property var wish: ({})          // switched here, not done yet: id -> on
    property string jobId: ""        // the app the running job is about
    property string page: ""         // the app shown, "" none
    property string tab: "home"
    function show(what) { if (["home", "more", "tools"].includes(what)) { page = ""; tab = what; } else page = what; }

    readonly property var byId: { const m = {}; for (const a of [...apps, ...core]) m[a.id] = a; return m; }
    readonly property var mine: apps.filter(a => a.installed)
    readonly property var more: apps.filter(a => !a.installed && !a.unavailable)
    readonly property int running: mine.filter(a => a.enabled && a.state === "running").length

    function isOn(a) { return wish[a.id] ?? a.enabled; }
    function say(a) {
        if (!up) return known ? "Server is off" : "";
        if (job.running && jobId === a.id) return job.title;
        if (wish[a.id] !== undefined) return wish[a.id] ? "Starting…" : "Stopping…";
        if (!a.enabled) return "Off";
        if (a.state === "backoff") return "Has stopped, trying again";
        return a.state ? a.state[0].toUpperCase() + a.state.slice(1) : "On";
    }
    function icon(id) { return "/usr/share/homedroid/assets/module-icons/" + id + ".png"; }
    function send(what, id) { problem = ""; if (link.running) link.write(JSON.stringify({ do: what, id: id }) + "\n"); }
    // Devices at home may ask this one for every name, so it is not switched off from a list.
    function flip(a) { const on = !isOn(a); if (a.id === "adguard" && !on) page = a.id; else turn(a, on); }
    function turn(a, on) { const w = Object.assign({}, wish); w[a.id] = on; wish = w; forget.restart(); send(on ? "enable" : "disable", a.id); }
    // The whole server with everything that runs on it: start, stop, restart.
    function server(what) { send("server", what); state = what === "start" ? "activating" : "deactivating"; }
    function start(what, a) { if (!job.running) { jobId = a.id; job = Object.assign({}, job, { running: true, error: null, percent: -1, title: "Waiting…", line: "" }); } send(what, a.id); }
    function restart(a) { for (const s of a.services) send("restart", s); }
    function readLogs(a) { for (const s of a.services) send("logs", s); }
    function open(a) { Ui.web("http://127.0.0.1:" + a.port); }

    function take(o) {
        if (o.dns !== undefined) dns = o.dns;
        if (o.t === "off") { known = true; up = false; state = o.state; wish = ({}); job = Object.assign({}, job, { running: false }); return; }
        if (o.t === "error") { problem = o.text; wish = ({}); if (o.id === jobId) job = Object.assign({}, job, { running: false }); return; }
        if (o.t === "logs") { const l = Object.assign({}, logs); l[o.id] = o.lines; logs = l; return; }
        known = true; up = true;
        if (o.t === "status") { status = o; state = o.state; }
        else if (o.t === "apps") {
            apps = o.apps; core = o.core;
            const w = {};
            for (const id in wish) { const a = byId[id]; if (a && (a.enabled !== wish[id] || (wish[id] && a.state !== "running"))) w[id] = wish[id]; }
            wish = w;
            warm = false;
        } else if (o.t === "job") {
            if (o.running) { const a = apps.find(a => o.title?.endsWith(" " + a.name)); if (a) jobId = a.id; }
            else if (o.error && job.running) problem = o.title + ": " + o.error;
            job = o;
        }
    }
    Timer { id: forget; interval: 60000; onTriggered: root.wish = ({}) }

    // Read once in the background, so that the app has its list when it opens the first time.
    property bool warm: false
    readonly property var window: Ui.windows.find(w => w.title === "HomeLinux") ?? null
    readonly property bool want: warm || (Ui.serverOpen && Power.on && (!window || window.workspace?.id === Ui.workspace))
    onWantChanged: if (want) go(); else link.stdinEnabled = false; // the end of its input ends it
    function go() { if (link.running) return; link.stdinEnabled = true; link.running = true; }
    Process {
        id: link
        command: ["sudo", "-n", "/usr/local/bin/phone-server"]
        stdout: SplitParser { onRead: l => { try { root.take(JSON.parse(l)); } catch (e) { console.warn("server:", e); } } }
        onExited: if (root.want) again.start()
    }
    Timer { id: again; interval: 2000; onTriggered: if (root.want) root.go() }
}
