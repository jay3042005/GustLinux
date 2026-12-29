pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.modules.common

// The text messages. phone-modem app keeps them and talks to the modem; here are only the copies on show.
Singleton {
    id: root
    property var window: null
    property var chats: []
    property bool known: false
    property var status: ({ modem: "off" })
    property string peer: ""            // the open conversation
    property string shown: ""           // or the last one, while it glides away
    property var messages: []
    property bool writing: false
    property int cost: 0
    property string problem: ""
    readonly property bool active: ToplevelManager.activeToplevel?.appId === "phone-messages" && unlocked
    // Power.qml keeps this file while the phone is not locked. That one itself would switch the screen on.
    property bool unlocked: true
    FileView { id: mark; path: Quickshell.env("XDG_RUNTIME_DIR") + "/phone-unlocked"; watchChanges: true; printErrors: false; onFileChanged: reload(); onLoaded: root.unlocked = true; onLoadFailed: root.unlocked = false }
    readonly property var chat: chats.find(c => c.peer === shown) ?? null
    readonly property bool canSend: status.sim === "ready" && ["on", "roaming"].includes(status.calls)
    readonly property string trouble: status.modem === "off" ? "Mobile Network is off" : status.sim === "none" ? "No SIM card" : status.sim === "locked" ? "The SIM card is locked" : status.sim && !canSend ? "No network" : ""

    function key(number) { const d = number.replace(/\D/g, ""); return d.length >= 10 && !/[a-z]/i.test(number) ? d.slice(-10) : number.toLowerCase(); }
    function title(c) { return c ? c.name || pretty(c.number) : shown; }
    function pretty(n) {
        let m = n.match(/^\+63(\d{3})(\d{3})(\d{4})$/);
        if (m) return "+63 " + m[1] + " " + m[2] + " " + m[3];
        m = n.match(/^(0\d{3})(\d{3})(\d{4})$/);
        return m ? m[1] + " " + m[2] + " " + m[3] : n;
    }
    function clock(t) { return Qt.formatTime(new Date(t * 1000), Config.options.time.format === "hh:mm" ? "hh:mm" : "h:mm AP"); }
    function day(t) {
        const d = new Date(t * 1000), now = new Date(), days = Math.round((new Date(now).setHours(0, 0, 0, 0) - new Date(d).setHours(0, 0, 0, 0)) / 86400000);
        return days === 0 ? "Today" : days === 1 ? "Yesterday" : Qt.locale().toString(d, days < 7 && days > 0 ? "dddd" : d.getFullYear() === now.getFullYear() ? "d MMMM" : "d MMMM yyyy");
    }
    function tell(o) { work.write(JSON.stringify(o) + "\n"); }
    function open(number) { writing = false; const to = key(number); if (to !== shown) messages = []; peer = shown = to; look(); }
    function close() { peer = ""; look(); }
    function look() { tell({ do: "open", peer: peer, seen: active }); }
    onActiveChanged: if (peer) look()
    function send(number, text) { problem = ""; tell({ do: "send", number: number, text: text }); }
    Process {
        id: work
        running: true
        stdinEnabled: true
        command: ["phone-modem", "app"]
        stdout: SplitParser { onRead: line => {
            const o = JSON.parse(line);
            if (o.status) root.status = o.status;
            if (o.chats) { root.chats = o.chats; root.known = true; }
            if (o.sent) { root.writing = false; root.peer = root.shown = o.sent; }
            if (o.messages && o.peer === root.shown) root.messages = o.messages;
            if (o.cost !== undefined) root.cost = o.cost;
            if (o.problem) root.problem = o.problem;
        } }
        onExited: again.start()
    }
    Timer { id: again; interval: 2000; onTriggered: { work.running = true; if (root.peer) root.look(); } }
}
