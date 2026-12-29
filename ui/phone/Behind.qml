pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs

// Apps that run on without a window, like LocalSend when it goes to a tray. Each is a card in the
// notification center: a tap opens it again, clearing it ends it.
Singleton {
    id: root
    property var cards: []          // they look like notifications to NotifCard.qml
    property var pids: ({})         // of every window there was: app id -> pid
    property var since: ({})        // without a window: app id -> when that was first seen
    property var ended: ({})        // pids that are on their way out
    readonly property var helpers: ["org.quickshell", "xdg-desktop-portal-gtk", "org.gnome.Nautilus"] // parts of the system, they come and go

    function note() {
        for (const w of Ui.all) {
            const id = w.wayland?.appId ?? "", pid = w.lastIpcObject?.pid ?? 0;
            if (id && pid > 0 && !helpers.includes(id)) pids[id] = pid;
        }
    }
    function card(pid, app) {
        return {
            ongoing: true, pid: pid, key: app.id, appName: app.name, appIcon: app.icon, desktopEntry: app.id, image: "",
            summary: app.name, body: "Running in the background",
            actions: [{ identifier: "default", text: "", invoke: () => Ui.launch(DesktopEntries.byId(app.id)) }, { identifier: "quit", text: "Quit", invoke: () => root.end(pid) }],
            dismiss: () => root.end(pid)
        };
    }
    function end(pid) {
        ended[pid] = true;
        cards = cards.filter(c => c.pid !== pid);
        Quickshell.execDetached(["phone-quit", String(pid)]);
    }
    function take(text) {
        const open = Ui.all.map(w => Ui.entry(w)?.id), now = Date.now(), seen = {}, list = [];
        let more = false;
        for (const line of text.split("\n")) {
            const cut = line.indexOf(" "), pid = Number(line.slice(0, cut)), app = cut > 0 ? DesktopEntries.heuristicLookup(line.slice(cut + 1)) : null;
            if (!app || app.noDisplay || seen[app.id] || ended[pid] || open.includes(app.id) || Ui.launching?.id === app.id) continue;
            seen[app.id] = since[app.id] ?? now;
            // Many programs need a moment to end after their window is gone.
            if (now - seen[app.id] < 6000) more = true;
            else list.push(cards.find(c => c.pid === pid && c.key === app.id) ?? card(pid, app));
        }
        since = seen;
        if (list.length !== cards.length || list.some((c, i) => c !== cards[i])) cards = list;
        if (more) wait.restart();
    }
    Connections { target: Ui; function onAllChanged() { root.note(); wait.restart(); } function onPanelShownChanged() { if (Ui.panelShown) root.look(); } }
    Timer { id: wait; interval: 3500; running: true; onTriggered: { root.note(); root.look(); } }
    function look() { if (!scan.running) scan.running = true; }
    Process {
        id: scan
        command: ["phone-quit", "list", ...Object.keys(root.pids).map(id => root.pids[id] + "=" + id)]
        stdout: StdioCollector { onStreamFinished: root.take(text) }
    }
}
