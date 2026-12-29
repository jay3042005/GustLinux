import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Networking
import Quickshell.Widgets
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets

// Settings: a list, and pages that glide over it. A normal window, so it behaves like every other app.
FloatingWindow {
    id: win
    title: "Settings"
    visible: Ui.settingsOpen
    updatesEnabled: Ui.seen(title)
    onClosed: Ui.settingsOpen = false
    color: Appearance.m3colors.m3background
    readonly property string page: Ui.settingsPage
    readonly property var names: ({ wifi: "Wi-Fi", mobile: "Mobile Network", bluetooth: "Bluetooth", display: "Display & Brightness", sound: "Sound", desk: "Desktop", style: "Wallpaper & Glass", home: "Home Screen", lock: "Lock & Standby", battery: "Battery", time: "Date & Time", apps: "Apps", startup: "Startup Apps", about: "About" })
    readonly property var timeouts: [[30, "30 seconds"], [60, "1 minute"], [120, "2 minutes"], [300, "5 minutes"], [0, "Never"]].map(o => ({ value: o[0], text: o[1] }))
    property var info: ({})
    onVisibleChanged: if (!visible) Ui.settingsPage = ""
    // Battery and system values, only while their page is open.
    Process {
        id: read
        command: ["sh", "-c", `cd /sys/class/power_supply/mt6358-battery; echo "volt=$(cat voltage_now)"; echo "amp=$(cat current_now)"
            echo "kernel=$(uname -r)"; echo "packages=$(dpkg-query -f '.\\n' -W | wc -l)"
            echo "disk=$(df -h --output=used,size / | tail -1 | xargs | sed 's/ / of /')"; echo "ip=$(ip -4 -o addr show wlan0 | awk '{print $4}' | cut -d/ -f1)"
            echo "ram=$(awk '/MemTotal/{printf "%.1f GB", $2/1048576}' /proc/meminfo)"; echo "hypr=$(dpkg-query -W -f '\${Version}' hyprland)"`]
        stdout: StdioCollector { onStreamFinished: { const o = {}; for (const l of text.trim().split("\n")) o[l.slice(0, l.indexOf("="))] = l.slice(l.indexOf("=") + 1); win.info = o; } }
    }
    Timer { interval: 5000; repeat: true; triggeredOnStart: true; running: win.visible && Power.on && ["battery", "about"].includes(win.page); onTriggered: read.running = true }
    // The graphics chip counts its work only while it is asked to, so only on this page.
    property var gpu: null
    Process { id: readGpu; command: ["sudo", "-n", "/usr/local/bin/phone-gpu"]; stdout: StdioCollector { onStreamFinished: win.gpu = text ? Object.fromEntries(text.trim().split(" ").map(p => p.split("="))) : null } }
    Timer { interval: 3000; repeat: true; triggeredOnStart: true; running: win.visible && Power.on && win.page === "about"; onTriggered: readGpu.running = true }
    readonly property var look: Config.options.appearance
    readonly property string mode: look.dark ? "dark" : "light"
    // The page that is open, or was last: it still shows while it glides away.
    property string at: ""
    onPageChanged: { if (page) at = page; app = ""; }
    // The app shown on the page of apps, and the one it shows while gliding away.
    property string app: ""
    property string appAt: ""
    onAppChanged: if (app) appAt = app
    property var appInfo: ({})
    Process {
        id: sizes
        running: Ui.settingsOpen && win.page === "apps"
        command: ["phone-apps"]
        stdout: StdioCollector { onStreamFinished: { try { win.appInfo = JSON.parse(text); } catch (e) {} } }
    }

    Process {
        id: scan
        running: Ui.settingsOpen && win.page === "style"
        command: ["sh", "-c", "find /usr/share/backgrounds ~/Pictures ~/Downloads -maxdepth 2 -type f -not -path '*/Screenshots/*' \\( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' \\) | sort"]
        stdout: StdioCollector { onStreamFinished: papers.model = text.trim().split("\n") }
    }

    Loader {
        anchors.fill: parent
        // Built once in the background; doing it on opening takes too long.
        active: Ui.settingsOpen || prepared
        asynchronous: !Ui.settingsOpen
        property bool prepared: false
        Timer { interval: 4000; running: true; onTriggered: parent.prepared = true }
        sourceComponent: Item {
            id: face
            // The list
            Flickable {
                id: front
                width: parent.width; height: parent.height
                contentHeight: menu.height + 60
                Column {
                    id: menu
                    x: 14; y: 14; width: parent.width - 28
                    spacing: 18
                    readonly property string term: ask.text.trim().toLowerCase()
                    function fits(words) { return !term || words.toLowerCase().includes(term); }
                    StyledText { leftPadding: 6; text: "Settings"; font { family: Appearance.font.family.title; pixelSize: 32; weight: Font.Bold } color: Appearance.m3colors.m3onBackground }
                    Rectangle {
                        width: parent.width; height: 42; radius: 21
                        color: Appearance.m3colors.m3surfaceContainerHigh
                        MaterialSymbol { x: 13; anchors.verticalCenter: parent.verticalCenter; text: "search"; iconSize: 20; color: Appearance.colors.colSubtext }
                        TextInput {
                            id: ask
                            anchors { fill: parent; leftMargin: 40; rightMargin: 40 }
                            verticalAlignment: Text.AlignVCenter
                            color: Appearance.m3colors.m3onSurface; selectionColor: Appearance.colors.colPrimary
                            font { family: Appearance.font.family.main; pixelSize: Appearance.font.pixelSize.normal }
                            inputMethodHints: Qt.ImhNoPredictiveText
                            clip: true
                            TapHandler { gesturePolicy: TapHandler.DragThreshold; onTapped: Ui.keyboard("show") }
                            onActiveFocusChanged: if (activeFocus) Ui.keyboard("show")
                            onAccepted: { focus = false; Ui.keyboard("hide"); }
                            StyledText { anchors.verticalCenter: parent.verticalCenter; visible: !ask.text; text: "Search"; color: Appearance.colors.colSubtext; font.pixelSize: Appearance.font.pixelSize.normal }
                        }
                        IconButton { visible: ask.text !== ""; size: 34; anchors { right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter } symbol: "cancel"; ink: Appearance.colors.colSubtext; colBackground: "transparent"; onClicked: ask.text = "" }
                    }
                    Connections { target: win; function onPageChanged() { ask.focus = false; if (win.page) Ui.keyboard("hide"); } }
                    Section {
                        visible: menu.fits("poco c65 about phone model graphics gpu memory storage kernel")
                        Item {
                            width: parent.width; height: 80
                            Tile { id: face2; anchors.verticalCenter: parent.verticalCenter; size: 56; icon: "phone-server" }
                            Column {
                                anchors { left: face2.right; leftMargin: 14; right: parent.right; rightMargin: 20; verticalCenter: parent.verticalCenter }
                                StyledText { text: "POCO C65"; color: Appearance.m3colors.m3onSurface; font { pixelSize: 20; weight: Font.DemiBold } }
                                StyledText { width: parent.width; elide: Text.ElideRight; text: "Debian 13, storage, system"; color: Appearance.colors.colSubtext; font.pixelSize: Appearance.font.pixelSize.smallie }
                            }
                            MaterialSymbol { anchors { right: parent.right; rightMargin: -6; verticalCenter: parent.verticalCenter } text: "chevron_right"; iconSize: 22; color: Appearance.colors.colSubtext; opacity: 0.7 }
                            MouseArea { anchors.fill: parent; onClicked: Ui.settingsPage = "about" }
                        }
                    }
                    Section {
                        visible: menu.fits("wi-fi wlan network internet mobile sim signal data 4g lte cellular bluetooth headphones speaker home server homelinux homedroid adguard")
                        NavRow { visible: menu.fits("wi-fi wlan network internet"); page: "wifi"; symbol: "wifi"; tone: "#0a84ff"; name: "Wi-Fi"; status: !Networking.wifiEnabled ? "Off" : Sys.network?.name ?? "Not connected" }
                        NavRow { visible: menu.fits("mobile network internet sim signal data 4g lte cellular"); page: "mobile"; symbol: "signal_cellular_alt"; tone: "#34c759"; name: "Mobile Network"; status: Mobile.words }
                        NavRow { visible: menu.fits("bluetooth headphones speaker"); page: "bluetooth"; symbol: "bluetooth"; tone: "#0a84ff"; name: "Bluetooth"; status: !BluetoothStatus.enabled ? "Off" : BluetoothStatus.firstActiveDevice?.name ?? "On" }
                    }
                    Section {
                        visible: menu.fits("wallpaper glass style colour color accent icons picture home screen widgets icons grid layout size columns app names labels animation display brightness dark mode refresh rate hz sound volume desktop laptop screen resolution 720p 1080p hz refresh")
                        NavRow { visible: menu.fits("wallpaper glass style colour color accent icons picture"); page: "style"; symbol: "palette"; tone: "#32ade6"; name: "Wallpaper & Glass" }
                        NavRow { visible: menu.fits("home screen widgets icons grid layout size columns app names labels animation"); page: "home"; symbol: "apps"; tone: "#5e5ce6"; name: "Home Screen"; status: HomeGrid.columns + " x " + HomeGrid.rows }
                        NavRow { visible: menu.fits("display brightness dark mode refresh rate hz rotation rotate landscape"); page: "display"; symbol: "brightness_medium"; tone: "#0a84ff"; name: "Display"; status: Config.options.phone.refreshRate + " Hz" }
                        NavRow { visible: menu.fits("sound volume"); page: "sound"; symbol: "volume_up"; tone: "#ff375f"; name: "Sound"; status: Sys.outputName }
                        NavRow { visible: menu.fits("desktop laptop screen resolution 720p 1080p hz refresh"); page: "desk"; symbol: "desktop_windows"; tone: "#0a84ff"; name: "Desktop"; status: (Config.options.phone.deskSize === "1280x720" ? "720p" : "1080p") + ", " + Config.options.phone.deskHz + " Hz" }
                    }
                    Section {
                        visible: menu.fits("apps installed remove uninstall size storage fast launch speed app size scale fit startup apps autostart start with the phone background homedroid adguard ssh tor")
                        NavRow { visible: menu.fits("apps installed remove uninstall size storage fast launch speed app size scale fit"); page: "apps"; symbol: "grid_view"; tone: "#0a84ff"; name: "Apps"; status: Ui.apps.length }
                        NavRow { visible: menu.fits("startup apps autostart start with the phone background homedroid adguard ssh tor"); page: "startup"; symbol: "rocket_launch"; tone: "#ff9500"; name: "Startup Apps" }
                    }
                    Section {
                        visible: menu.fits("lock standby password screen off battery charging power date time clock")
                        NavRow { visible: menu.fits("lock standby password screen off"); page: "lock"; symbol: "lock"; tone: "#30b050"; name: "Lock & Standby" }
                        NavRow { visible: menu.fits("battery charging power"); page: "battery"; symbol: "battery_android_full"; tone: "#34c759"; name: "Battery"; status: Sys.battery + "%" }
                        NavRow { visible: menu.fits("date time clock"); page: "time"; symbol: "schedule"; tone: "#8e8e93"; name: "Date & Time"; status: DateTime.time }
                    }
                }
            }

            PageStack {
                open: win.page !== ""
                under: front
                onBack: Ui.settingsPage = ""
                page: Rectangle {
                    color: Appearance.m3colors.m3background
                    MouseArea { anchors.fill: parent } // nothing below takes the touch
                    Flickable {
                        id: flick
                        anchors { fill: parent; topMargin: 64 }
                        interactive: !["wifi", "bluetooth"].includes(win.at)
                        Connections { target: win; function onPageChanged() { if (win.page) flick.contentY = 0; } }
                        contentHeight: col.height + 50
                        Column {
                            id: col
                            x: 14; y: 4; width: parent.width - 28
                            spacing: 20

                            Section {
                                visible: win.at === "apps"
                                footer: "Fast Launch starts external apps during the animation. Automatic shrinks selected desktop apps on narrow screens. Choose a size for each app below."
                                Choice { title: "Fast Launch"; path: "phone.fastLaunch"; options: [{ text: "On", value: true }, { text: "Off", value: false }] }
                                Choice { title: "App Size"; path: "phone.appScale"; options: [{ text: "Automatic", value: "auto" }, { text: "Normal", value: "normal" }, { text: "Compact, 85%", value: "compact" }, { text: "Small, 70%", value: "small" }] }
                            }
                            Loader { width: parent.width; visible: active; active: win.at === "apps"; sourceComponent: AppsPage { info: win.appInfo; onPicked: id => win.app = id } }
                            Loader { width: parent.width; visible: active; active: win.at === "startup" && Ui.settingsOpen; sourceComponent: StartupPage { seen: win.updatesEnabled && win.page === "startup" } }

                            Section { visible: win.at === "wifi"; SwitchBox { text: "Wi-Fi"; checked: Networking.wifiEnabled; onToggled: Networking.wifiEnabled = !Networking.wifiEnabled } }
                            Section { visible: win.at === "bluetooth"; SwitchBox { text: "Bluetooth"; checked: BluetoothStatus.enabled; onToggled: BluetoothStatus.togglePower() } }

                            MobilePage { visible: win.at === "mobile" }

                            Section { visible: win.at === "display"; title: "Appearance"; Choice { path: "appearance.dark"; options: [{ text: "Light", value: false }, { text: "Dark", value: true }] } }
                            Section { visible: win.at === "display"; title: "Brightness"; LightSlider {} }
                            Section {
                                visible: win.at === "display"
                                footer: "90 Hz moves smoother, 60 Hz uses less battery. The screen blinks once when you switch."
                                Choice { title: "Refresh Rate"; path: "phone.refreshRate"; options: [{ text: "60 Hz", value: 60 }, { text: "90 Hz", value: 90 }] }
                                Choice { title: "Rotation"; path: "phone.rotationLock"; options: [{ text: "Automatic", value: false }, { text: "Locked", value: true }] }
                                Choice { title: "Auto-Lock"; path: "phone.screenTimeout"; options: win.timeouts }
                                Choice { title: "Screen Recording Sound"; path: "phone.recordSound"; options: [{ text: "None", value: "none" }, { text: "Apps", value: "app" }, { text: "Microphone", value: "mic" }] }
                            }

                            Section {
                                visible: win.at === "desk"
                                title: "Desktop on the Laptop"
                                footer: "720p is the smoothest; 1080p is sharper and sends about 55 frames a second. 90 Hz works at 720p only. The change is used the next time the desktop starts."
                                Choice { title: "Picture"; path: "phone.deskSize"; options: [{ text: "720p", value: "1280x720" }, { text: "1080p", value: "1920x1080" }] }
                                Choice { title: "Refresh Rate"; path: "phone.deskHz"; options: [{ text: "60 Hz", value: 60 }, { text: "90 Hz", value: 90 }] }
                                Choice { title: "Sound"; path: "phone.deskSound"; options: [{ text: "Laptop", value: true }, { text: "Phone", value: false }] }
                            }

                            Section { visible: win.at === "sound"; title: "Volume"; VolumeSlider {} }
                            Section {
                                visible: win.at === "sound"
                                title: "Play Sound On"
                                footer: Sys.bluetoothSound ? "The sound goes to " + Sys.outputName + ". Disconnect it to use these." : "Plugged-in headphones are not noticed yet, pick them here."
                                Choice { options: Object.keys(Sys.outputs).map(k => ({ text: Sys.outputs[k].name, value: k })); current: Sys.bluetoothSound ? "" : Sys.output; onPicked: v => Sys.setOutput(v) }
                            }

                            Section {
                                visible: win.at === "battery"
                                Item {
                                    width: parent.width; height: 116
                                    StyledText { y: 14; text: Sys.battery + "%"; color: Appearance.m3colors.m3onSurface; font { pixelSize: 40; weight: Font.Bold } }
                                    StyledText { anchors.right: parent.right; y: 34; text: Sys.charging ? "Charging" : !Sys.plugged ? "On battery" : Sys.battery > Sys.chargeLimit - 5 ? "Plugged in, limit " + Sys.chargeLimit + "%" : "Plugged in"; color: Appearance.colors.colSubtext }
                                    Rectangle { y: 78; width: parent.width; height: 20; radius: 8; color: Appearance.m3colors.m3surfaceContainerHighest; Rectangle { width: Math.max(16, parent.width * Sys.battery / 100); height: 20; radius: 8; color: Sys.battery <= 20 && !Sys.charging ? "#ff3b30" : "#34c759" } }
                                }
                            }
                            Section {
                                visible: win.at === "battery"
                                InfoRow { name: "Temperature"; value: Sys.batteryTemp.toFixed(1) + " °C" }
                                InfoRow { name: "Voltage"; value: win.info.volt ? (win.info.volt / 1e6).toFixed(2) + " V" : "" }
                                InfoRow { name: win.info.amp < 0 ? "Using" : "Charging with"; value: win.info.amp ? Math.round(Math.abs(win.info.amp) / 1000) + " mA" : "" }
                            }
                            Section {
                                visible: win.at === "battery"
                                footer: "The battery lasts more years when it is not kept full. At the limit the phone runs from the cable, and charging goes on 5% below it."
                                Choice { title: "Stop Charging at"; options: [{ text: "80%", value: 80 }, { text: "90%", value: 90 }, { text: "100%", value: 100 }]; current: Sys.chargeLimit; onPicked: v => Sys.limitCharge(v) }
                            }
                            Section { visible: win.at === "battery"; SwitchRow { text: "Standby with Screen Off"; icon: "bedtime"; tone: "#5e5ce6"; path: "phone.standby" } }

                            Section {
                                visible: win.at === "time"
                                footer: "The time is set from the internet."
                                Choice { title: "Time Format"; path: "time.format"; options: [{ text: "24 hours", value: "hh:mm" }, { text: "12 hours", value: "h:mm AP" }] }
                                InfoRow { name: "Date"; value: Qt.formatDate(DateTime.clock.date, "ddd, d MMMM yyyy") }
                                InfoRow { name: "Time Zone"; value: Qt.formatDateTime(DateTime.clock.date, "t") }
                            }

                            Section {
                                visible: win.at === "about"
                                InfoRow { name: "Name"; value: "POCO C65" }
                                InfoRow { name: "Model"; value: "gust, Helio G85" }
                                InfoRow { name: "Memory"; value: (win.info.ram ?? "") + ", " + Sys.memory + "% used" }
                                InfoRow { name: "Graphics"; value: "Mali-G52, Panfrost" }
                                InfoRow { name: "Graphics Load"; value: win.gpu ? `${win.gpu.load}%, ${win.gpu.mhz} MHz, ${win.gpu.temp} °C` : "" }
                                InfoRow { name: "Storage"; value: win.info.disk ?? "" }
                                InfoRow { name: "Screen"; value: "720 x 1600, " + Config.options.phone.refreshRate + " Hz" }
                            }
                            Section {
                                visible: win.at === "about"
                                footer: "Parts of this design come from end4-pC (GPL-3.0). The font is Inter (OFL)."
                                InfoRow { name: "System"; value: "Debian 13 (trixie)" }
                                InfoRow { name: "Kernel"; value: win.info.kernel ?? "" }
                                InfoRow { name: "Hyprland"; value: win.info.hypr ?? "" }
                                InfoRow { name: "Packages"; value: win.info.packages ?? "" }
                                InfoRow { name: "Address"; value: win.info.ip || "None" }
                                InfoRow { name: "On For"; value: Sys.uptime }
                            }

                            Section {
                                visible: win.at === "style"
                                title: "Wallpaper"
                                Item {
                                    width: parent.width; height: 222
                                    ListView {
                                        x: -16; y: 14; width: parent.width + 32; height: 194
                                        leftMargin: 16; rightMargin: 16
                                        orientation: ListView.Horizontal
                                        spacing: 10
                                        clip: true
                                        model: papers.model
                                        delegate: Item {
                                            id: paper
                                            required property string modelData
                                            readonly property bool picked: Config.options.background.wallpaperPath === modelData
                                            width: 88; height: 194
                                            ClippingRectangle {
                                                anchors.fill: parent; radius: 20; color: Appearance.m3colors.m3surfaceContainerHigh
                                                Image { anchors.fill: parent; source: "file://" + paper.modelData; sourceSize.width: 200; fillMode: Image.PreserveAspectCrop; asynchronous: true }
                                            }
                                            Rectangle { anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 10 } width: 24; height: 24; radius: 12; color: Appearance.colors.colPrimary; border { width: 1.5; color: "white" } scale: paper.picked ? 1 : 0; Behavior on scale { Spring {} } MaterialSymbol { anchors.centerIn: parent; text: "check"; iconSize: 16; fill: 1; color: "white" } }
                                            MouseArea { anchors.fill: parent; onClicked: Config.options.background.wallpaperPath = paper.modelData }
                                        }
                                    }
                                }
                            }
                            Section {
                                visible: win.at === "style"
                                title: "Liquid Glass"
                                footer: "Clear lets the wallpaper shine through. Tinted is easier to read."
                                Item {
                                    width: parent.width; height: 130
                                    ClippingRectangle {
                                        x: -8; y: 8; width: parent.width + 16; height: 114; radius: 18; color: "black"
                                        Frost { id: sample; anchors.fill: undefined; width: 360; height: 800 }
                                        Image { width: 360; height: 800; y: -330; source: "file://" + Config.options.background.wallpaperPath; sourceSize: Qt.size(360, 800); fillMode: Image.PreserveAspectCrop; asynchronous: true }
                                        Glass { frost: sample; at: Qt.point(x, y + 330); anchors.centerIn: parent; width: 210; height: 62; radius: 31; StyledText { anchors.centerIn: parent; text: "Liquid Glass"; color: parent.ink; font { pixelSize: Appearance.font.pixelSize.large; weight: Font.DemiBold } } }
                                    }
                                }
                                GlassSlider { low: "blur_off"; high: "blur_on"; value: Config.options.phone.glass; onMoved: v => Config.options.phone.glass = Math.round(v * 50) / 50 }
                            }
                            Section {
                                visible: win.at === "style"
                                title: "Accent Color"
                                Flow {
                                    width: parent.width; topPadding: 14; bottomPadding: 14
                                    spacing: (width - 5 * 44) / 4 - 0.1
                                    Repeater {
                                        model: Object.entries(Theme.schemes["ios"]?.[win.mode] ?? {})
                                        Rectangle {
                                            id: dot
                                            required property var modelData
                                            readonly property bool picked: (win.look.palette.namedSchemePrimary || "blue") === modelData[0]
                                            width: 44; height: 44; radius: 22; color: modelData[1]
                                            border { width: 0.5; color: Qt.rgba(1, 1, 1, 0.3) }
                                            Rectangle { anchors.centerIn: parent; width: 16; height: 16; radius: 8; color: "white"; scale: dot.picked ? 1 : 0; Behavior on scale { Spring {} } }
                                            MouseArea { anchors.fill: parent; onClicked: { win.look.palette.namedScheme = "ios"; win.look.palette.namedSchemePrimary = dot.modelData[0]; } }
                                        }
                                    }
                                }
                            }
                            Section { visible: win.at === "style"; title: "App Icons"; Choice { path: "phone.iconStyle"; options: [{ text: "Color", value: "color" }, { text: "Tinted", value: "tinted" }, { text: "Clear", value: "clear" }] } }

                            Section {
                                visible: win.at === "home"
                                title: "App Grid"
                                footer: HomeGrid.columns + " columns and " + HomeGrid.rows + " rows, up to " + HomeGrid.each + " apps on a page. The search always shows the names."
                                Choice { path: "phone.homeGrid"; options: [{ text: "Large", value: "large" }, { text: "Standard", value: "normal" }, { text: "Compact", value: "compact" }] }
                                SwitchRow { text: "App Names"; icon: "label"; tone: "#ff9500"; path: "phone.homeNames" }
                            }
                            Section {
                                visible: win.at === "home"
                                footer: "Hold an app on the home screen to move it, put it in the dock or remove it."
                                SwitchRow { text: "Widgets"; icon: "widgets"; tone: "#5e5ce6"; path: "phone.cards" }
                            }
                            Section { visible: win.at === "home"; title: "Animation"; Choice { path: "settings.animationSpeed"; options: [{ text: "Calm", value: 0.8 }, { text: "Normal", value: 1 }, { text: "Fast", value: 1.3 }] } }

                            Section {
                                visible: win.at === "lock"
                                footer: "Without the password, a swipe up opens the phone."
                                SwitchRow { text: "Ask for Password"; icon: "password"; tone: "#30b050"; path: "phone.askPassword" }
                                Choice { title: "Auto-Lock"; path: "phone.screenTimeout"; options: win.timeouts }
                            }
                            Section {
                                visible: win.at === "lock"
                                footer: "In standby Wi-Fi is off. The phone stays awake while it charges or plays sound."
                                SwitchRow { text: "Standby with Screen Off"; icon: "bedtime"; tone: "#5e5ce6"; path: "phone.standby" }
                            }
                        }
                    }
                    BluetoothPage { visible: win.at === "bluetooth"; seen: win.updatesEnabled; anchors { fill: parent; margins: 14; topMargin: 136 } }
                    WifiPage { visible: win.at === "wifi" && Networking.wifiEnabled; anchors { fill: parent; margins: 14; topMargin: 136 } }
                    // Lines fade out under the title.
                    Rectangle { width: parent.width; height: 78; gradient: Gradient { GradientStop { position: 0.7; color: Appearance.m3colors.m3background } GradientStop { position: 1; color: Qt.alpha(Appearance.m3colors.m3background, 0) } } }
                    IconButton { id: back; x: 12; y: 10; symbol: "chevron_left"; onClicked: Ui.settingsPage = "" }
                    StyledText { anchors { horizontalCenter: parent.horizontalCenter; verticalCenter: back.verticalCenter } text: win.names[win.at] ?? ""; color: Appearance.m3colors.m3onBackground; font { pixelSize: Appearance.font.pixelSize.large; weight: Font.DemiBold } }
                }
            }
            PageStack {
                open: win.app !== ""
                onBack: win.app = ""
                page: AppPage { appId: win.appAt; info: win.appInfo; onBack: win.app = "" }
            }
        }
    }
    QtObject { id: papers; property var model: [] }
}
