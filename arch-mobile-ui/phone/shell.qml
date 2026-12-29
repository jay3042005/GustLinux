//@ pragma UseQApplication
//@ pragma IconTheme Papirus
//@ pragma Env LANG=C.UTF-8
//@ pragma Env QT_QUICK_CONTROLS_STYLE=Basic
// Phone shell for the POCO C65. The flow is ours; colours, shapes, clocks and controls are the parts of end4-pC in modules/ (GPL-3.0).
import QtQuick
import Quickshell
import Quickshell.Io
import qs

ShellRoot {
    Component.onCompleted: Theme.apply()
    Home {}
    StatusBar {}
    GestureBar {}
    Panels {}
    Popup {}
    Volume {}
    Lock {}
    Settings {}
    AppStore {}
    HomeLinux {}
    Pairing {}
    IpcHandler {
        target: "phone"
        function home(): void { Ui.home(); }
        function open(name: string): void { Ui.open(name); }
        function page(name: string): void { Ui.page = name; }
        function close(): void { Ui.close(); }
        function record(): void { Rec.toggle(); }
        function search(): void { Ui.drawer = 1; }
        function settings(): void { Ui.settings(""); }
        function settingsPage(name: string): void { Ui.settings(name); }
        function desk(what: string): void { Desk[what](); }
        function server(what: string): void { if (what) Server.show(what); Ui.launch(DesktopEntries.byId("phone-server")); }
        function store(id: string): void { Ui.store(id); }
        function install(id: string): void { Store.install(Store.byId[id]); }
        function remove(id: string): void { Store.remove(id); }
        function power(what: string): void { if (what === "menu") Power.openMenu(); else if (what === "on") Power.wake(); else if (what === "off") Power.off(); else Power[what](); }
        function texts(peer: string): void { Ui.texts(peer); }
        function launch(id: string): void { Ui.launch(DesktopEntries.byId(id)); }
        function set(path: string, json: string): void { Ui.set(path, JSON.parse(json)); }
    }
}
