import QtQuick
import Quickshell
import Quickshell.Networking
import Quickshell.Services.Mpris
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets

// Four columns of glass. While the finger pulls, the rows arrive one after the other.
Item {
    id: root
    readonly property real unit: 70
    readonly property bool flat: width > height     // the phone lies on its side: every two rows go beside the two before
    readonly property real gap: (Math.min(width, 392) - 48 - 4 * unit) / 3
    readonly property real step: unit + gap
    readonly property real p: Math.max(0, Math.min(1, Ui.progress))
    readonly property var player: Mpris.players.values.find(m => m.isPlaying) ?? Mpris.players.values[0] ?? null
    Timer { id: keys; interval: 400; onTriggered: Ui.keyboard("show") }

    // A place in the grid
    component Cell: Item {
        id: cell
        property int col
        property int row
        property int wide: 1
        property int tall: 1
        readonly property real k: Math.max(0, Math.min(1, (root.p - 0.07 * row) / (1 - 0.35)))
        x: (root.flat ? col + 4 * Math.floor(row / 2) : col) * root.step; y: (root.flat ? row % 2 : row) * root.step
        width: wide * root.step - root.gap; height: tall * root.step - root.gap
        opacity: k
        transform: [Scale { origin.x: cell.width / 2; xScale: 0.82 + 0.18 * cell.k; yScale: xScale }, Translate { y: (cell.k - 1) * (26 + 16 * cell.row) }]
    }
    component Film: Glass { dark: true; solid: 0.12; shine: 0.6 }
    component Word: StyledText { color: "white"; elide: Text.ElideRight; font { pixelSize: Appearance.font.pixelSize.smallie; weight: Font.DemiBold } }
    // Wi-Fi and Bluetooth: the circle switches, the words open the page.
    component Line: Item {
        id: line
        property alias symbol: knob.symbol
        property alias toggled: knob.toggled
        property string name
        property string status
        property string page
        signal switched()
        width: parent.width; height: 58
        Toggle { id: knob; x: 0; width: 50; height: 50; anchors.verticalCenter: parent.verticalCenter; strong: true; tone: "#0a84ff"; onSwitched: line.switched() }
        Column {
            anchors { left: knob.right; leftMargin: 9; right: parent.right; verticalCenter: parent.verticalCenter }
            Word { width: parent.width; text: line.name }
            Word { width: parent.width; text: line.status; opacity: 0.65; font.pixelSize: 11 }
        }
        MouseArea { anchors { fill: parent; leftMargin: 54 } onClicked: Ui.page = line.page }
    }

    Item {
        id: crown
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 24; topMargin: 0 }
        opacity: root.p; height: 88
        StyledText { x: 6; y: 6; text: DateTime.shortTime; color: "white"; font { pixelSize: Appearance.font.pixelSize.normal; weight: Font.DemiBold } }
        StatusIcons { anchors { right: parent.right } y: 8 }
        IconButton { y: 40; size: 42; symbol: "settings"; ink: "white"; opacity: 1 - sheet.k; colBackground: Qt.rgba(1, 1, 1, 0.14); onClicked: Ui.settings("") }
        Word { anchors { horizontalCenter: parent.horizontalCenter } y: 52; text: Sys.batteryTemp.toFixed(0) + "°, up " + Sys.uptime; opacity: 0.7 * (1 - sheet.k) }
        IconButton { anchors.right: parent.right; y: 40; size: 42; symbol: "power_settings_new"; ink: "white"; opacity: 1 - sheet.k; colBackground: Qt.rgba(1, 1, 1, 0.14); onClicked: Ui.page = "power" }
    }

    Item {
        id: grid
        width: root.flat ? 12 * root.step - root.gap : parent.width - 48
        x: (parent.width - width) / 2
        y: root.flat ? 134 : 104; height: root.flat ? 2 * root.step : parent.height - y
        transformOrigin: root.flat ? Item.Top : Item.Center
        opacity: 1 - sheet.k
        scale: (root.flat ? Math.min(1, (parent.width - 40) / width) : 1) * (1 - 0.06 * sheet.k)
        visible: opacity > 0
        Cell {
            col: 0; row: 0; wide: 2; tall: 2
            Film { anchors.fill: parent; radius: 36 }
            Column {
                anchors { left: parent.left; right: parent.right; margins: 12; rightMargin: 6; verticalCenter: parent.verticalCenter }
                spacing: 6
                Line { symbol: Sys.wifiIcon(Sys.network); name: "Wi-Fi"; status: !Networking.wifiEnabled ? "Off" : Sys.network?.name ?? "Not connected"; toggled: Networking.wifiEnabled; onSwitched: Networking.wifiEnabled = !Networking.wifiEnabled; page: "wifi" }
                Line { symbol: BluetoothStatus.connected ? "bluetooth_connected" : "bluetooth"; name: "Bluetooth"; status: !toggled ? "Off" : BluetoothStatus.firstActiveDevice?.name ?? "On"; toggled: BluetoothStatus.enabled; onSwitched: BluetoothStatus.togglePower(); page: "bluetooth" }
            }
        }
        Cell {
            col: 2; row: 0; wide: 2; tall: 2
            Film { anchors.fill: parent; radius: 36 }
            Word { x: 16; y: 18; width: parent.width - 32; text: root.player?.trackTitle || "Not Playing" }
            Word { x: 16; y: 37; width: parent.width - 32; text: root.player?.trackArtist || root.player?.identity || ""; opacity: 0.65; font.pixelSize: 12 }
            Row {
                anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 18 }
                opacity: root.player ? 1 : 0.4
                component Press: Item {
                    property string symbol
                    property real size: 30
                    signal tapped()
                    width: 44; height: 46
                    MaterialSymbol { anchors.centerIn: parent; text: parent.symbol; iconSize: parent.size; fill: 1; color: "white"; id: sign; transform: Jelly { body: sign; grow: -0.2; down: on.pressed; finger: Qt.point(on.mouseX - sign.x, on.mouseY - sign.y) } }
                    MouseArea { id: on; anchors.fill: parent; onClicked: parent.tapped() }
                }
                Press { symbol: "fast_rewind"; onTapped: root.player?.previous() }
                Press { symbol: root.player?.isPlaying ? "pause" : "play_arrow"; size: 42; onTapped: root.player?.togglePlaying() }
                Press { symbol: "fast_forward"; onTapped: root.player?.next() }
            }
        }
        Cell { col: 0; row: 2; Toggle { anchors.fill: parent; symbol: "dark_mode"; tone: "#5e5ce6"; toggled: Config.options.appearance.dark; onSwitched: Config.options.appearance.dark = !toggled } }
        Cell { col: 1; row: 2; Toggle { anchors.fill: parent; symbol: "speed"; tone: "#34a853"; toggled: Config.options.phone.refreshRate > 60; onSwitched: Config.options.phone.refreshRate = toggled ? 60 : 90 } }
        Cell {
            col: 0; row: 3; wide: 2
            Film { id: out; anchors.fill: parent; radius: 35; transform: Jelly { id: soft; body: out; down: next.pressed; finger: Qt.point(next.mouseX, next.mouseY) } glow: soft.part; finger: soft.finger }
            MaterialSymbol { x: 20; anchors.verticalCenter: parent.verticalCenter; text: Sys.outputIcon; iconSize: 25; fill: 1; color: "white" }
            Column { x: 56; width: parent.width - 66; anchors.verticalCenter: parent.verticalCenter; Word { width: parent.width; text: "Sound" } Word { width: parent.width; text: Sys.outputName; opacity: 0.65; font.pixelSize: 11 } }
            MouseArea { id: next; anchors.fill: parent; onClicked: Sys.nextOutput() }
        }
        Cell { col: 2; row: 2; tall: 2; Film { anchors.fill: parent; radius: 35 } TallSlider { anchors.fill: parent; radius: 35; symbol: "light_mode"; value: Sys.brightness; onMoved: v => Sys.setBrightness(Math.max(0.02, v)) } }
        Cell {
            col: 3; row: 2; tall: 2
            Film { anchors.fill: parent; radius: 35 }
            TallSlider {
                anchors.fill: parent; radius: 35
                value: Audio.sink?.audio?.muted ? 0 : Audio.value
                symbol: value === 0 ? "volume_off" : value < 0.5 ? "volume_down" : "volume_up"
                onMoved: v => { if (Audio.sink?.audio) { Audio.sink.audio.muted = false; Audio.sink.audio.volume = v; } }
            }
        }
        Cell { col: 0; row: 4; Toggle { anchors.fill: parent; symbol: toggled ? "flashlight_on" : "flashlight_off"; tone: "#0a84ff"; toggled: Sys.torch; onSwitched: Sys.toggleTorch() } }
        Cell { col: 1; row: 4; Toggle { anchors.fill: parent; symbol: "screenshot_region"; onSwitched: { Ui.close(); Quickshell.execDetached(["phone-screenshot"]); } } }
        Cell { col: 2; row: 4; Toggle { anchors.fill: parent; symbol: "keyboard"; onSwitched: { Ui.close(); keys.start(); } } }
        Cell { col: 3; row: 4; Toggle { anchors.fill: parent; symbol: "calculate"; onSwitched: Ui.launch(DesktopEntries.byId("org.gnome.Calculator")) } }
        // Tap: record or stop. Hold: which sound.
        Cell { col: 0; row: 5; Toggle { anchors.fill: parent; symbol: "screen_record"; tone: "#ff3b30"; toggled: Rec.on; word: Rec.left > 0 ? Rec.clock : ""; holds: true; onSwitched: Rec.toggle(); onHeld: Ui.page = "record" } }
        // The desktop on a laptop. Hold: how sharp.
        Cell { col: 1; row: 5; Toggle { anchors.fill: parent; symbol: "desktop_windows"; tone: "#0a84ff"; toggled: Desk.on || Desk.starting; opacity: toggled || Desk.laptop ? 1 : 0.55; holds: true; onSwitched: { Desk.toggle(); if (Desk.starting) Ui.close(); } onHeld: Ui.page = "desk" } }
        // Mobile data. Hold: the page in Settings.
        Cell { col: 2; row: 5; Toggle { anchors.fill: parent; symbol: "swap_vert"; tone: "#34c759"; toggled: Mobile.dataOn; opacity: Mobile.sim ? 1 : 0.55; holds: true; onSwitched: Mobile.sim ? Mobile.switchData() : Ui.settings("mobile"); onHeld: Ui.settings("mobile") } }
        Cell { col: 3; row: 5; Toggle { anchors.fill: parent; symbol: toggled ? "screen_lock_rotation" : "screen_rotation"; tone: "#ff3b30"; toggled: Config.options.phone.rotationLock; onSwitched: Config.options.phone.rotationLock = !toggled } }
    }

    // Wi-Fi, Bluetooth and power open as a sheet of glass out of the control center.
    Glass {
        id: sheet
        property real k: Ui.page !== "" ? 1 : 0
        property string shownPage
        readonly property string now: Ui.page
        onNowChanged: if (now) shownPage = now
        Behavior on k { Glide { duration: 380 } }
        visible: k > 0
        opacity: Math.min(1, k * 1.4) * root.p
        scale: 0.86 + 0.14 * k
        transformOrigin: shownPage === "power" ? Item.TopRight : Item.TopLeft
        x: 14; width: parent.width - 28
        anchors { top: parent.top; topMargin: 44 }
        height: Math.min(parent.height - (root.flat ? 72 : 100), shownPage === "power" ? 250 : shownPage === "record" ? 246 : shownPage === "desk" ? 358 : 620)
        radius: 36; solid: 0.62; dark: shownPage === "power" || Appearance.m3colors.darkmode
        MouseArea { anchors.fill: parent }
        IconButton { id: back; x: 12; y: 12; symbol: "chevron_left"; onClicked: Ui.page = "" }
        StyledText { anchors { horizontalCenter: parent.horizontalCenter; verticalCenter: back.verticalCenter } text: ({ wifi: "Wi-Fi", bluetooth: "Bluetooth", power: "Power", record: "Screen Recording", desk: "Desktop" })[sheet.shownPage] ?? ""; color: sheet.ink; font { pixelSize: Appearance.font.pixelSize.large; weight: Font.DemiBold } }
        PowerButtons { visible: sheet.shownPage === "power"; anchors { left: parent.left; right: parent.right; margins: 16; top: back.bottom; topMargin: 20 } }
        Column {
            visible: sheet.shownPage === "record"
            anchors { left: parent.left; right: parent.right; margins: 20; top: back.bottom; topMargin: 12 }
            spacing: 14
            Choice { title: "Sound"; path: "phone.recordSound"; options: [{ text: "None", value: "none" }, { text: "Apps", value: "app" }, { text: "Microphone", value: "mic" }] }
            GelButton { width: parent.width; height: 46; colBackground: "#ff3b30"; onClicked: { Ui.page = ""; Rec.toggle(); } StyledText { anchors.centerIn: parent; text: Rec.busy ? "Stop Recording" : "Start Recording"; color: "white"; font.weight: Font.DemiBold } }
        }
        Column {
            visible: sheet.shownPage === "desk"
            anchors { left: parent.left; right: parent.right; margins: 20; top: back.bottom; topMargin: 12 }
            spacing: 14
            Choice { title: "Picture"; path: "phone.deskSize"; options: [{ text: "Smooth (720p)", value: "1280x720" }, { text: "Sharp (1080p)", value: "1920x1080" }] }
            Choice { title: "Refresh Rate"; path: "phone.deskHz"; options: [{ text: "60 Hz", value: 60 }, { text: "90 Hz", value: 90 }] }
            Choice { title: "Sound"; path: "phone.deskSound"; options: [{ text: "Laptop", value: true }, { text: "Phone", value: false }] }
            GelButton { width: parent.width; height: 46; colBackground: Desk.on ? "#ff3b30" : "#0a84ff"; onClicked: { Desk.toggle(); Ui.close(); } StyledText { anchors.centerIn: parent; text: Desk.on ? "Stop Desktop" : Desk.laptop ? "Start on " + Desk.laptop : "No laptop connected"; color: "white"; font.weight: Font.DemiBold } }
        }
        BluetoothPage { visible: sheet.shownPage === "bluetooth" && Ui.page !== ""; anchors { fill: parent; margins: 12; topMargin: 68 } }
        WifiPage { visible: sheet.shownPage === "wifi" && Ui.page !== ""; anchors { fill: parent; margins: 12; topMargin: 68 } }
    }
}
