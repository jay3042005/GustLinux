import QtQuick
import qs
import qs.modules.common

// Settings > Mobile Network: the SIM card, its network and its internet.
Column {
    id: root
    readonly property var status: Mobile.status
    readonly property bool active: Mobile.on || Mobile.turning || status.modem === "starting"
    width: parent?.width ?? 0
    spacing: 20
    Section {
        footer: Mobile.problem || (root.active ? "" : "While this is off, there are no texts and no internet from the SIM card.")
        SwitchBox { text: "Mobile Network"; icon: "signal_cellular_alt"; tone: "#34c759"; checked: root.active; onToggled: Mobile.power(!root.active) }
        SwitchBox { visible: Mobile.sim; text: "Mobile Data"; icon: "swap_vert"; tone: "#0a84ff"; checked: Mobile.dataOn; onToggled: Mobile.switchData() }
    }
    Section {
        visible: root.active
        footer: !Mobile.sim ? "" : Mobile.online ? "If web pages do not open now, the SIM has no load or no data promo." : "The phone uses mobile data only when there is no Wi-Fi. It takes load from the SIM."
        InfoRow { name: "SIM Card"; value: ({ ready: "Ready", none: "No card", locked: "Locked with a PIN" })[root.status.sim] ?? "Starting…" }
        InfoRow { visible: Mobile.sim; name: "Network"; value: Mobile.registered ? Mobile.words : root.status.data === "refused" ? "Refused by the network" : "Searching…" }
        InfoRow { visible: Mobile.registered; name: "Signal"; value: root.status.dbm ? ["None", "Weak", "Fair", "Good", "Very good"][root.status.level] + ", " + root.status.dbm + " dBm" : "" }
        InfoRow { visible: Mobile.sim; name: "Internet"; value: ({ on: "Connected", wifi: "Waiting, Wi-Fi is used", connecting: "Connecting…", "no service": "No service" })[root.status.internet] ?? "Off" }
    }
}
