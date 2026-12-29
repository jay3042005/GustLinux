import QtQuick
import Quickshell
import Quickshell.Io
import qs
import qs.modules.common
import qs.modules.common.widgets

// Settings > Startup Apps: programs that start with the phone. phone-startup knows and switches them.
Column {
    id: root
    property bool seen: true
    property var items: []
    property string asking: ""   // the service that is about to be switched off
    property string busy: ""
    property string problem: ""
    width: parent?.width ?? 0
    spacing: 20
    function send(what, unit, stop) {
        if (order.running) return;
        asking = ""; problem = ""; busy = unit;
        order.command = ["sudo", "-n", "/usr/local/bin/phone-startup", what, unit, ...(stop ? ["stop"] : [])];
        order.running = true;
    }
    function status(i) {
        if (busy === i.unit) return "One moment…";
        if (i.state === "activating") return "Starting…";
        if (i.state === "deactivating") return "Stopping…";
        if (i.state === "active") return !i.on ? "Running until a restart" : "Running" + (i.memory ? ", " + Store.size(i.memory) + " memory" : "");
        return i.state === "failed" ? "Stopped with an error" : i.on ? "Not running now" : "Off";
    }
    Process {
        id: read
        command: ["phone-startup", "list"]
        // While an order runs the old state would make the switch jump back.
        stdout: StdioCollector { onStreamFinished: { if (order.running) return; try { const l = JSON.parse(text); if (JSON.stringify(l) !== JSON.stringify(root.items)) root.items = l; root.busy = ""; } catch (e) {} } }
    }
    Timer { interval: 3000; repeat: true; triggeredOnStart: true; running: root.seen && root.visible && Power.on; onTriggered: read.running = true }
    Process {
        id: order
        property string wrong
        onStarted: wrong = ""
        stderr: StdioCollector { onStreamFinished: order.wrong = text.trim() }
        onExited: code => { if (code !== 0) root.problem = wrong || "That did not work."; read.running = false; again.start(); }
    }
    Timer { id: again; interval: 150; onTriggered: read.running = true }

    component Answer: GelButton {
        id: answer
        property string label
        property color ink: Appearance.colors.colPrimary
        width: parent.width; implicitHeight: 42; radius: 21
        Item { anchors.fill: parent; StyledText { anchors.centerIn: parent; text: answer.label; color: answer.ink; font.weight: Font.DemiBold } }
    }

    Note { visible: root.problem !== ""; text: root.problem; color: Appearance.colors.colError }
    Section {
        visible: root.items.length > 0
        title: "Start with the Phone"
        footer: "Apps from the home screen never start by themselves. Wi-Fi, sound, charging protection and the camera belong to the system and always start."
        Repeater {
            model: root.items.length
            Item {
                id: line
                required property int index
                readonly property var item: root.items[index] ?? ({ unit: "", name: "", icon: "", tone: "gray", warn: "", state: "", on: false })
                readonly property bool open: root.asking === item.unit && item.unit !== ""
                width: parent.width
                height: 64 + (open ? ask.height : 0)
                clip: true
                Behavior on height { Glide { duration: 260 } }
                Hairline { inset: 44 }
                Badge { id: sym; y: 17; symbol: line.item.icon; tone: line.item.tone }
                Column {
                    anchors { left: parent.left; leftMargin: 44; right: knob.left; rightMargin: 8 }
                    y: 32 - height / 2
                    StyledText { width: parent.width; elide: Text.ElideRight; text: line.item.name; color: Appearance.m3colors.m3onSurface; font.pixelSize: Appearance.font.pixelSize.normal }
                    StyledText { width: parent.width; elide: Text.ElideRight; text: root.status(line.item); color: line.item.state === "failed" ? Appearance.colors.colError : Appearance.colors.colSubtext; font.pixelSize: Appearance.font.pixelSize.smallie }
                }
                IosSwitch { id: knob; anchors.right: parent.right; y: 18; checked: line.item.on && !line.open; held: touch.pressed ? 1 : 0 }
                MouseArea {
                    id: touch
                    width: parent.width; height: 64
                    onClicked: if (line.open) root.asking = ""; else if (!line.item.on) root.send("on", line.item.unit); else root.asking = line.item.unit
                }
                Column {
                    id: ask
                    y: 64; width: parent.width
                    visible: line.height > 65
                    spacing: 8; bottomPadding: 14
                    StyledText { visible: line.item.warn !== ""; width: parent.width; wrapMode: Text.Wrap; bottomPadding: 4; text: line.item.warn; color: Appearance.m3colors.m3onSurface; font.pixelSize: Appearance.font.pixelSize.small }
                    Answer { label: line.item.now ? "Turn Off" : line.item.state === "active" ? "Turn Off and Stop Now" : "Turn Off"; ink: Appearance.colors.colError; onClicked: root.send("off", line.item.unit, !line.item.now) }
                    Answer { visible: !line.item.now && line.item.state === "active"; label: "Turn Off from the Next Restart"; onClicked: root.send("off", line.item.unit, false) }
                    Answer { label: "Cancel"; ink: Appearance.m3colors.m3onSurface; onClicked: root.asking = "" }
                }
            }
        }
    }
    Section {
        visible: root.items.some(i => i.unit === "homedroid.service")
        footer: "Immich and other apps of the home server start together with Homedroid. Switch single ones in HomeLinux."
        NavRow { symbol: "dns"; tone: "#12a5a5"; name: "Open HomeLinux"; onOpened: { Ui.settingsPage = ""; Ui.launch(DesktopEntries.byId("phone-server")); } }
    }
}
