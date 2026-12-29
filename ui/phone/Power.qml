pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.Pipewire
import Quickshell.Wayland
import qs.modules.common

// Screen on/off and the lock. The lock is set before the screen goes dark, so it is what one sees on waking.
Singleton {
    id: root
    property bool on: true
    property bool locked: false
    property bool menu: false        // power buttons on the lock screen
    readonly property string mark: Quickshell.env("XDG_RUNTIME_DIR") + "/phone-unlocked"

    function lock() { Ui.close(); Ui.keyboard("hide"); locked = true; Quickshell.execDetached(["rm", "-f", mark]); }
    function unlock() { locked = false; menu = false; Ui.keyboard("hide"); Quickshell.execDetached(["touch", mark]); }
    signal asked()                   // the password box, please
    function ask() { if (locked && on) asked(); }
    function off() { if (!on) return; on = false; menu = false; Rec.stop(); lock(); dark.start(); }
    function wake() { if (on) return; on = true; dark.stop(); up.stop(); covered = lit = false; light(); }
    function light() { Hyprland.dispatch(`hl.dsp.dpms({ action = "on", monitor = "DSI-1" })`); }
    // A short look at the charge (Charge.qml) with the screen off. The phone stays off and locked for everything
    // else, and the lock screen is covered before there is light, so no notification is seen.
    property bool covered: false
    property bool lit: false
    function glance() { if (on || lit) return; covered = true; dark.stop(); up.restart(); }
    function blank() { if (on || !covered) return; up.stop(); lit = false; dark.restart(); }
    Timer { id: up; interval: 150; onTriggered: { root.light(); root.lit = true; } }
    function openMenu() {
        if (locked) menu = true;
        else { Ui.open("control"); Ui.page = "power"; }
    }
    // The screen may be dark when this program starts again, "on" has to be true then.
    Component.onCompleted: Hyprland.dispatch(`hl.dsp.dpms({ action = "on" })`)
    Timer { id: dark; interval: 180; onTriggered: if (Rec.on) restart(); else Hyprland.dispatch(`hl.dsp.dpms({ action = "off", monitor = "DSI-1" })`) } // the recorder needs a picture to end

    // Standby, some time after the screen went dark. It repeats, so the phone goes back to
    // sleep when something other than the power key woke it.
    readonly property bool sound: Pipewire.linkGroups.values.some(l => l.state === PwLinkState.Active)
    // Other devices need the home server or its DNS, also with the screen off, as long as it runs. Below 20 % the phone sleeps anyway.
    readonly property bool serving: Config.options.phone.serverAwake && Sys.battery > 20
    PwObjectTracker { objects: Pipewire.linkGroups.values }
    Timer {
        running: !root.on && Config.options.phone.standby && !Sys.plugged && !root.sound && !Store.busy && !Desk.on
        interval: 20000; repeat: true
        onTriggered: Quickshell.execDetached(["sh", "-c", (serving ? "[ -d /sys/fs/cgroup/system.slice/homedroid.service ] || [ -d /sys/fs/cgroup/system.slice/homedroid-mod-adguard.service ] || " : "") + "exec sudo -n /usr/local/bin/phone-sleep"])
    }

    // Locked after a start of the phone, but not after a restart of this program alone.
    FileView { path: root.mark; blockLoading: true; printErrors: false; onLoadFailed: root.locked = true }
    IdleMonitor {
        // The camera is looked at without touching the screen.
        enabled: root.on && !Desk.on && Config.options.phone.screenTimeout > 0 && (root.locked || !Ui.windows.some(w => w.workspace?.id === Ui.workspace && w.wayland?.appId === "phone-camera"))
        timeout: root.locked ? 15 : Config.options.phone.screenTimeout
        onIsIdleChanged: if (isIdle) root.off()
    }
    // The laptop's keyboard and mouse would keep the phone's screen on, so with the desktop only touches count.
    Timer {
        id: untouched
        running: root.on && Desk.on && Config.options.phone.screenTimeout > 0
        interval: (root.locked ? 15 : Config.options.phone.screenTimeout) * 1000
        onTriggered: root.off()
    }
    Connections { target: Desk; function onTouched() { if (untouched.running) untouched.restart(); } }

    // hyprland.lua picks the display mode from the saved options.
    Connections { target: Config.options.phone; function onRefreshRateChanged() { rate.restart(); } }
    Timer { id: rate; interval: 500; onTriggered: { Quickshell.execDetached(["hyprctl", "reload"]); Turn.again(); } }

    // Short press: screen off or on. Hold: power menu.
    GlobalShortcut {
        appid: "phone"; name: "power"
        property bool woke
        onPressed: { woke = !root.on; root.wake(); if (!woke) hold.start(); }
        onReleased: if (hold.running) { hold.stop(); root.off(); }
    }
    Timer { id: hold; interval: 500; onTriggered: root.openMenu() }
}
