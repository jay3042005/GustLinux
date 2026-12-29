import QtQuick
import QtQuick.Layouts
import Quickshell
import qs
import qs.modules.common
import qs.modules.common.widgets

// HomeLinux: the home server on this phone (Homedroid). A normal window, like Settings.
FloatingWindow {
    id: win
    title: "HomeLinux"
    visible: Ui.serverOpen
    updatesEnabled: Ui.seen(title)
    onClosed: Ui.serverOpen = false
    color: Appearance.m3colors.m3background
    readonly property var symbols: ({ ssh: "terminal", tailscale: "vpn_lock", wol: "power", network: "lan", ai: "smart_toy", web: "language", tunnel: "cloud", battery: "battery_android_full" })
    onVisibleChanged: if (!visible) Server.page = ""

    component Title: StyledText { font { family: Appearance.font.family.title; pixelSize: 32; weight: Font.Bold } color: Appearance.m3colors.m3onBackground }
    component Head: StyledText { leftPadding: 6; color: Appearance.colors.colSubtext; font { pixelSize: Appearance.font.pixelSize.smallie; weight: Font.DemiBold } }

    component HeroButton: GelButton {
        id: hb
        property string label
        property string symbol: ""
        property bool plain
        property color ink: plain ? Appearance.m3colors.m3onSurface : Appearance.colors.colOnPrimary
        implicitHeight: 44; radius: 22
        colBackground: plain ? Appearance.m3colors.m3surfaceContainerHigh : Appearance.colors.colPrimary
        Item { anchors.fill: parent; Row { anchors.centerIn: parent; spacing: 5; MaterialSymbol { visible: hb.symbol !== ""; anchors.verticalCenter: parent.verticalCenter; text: hb.symbol; fill: 1; iconSize: 20; color: hb.ink } StyledText { anchors.verticalCenter: parent.verticalCenter; text: hb.label; color: hb.ink; font.weight: Font.DemiBold } } }
    }

    Loader {
        anchors.fill: parent
        // Built once in the background, like Settings.
        active: Ui.serverOpen || prepared
        asynchronous: !Ui.serverOpen
        property bool prepared: false
        Timer { interval: 11000; running: true; onTriggered: { Server.warm = true; parent.prepared = true; } }
        sourceComponent: Item {
            Item { id: front; width: parent.width; height: parent.height
            Flickable {
                anchors { left: parent.left; right: parent.right; top: parent.top; bottom: parent.bottom }
                visible: Server.tab === "home"
                clip: true
                contentHeight: main.height + 96
                Column {
                    id: main
                    x: 14; y: 12; width: parent.width - 28
                    spacing: 14
                    Title { x: 4; text: "HomeLinux" }
                    Rectangle {
                        id: hero
                        readonly property bool moving: Server.state === "activating" || Server.state === "deactivating"
                        readonly property bool bad: Server.known && !Server.up && !moving
                        readonly property color ink: Appearance.m3colors.m3onSurface
                        property bool sure: false
                        width: parent.width; height: 158
                        radius: 28
                        color: Appearance.m3colors.m3surfaceContainerLow
                        Badge { id: sign; x: 16; y: 16; size: 56; symbol: hero.moving || !Server.known ? "hourglass_empty" : Server.up ? "dns" : "cloud_off"; tone: hero.bad ? "#ff3b30" : hero.moving ? "#ff9f0a" : "#34c759" }
                        Column {
                            anchors { left: sign.right; leftMargin: 14; right: parent.right; rightMargin: 14; verticalCenter: sign.verticalCenter }
                            StyledText { width: parent.width; elide: Text.ElideRight; text: Server.state === "activating" ? "Starting…" : Server.state === "deactivating" ? "Stopping…" : !Server.known ? "Looking…" : Server.up ? "Server is running" : Server.state === "failed" ? "Server has failed" : "Server is off"; color: hero.ink; font { pixelSize: 19; weight: Font.DemiBold } }
                            StyledText { width: parent.width; elide: Text.ElideRight; text: hero.moving ? "This can take a minute" : Server.up ? Server.running + " of " + Server.mine.length + " apps on" + (Server.status.ip ? ", " + Server.status.ip : "") : Server.known ? "All its apps are off" : ""; color: hero.ink; opacity: 0.8; font.pixelSize: Appearance.font.pixelSize.smallie }
                        }
                        RowLayout {
                            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 14 }
                            visible: Server.known && !hero.moving
                            spacing: 8
                            HeroButton { visible: Server.up && !hero.sure; Layout.fillWidth: true; label: "Dashboard"; onClicked: Ui.web("http://127.0.0.1:8800") }
                            HeroButton { visible: Server.up && !hero.sure; label: "Stop"; symbol: "stop"; plain: true; Layout.preferredWidth: 104; onClicked: hero.sure = true }
                            HeroButton { visible: hero.sure; Layout.fillWidth: true; label: "Keep running"; plain: true; onClicked: hero.sure = false }
                            HeroButton { visible: hero.sure; Layout.fillWidth: true; label: "Stop all"; symbol: "stop"; colBackground: Appearance.colors.colError; ink: Appearance.colors.colOnError; onClicked: { hero.sure = false; Server.server("stop"); } }
                            HeroButton { visible: !Server.up; Layout.fillWidth: true; label: "Start server"; symbol: "play_arrow"; onClicked: Server.server("start") }
                        }
                    }
                    Note { visible: hero.sure; text: "This stops every app, website and service of the server" + (Server.dns ? ". Home DNS stays on." : ".") + " It stays off until you tap Start, or until the phone restarts."; color: Appearance.colors.colError }
                    RowLayout {
                        width: parent.width; spacing: 8; uniformCellSizes: true; opacity: Server.up ? 1 : 0.4
                        StatCard { Layout.fillWidth: true; icon: "memory"; label: "Processor"; value: Math.round(Server.status.cpu) + " %"; tone: "#0a84ff" }
                        StatCard { Layout.fillWidth: true; icon: "memory_alt"; label: "Memory"; value: Server.status.ram + " %"; tone: "#5e5ce6" }
                    }
                    RowLayout {
                        width: parent.width; spacing: 8; uniformCellSizes: true; opacity: Server.up ? 1 : 0.4
                        StatCard { Layout.fillWidth: true; icon: "device_thermostat"; label: "Processor heat"; value: Math.round(Server.status.cpuTemp) + " °C"; tone: "#ff9f0a" }
                        StatCard { Layout.fillWidth: true; icon: "hard_drive"; label: "Free space"; value: Math.round(Server.status.free / 1024) + " GB"; tone: "#8e8e93" }
                    }
                    Section {
                        SwitchBox { text: "Home DNS (AdGuard)"; icon: "shield"; tone: "#34c759"; checked: Server.dns; onToggled: Server.send("dns", Server.dns ? "off" : "on") }
                        footer: Server.dns ? "Blocks ads for all devices at home. It also runs while the server is off." : "While this is off, devices that use this phone for DNS cannot open websites."
                    }
                    Section {
                        SwitchRow { text: "On with Screen Off"; icon: "bedtime_off"; tone: "#5e5ce6"; path: "phone.serverAwake" }
                        footer: "On battery the server and Home DNS keep running down to 20 %, then the phone sleeps. This uses more battery. With a cable in, the phone always stays on."
                    }
                    Head { visible: Server.mine.length > 0; text: "Your server apps" }
                    Column {
                        width: parent.width
                        Repeater { model: Server.mine; ServerRow { required property var modelData; required property int index; app: modelData; first: index === 0; last: index === Server.mine.length - 1 } }
                    }
                    Note { visible: Server.problem !== ""; text: Server.problem; color: Appearance.colors.colError }
                    LoginBox { visible: Server.up; app: "dashboard"; label: "Show the dashboard password" }
                }
            }
            Item {
                anchors { left: parent.left; right: parent.right; top: parent.top; bottom: parent.bottom }
                visible: Server.tab === "more"
                Title { x: 18; y: 12; text: "Get apps" }
                ListView {
                    anchors { fill: parent; leftMargin: 14; rightMargin: 14; topMargin: 58 }
                    clip: true; bottomMargin: 80
                    model: Server.more
                    delegate: ServerRow { required property var modelData; required property int index; width: ListView.view.width; app: modelData; switched: false; status: Server.job.running && Server.jobId === modelData.id ? Server.job.title : modelData.size; first: index === 0; last: index === ListView.view.count - 1 }
                }
            }
            Item {
                anchors { left: parent.left; right: parent.right; top: parent.top; bottom: parent.bottom }
                visible: Server.tab === "tools"
                Title { x: 18; y: 12; text: "Tools" }
                ListView {
                    anchors { fill: parent; leftMargin: 14; rightMargin: 14; topMargin: 58 }
                    clip: true; bottomMargin: 80
                    model: Server.core
                    delegate: ServerRow { required property var modelData; required property int index; width: ListView.view.width; app: modelData; symbol: win.symbols[modelData.id] ?? "extension"; first: index === 0; last: index === ListView.view.count - 1 }
                }
            }
            }
            TabGlass {
                tabs: [["home", "dns", "Server"], ["more", "add_circle", "Get Apps"], ["tools", "tune", "Tools"]]
                current: Server.tab
                onPicked: id => { Server.page = ""; Server.tab = id; Ui.keyboard("hide"); }
            }
            // An app glides in from the right.
            QtObject { id: hold; property var app: null; readonly property var want: Server.byId[Server.page] ?? null; onWantChanged: if (want) app = want }
            PageStack {
                open: hold.want !== null
                ready: hold.app !== null
                under: front
                onBack: Server.page = ""
                page: ServerPage { app: hold.app; symbol: win.symbols[hold.app?.id] ?? "" }
            }
        }
    }
}
