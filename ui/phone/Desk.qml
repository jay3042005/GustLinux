pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs
import qs.modules.common

// The desktop on a laptop at the cable. phone-desk talks to the laptop and makes the second, invisible
// screen; its workspaces are 101 and up, and the rest of this program leaves them alone (Ui.windows).
Singleton {
    id: root
    property string laptop: ""      // the one at the cable, "" none
    property bool known: false      // allowed before
    property bool on: false
    property bool starting: false
    readonly property bool sound: Config.options.phone.deskSound
    onSoundChanged: if (on) send({ do: "sound", on: sound })
    signal touched()                // the phone itself is used while the desktop runs
    readonly property var cards: card ? [card] : []
    property var card: null         // looks like a notification to NotifCard.qml

    function make() {
        const go = { identifier: "start", text: known ? "Start" : "Allow and Start", invoke: () => { root.start(); if (Ui.panelShown) Ui.close(); } };
        card = !laptop ? null : {
            ongoing: true, appName: "Desktop", appIcon: "", desktopEntry: "", image: "", summary: on ? "Desktop is on" : laptop + " connected",
            body: on ? "Shown on " + laptop : known ? "Use the phone as a desktop on this laptop?" : "Allow this laptop to show and control a desktop of this phone?",
            actions: on ? [{ identifier: "stop", text: "Stop", invoke: () => root.stop() }] : [go],
            dismiss: () => { if (root.on) root.stop(); else root.card = null; }
        };
    }
    onOnChanged: { make(); Quickshell.execDetached(["gsettings", "set", "org.gnome.desktop.wm.preferences", "button-layout", on ? ":close" : ""]); }
    function offer() { if (!laptop || on || starting) return; make(); if (!Power.locked) Sys.popup = card; }
    Connections { target: Power; function onLockedChanged() { if (!Power.locked && root.waiting) { root.waiting = false; root.offer(); } } }
    property bool waiting: false    // plugged in while the phone was locked

    function start() {
        Sys.popup = null;
        if (on || starting) return;
        if (!laptop) { Quickshell.execDetached(["notify-send", "-a", "Desktop", "No laptop connected", "Plug the phone into the laptop. \"Phone Desktop\" has to run there."]); return; }
        starting = true; slow.restart();
        send({ do: "start", allow: true, size: Config.options.phone.deskSize, hz: Config.options.phone.deskHz, sound: sound });
    }
    function stop() { Sys.popup = null; send({ do: "stop" }); }
    function toggle() { if (on) stop(); else start(); }
    function forget() { send({ do: "forget" }); known = false; make(); }
    function send(o) { if (link.running) link.write(JSON.stringify(o) + "\n"); }
    Timer { id: slow; interval: 12000; onTriggered: root.starting = false }

    function take(o) {
        if (o.t === "laptop") { laptop = o.name; known = o.known; if (Power.locked) { waiting = true; make(); } else offer(); }
        else if (o.t === "gone") { laptop = ""; waiting = false; starting = false; card = null; if (Sys.popup?.appName === "Desktop") Sys.popup = null; }
        else if (o.t === "ask") { if (!Power.locked) start(); }
        else if (o.t === "on") { starting = false; known = true; on = true; }
        else if (o.t === "off") { on = false; Ui.bring(); tidied.restart(); }
        else if (o.t === "touch") touched();
        else if (o.t === "error") Quickshell.execDetached(["notify-send", "-a", "Desktop", "Desktop stopped", o.text]);
    }
    Timer { id: tidied; interval: 300; onTriggered: root.send({ do: "clean" }) }
    // Windows of a desktop that ended together with this program.
    Timer { running: true; interval: 1500; onTriggered: if (!root.on) Ui.bring() }
    Process {
        id: link
        running: true; stdinEnabled: true
        command: ["phone-desk"]
        stdout: SplitParser { onRead: l => { try { root.take(JSON.parse(l)); } catch (e) { console.warn("desk:", e); } } }
        onExited: { root.on = root.starting = false; root.laptop = ""; root.card = null; Ui.bring(); again.start(); }
    }
    Timer { id: again; interval: 3000; onTriggered: link.running = true }

    // The on-screen keyboard is for the phone, not for text fields on the laptop.
    property bool phoneTypes: false // the password on the lock screen
    readonly property bool away: on && !phoneTypes && Ui.drawer <= 0 && Ui.wifiAsk === "" && (Hyprland.focusedWorkspace?.id ?? 1) > 100
    onAwayChanged: Quickshell.execDetached(["gsettings", "set", "org.gnome.desktop.a11y.applications", "screen-keyboard-enabled", away ? "false" : "true"])
}
