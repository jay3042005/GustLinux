pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// The pictures and videos: phone-gallery-index finds them, newest first.
// An item: p path, t time, s bytes, v video, o a kind Qt cannot read, k key of its small picture, d seconds, r small picture is there.
Singleton {
    id: root
    readonly property string file: Quickshell.env("GALLERY_FILE") ?? ""
    readonly property bool single: file !== ""
    readonly property string cache: Quickshell.env("HOME") + "/.cache/phone-gallery/"
    property var window: null
    property var items: []
    property bool known: false
    property var made: ({})             // small pictures that came after the list: key -> [there, seconds]
    readonly property var videos: items.filter(i => i.v)

    // What the viewer goes through, and where it is; -1 = closed
    property var shown: []
    property int at: -1
    readonly property var item: shown[at] ?? null
    readonly property bool missing: single && known && at < 0

    function url(path) { return "file://" + path.split("/").map(encodeURIComponent).join("/"); }
    function folderOf(i) { return i.p.slice(0, i.p.lastIndexOf("/")); }
    function nameOf(path) { return path.slice(path.lastIndexOf("/") + 1); }
    function small(i) { return i && (made[i.k]?.[0] ?? i.r) ? url(cache + i.k + ".jpg") : ""; }
    function seconds(i) { return made[i.k]?.[1] ?? i.d; }
    function clock(s) {
        s = Math.max(0, Math.round(s));
        const two = n => String(n).padStart(2, "0"), h = Math.floor(s / 3600), m = Math.floor(s / 60) % 60;
        return h ? h + ":" + two(m) + ":" + two(s % 60) : m + ":" + two(s % 60);
    }
    function day(t) {
        const d = new Date(t * 1000), now = new Date(), days = Math.round((new Date(now).setHours(0, 0, 0, 0) - new Date(d).setHours(0, 0, 0, 0)) / 86400000);
        return days === 0 ? "Today" : days === 1 ? "Yesterday" : Qt.locale().toString(d, d.getFullYear() === now.getFullYear() ? "dddd, d MMMM" : "d MMMM yyyy");
    }
    function open(list, i) { shown = list; at = i; }
    function close() { if (single) Qt.quit(); else at = -1; }
    // To the trash of Files, from where it can be taken back.
    function trash() {
        const i = item;
        if (!i || bin.running) return;
        bin.path = i.p;
        bin.command = ["gio", "trash", "--", i.p];
        bin.running = true;
    }
    signal problem(string text)
    Process {
        id: bin
        property string path
        onExited: code => {
            if (code !== 0) { root.problem("It could not be moved to the trash"); return; }
            const left = root.shown.filter(i => i.p !== path), next = Math.min(root.at, left.length - 1);
            root.items = root.items.filter(i => i.p !== path);
            if (next < 0) { root.close(); return; }
            root.at = next;
            root.shown = left;
        }
    }

    // A file opened from elsewhere is there at once, its neighbours a moment later.
    Component.onCompleted: if (single) {
        const ext = file.slice(file.lastIndexOf(".") + 1).toLowerCase();
        if (["jpg", "jpeg", "png", "gif", "bmp", "svg"].includes(ext)) open([{ p: file, t: 0, s: 0, v: false, o: false, k: "", d: 0, r: false }], 0);
    }
    property var news: ({})
    Timer { id: gather; interval: 250; onTriggered: { root.made = Object.assign({}, root.made, root.news); root.news = {}; } }
    Process {
        running: true
        command: root.single ? ["phone-gallery-index", "near", root.file] : ["phone-gallery-index"]
        stdout: SplitParser { onRead: line => {
            const o = JSON.parse(line);
            if (o.made) { root.news[o.made] = [o.r, o.d]; if (!gather.running) gather.start(); return; }
            root.items = o.items;
            root.known = true;
            if (root.single) { const i = o.items.findIndex(i => i.p === root.file); root.at = i; root.shown = o.items; }
        } }
        onExited: root.known = true
    }
}
