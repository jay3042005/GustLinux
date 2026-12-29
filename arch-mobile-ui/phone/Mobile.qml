pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs

// The modem: network and signal for the status bar, and new texts, which become notifications.
Singleton {
    id: root
    property var status: ({ modem: "off" })
    property int unread: 0
    readonly property bool on: status.modem === "ready"
    readonly property bool sim: status.sim === "ready"
    readonly property bool registered: ["on", "roaming"].includes(status.calls) || ["on", "roaming"].includes(status.data)
    readonly property bool dataOn: status.data_on === true
    readonly property bool online: status.internet === "on"   // the way to the internet is the SIM
    property bool turning: false                              // the switch in Settings was just used
    property string problem: ""
    onOnChanged: turning = false
    // Starting takes about half a minute.
    readonly property string words: status.modem === "starting" || turning && !on ? "Starting…" : !on ? "Off" : status.sim === "none" ? "No SIM card" : status.sim === "locked" ? "SIM locked" : !sim ? "Starting…" : registered ? [status.network, status.type].filter(w => w).join(" ") : "No service"
    function tell(line) { work.write(JSON.stringify({ do: "tell", line: line }) + "\n"); }
    function switchData() { tell("data " + (dataOn ? "off" : "on")); }
    function power(on) {
        if (order.running) return;
        problem = ""; turning = on;
        order.command = ["sudo", "-n", "/usr/local/bin/phone-startup", on ? "on" : "off", "phone-modem.service", ...(on ? [] : ["stop"])];
        order.running = true;
    }
    Process {
        id: order
        stderr: StdioCollector { onStreamFinished: root.problem = text.trim() }
        onExited: code => { if (code) root.turning = false; }
    }
    // The notification stays a helper's; open and copy are its answers.
    function show(m) {
        const code = /code|otp|pin|passcode|verif|password/i.test(m.text) ? m.text.match(/(?:^|[^\d.,₱P])(\d{4,8})(?![\d,])/)?.[1] : undefined;
        Quickshell.execDetached(["sh", "-c", `case $(notify-send -a Messages -i phone-messages -A default=Open \${4:+-A copy="Copy $4"} -- "$1" "$2") in default) qs -c phone ipc call phone texts "$3";; copy) printf %s "$4" | wl-copy;; esac`,
            "sh", m.name || m.number, m.text, m.peer, code ?? ""]);
        Power.wake();
    }
    Process {
        id: work
        running: true
        stdinEnabled: true
        command: ["phone-modem", "app", "notify"]
        stdout: SplitParser { onRead: line => {
            const o = JSON.parse(line);
            if (o.status) root.status = o.status;
            if (o.unread !== undefined) root.unread = o.unread;
            // After the phone was off, many at once: only the last ones.
            for (const m of (o.news ?? []).slice(-5)) root.show(m);
        } }
        onExited: again.start()
    }
    Timer { id: again; interval: 5000; onTriggered: work.running = true }
}
