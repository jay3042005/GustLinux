pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Networking
import Quickshell.Services.Notifications
import qs.services

Singleton {
    id: root
    property int battery: 0
    property string supply: ""     // Charging, Not charging, Full, Discharging
    readonly property bool charging: supply === "Charging"
    property bool plugged: true
    property real batteryTemp: 0
    property int chargeLimit: 100 // charge-guard stops there
    property real brightness: 0.5
    property int memory: 0
    property int disk: 0
    property string uptime: ""
    readonly property var wifi: Networking.devices.values.find(d => d.type === DeviceType.Wifi) ?? null
    // Without the scanner the networks that are not saved leave the list, also the one a password is typed for.
    // There are several Wi-Fi pages, so they are counted here and none turns it off for another.
    property int wifiPages: 0
    Binding { target: root.wifi; when: root.wifi !== null; property: "scannerEnabled"; value: Power.on && (root.wifiPages > 0 || Ui.wifiAsk !== ""); restoreMode: Binding.RestoreNone }
    readonly property var network: wifi?.networks.values.find(n => n.connected) ?? null
    readonly property alias notifications: server.trackedNotifications
    property var popup: null

    // One warning each at 20, 10 and 5 %. UPower switches the phone off at 3 %.
    property int warnedAt: 100
    function warnLow() {
        if (plugged) { warnedAt = 100; return; }
        const step = [5, 10, 20].find(v => battery <= v) ?? 100;
        if (step >= warnedAt) return;
        warnedAt = step;
        Quickshell.execDetached(["notify-send", "-a", "Battery", "-u", step < 20 ? "critical" : "normal", "Battery low: " + battery + "%", step < 20 ? "Plug in the charger. The phone switches off at 3%." : "Plug in the charger soon."]);
    }

    // The light on the back. It may still be on from before a restart of this program.
    property bool torch: false
    function toggleTorch() { torch = !torch; Quickshell.execDetached(["sudo", "-n", "/usr/local/bin/phone-torch", torch ? "on" : "off"]); }
    Process { running: true; command: ["systemctl", "-q", "is-active", "phone-torch"]; onExited: code => root.torch = code === 0 }

    // The jack does not report a plug yet, so the output is picked by hand.
    readonly property var outputs: ({ Speaker: { name: "Speaker", icon: "speaker_phone" }, Headphones: { name: "Headphones", icon: "headphones" }, Earpiece: { name: "Earpiece", icon: "phone_in_talk" } })
    readonly property string output: Object.keys(outputs).find(o => Audio.sink?.name.includes(o)) ?? "Speaker"
    // Headphones or a speaker over Bluetooth take the sound by themselves.
    readonly property bool bluetoothSound: Audio.sink?.name.startsWith("bluez") ?? false
    readonly property string outputName: bluetoothSound ? Audio.sink.description : outputs[output].name
    readonly property string outputIcon: bluetoothSound ? "bluetooth_connected" : outputs[output].icon
    function nextOutput() {
        if (bluetoothSound) return;
        const all = Object.keys(outputs);
        setOutput(all[(all.indexOf(output) + 1) % all.length]);
    }
    function setOutput(to) {
        Quickshell.execDetached(["pactl", "set-card-profile", "alsa_card.platform-sound", `HiFi (${[to, "Mic"].sort().join(", ")})`]);
    }
    function wifiIcon(n) {
        if (!Networking.wifiEnabled) return "wifi_off";
        if (!n) return "signal_wifi_statusbar_not_connected";
        return n.signalStrength > 0.7 ? "signal_wifi_4_bar" : n.signalStrength > 0.4 ? "network_wifi_3_bar" : "network_wifi_1_bar";
    }
    function setBrightness(v) {
        brightness = Math.max(0.02, Math.min(1, v));
        if (!lightTimer.running) lightTimer.start();
    }
    // At most 20 writes a second while the slider moves.
    Timer { id: lightTimer; interval: 50; onTriggered: Quickshell.execDetached(["brightnessctl", "-q", "s", Math.round(root.brightness * 100) + "%"]) }
    FileView { id: fCap; path: "/sys/class/power_supply/mt6358-battery/capacity"; onLoaded: root.battery = parseInt(text()) }
    FileView { id: fState; path: "/sys/class/power_supply/mt6358-battery/status"; onLoaded: root.supply = text().trim() }
    FileView { id: fLimit; path: "/etc/charge-guard.conf"; onLoaded: root.chargeLimit = parseInt(text().match(/^limit=(\d+)/m)?.[1] ?? 100) }
    Process { id: setLimit; onExited: fLimit.reload() }
    function limitCharge(to) { chargeLimit = to; setLimit.command = ["sudo", "-n", "/usr/local/bin/phone-charge-limit", to]; setLimit.running = true; }
    FileView { id: fPlug; path: "/sys/class/power_supply/bq25890-charger-0/online"; onLoaded: root.plugged = text().trim() !== "0" }
    FileView { id: fTemp; path: "/sys/class/power_supply/mt6358-battery/temp"; onLoaded: root.batteryTemp = parseInt(text()) / 10 }
    FileView { path: "/sys/class/backlight/14014000.dsi.0/brightness"; onLoaded: root.brightness = parseInt(text()) / 2047 }
    FileView {
        id: fMem
        path: "/proc/meminfo"
        onLoaded: { const v = k => parseInt(text().match(new RegExp(k + ":\\s+(\\d+)"))[1]); root.memory = Math.round(100 - 100 * v("MemAvailable") / v("MemTotal")); }
    }
    FileView {
        id: fUp
        path: "/proc/uptime"
        onLoaded: { const m = Math.floor(parseInt(text()) / 60); root.uptime = (m >= 1440 ? Math.floor(m / 1440) + "d " : "") + Math.floor(m / 60) % 24 + "h " + m % 60 + "m"; }
    }
    Process { id: df; command: ["df", "--output=pcent", "/"]; running: true; stdout: StdioCollector { onStreamFinished: root.disk = parseInt(text.split("\n")[1]) } }
    Timer { interval: 600000; running: true; repeat: true; onTriggered: df.running = true }
    Timer { interval: 10000; running: true; repeat: true; onTriggered: { root.warnLow(); fCap.reload(); fTemp.reload(); fMem.reload(); fUp.reload(); } }
    Timer { interval: Power.on ? 2000 : 10000; running: true; repeat: true; onTriggered: { fState.reload(); fPlug.reload(); } }
    function readPower() { fPlug.reload(); fState.reload(); fCap.reload(); fTemp.reload(); }
    // The kernel tells at once when the cable goes in or out, the timers are for what it does not tell.
    Process {
        id: events
        running: true
        command: ["udevadm", "monitor", "--kernel", "--subsystem-match=power_supply"]
        stdout: SplitParser { splitMarker: ""; onRead: told.start() } // whole pieces: cut into lines, the first event got lost
        onExited: listen.start()
    }
    Timer { id: told; interval: 40; onTriggered: root.readPower() }
    Timer { id: listen; interval: 10000; onTriggered: events.running = true }
    NotificationServer {
        id: server
        keepOnReload: true
        bodySupported: true
        actionsSupported: true
        imageSupported: true
        onNotification: n => { n.tracked = true; if (!n.lastGeneration) root.popup = n; }
    }
}
