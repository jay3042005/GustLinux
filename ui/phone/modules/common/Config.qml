pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// The options of end4-pC its parts read, with the same names, plus "phone" for ours.
Singleton {
    id: root
    readonly property string state: Quickshell.env("HOME") + "/.local/state/phone"
    readonly property alias options: store
    property bool ready: false

    FileView {
        path: root.state + "/config.json"
        blockLoading: true
        onAdapterUpdated: writeAdapter()
        onLoaded: root.ready = true
        onLoadFailed: root.ready = true
        JsonAdapter {
            id: store
            property JsonObject appearance: JsonObject {
                property bool dark: true
                property string uiBackground: "themed" // themed, oled
                property bool extraBackgroundTint: false
                property JsonObject fonts: JsonObject {
                    property string main: "Inter Variable"
                    property string numbers: "Inter Variable"
                    property string title: "Inter Variable"
                    property string iconNerd: "monospace"
                    property string monospace: "monospace"
                    property string reading: "Inter Variable"
                    property string expressive: "Inter Variable"
                }
                property JsonObject transparency: JsonObject {
                    property bool enable: false
                    property bool automatic: false
                    property real backgroundTransparency: 0.22
                    property real contentTransparency: 0.45
                }
                property JsonObject palette: JsonObject {
                    property string type: "scheme-tonal-spot"
                    property string accentColor: ""
                    property string namedScheme: "ios"
                    property string namedSchemePrimary: ""
                }
            }
            property JsonObject background: JsonObject {
                property string wallpaperPath: "/usr/share/backgrounds/phone/0-glass-blue.jpg"
                property string thumbnailPath: ""
                property JsonObject widgets: JsonObject {
                    property bool blurWidgets: false
                    property bool shadow: true
                    property JsonObject glass: JsonObject { property bool enable: false }
                }
            }
            property JsonObject bar: JsonObject { property int cornerStyle: 0; property bool verbose: true }
            property JsonObject audio: JsonObject { property JsonObject protection: JsonObject { property bool enable: false; property int maxAllowedIncrease: 10; property int maxAllowed: 100 } }
            property JsonObject sounds: JsonObject { property string theme: "freedesktop" }
            property JsonObject osd: JsonObject { property int timeout: 1400 }
            property JsonObject settings: JsonObject { property real animationSpeed: 1 }
            property JsonObject time: JsonObject {
                property string format: "h:mm AP"
                property string dateFormat: "dddd, dd/MM"
                property bool secondPrecision: false
            }
            property JsonObject phone: JsonObject {
                property real glass: 0.35 // 0 clear .. 1 tinted
                property string iconStyle: "color" // color, tinted, clear
                property bool cards: true
                property string homeGrid: "normal" // large, normal, compact
                property bool homeNames: true // below the apps on the home screen
                property bool fastLaunch: true // no waiting before an app starts or comes to the front
                property string appScale: "auto" // how large apps are drawn: auto, normal, compact, small
                property list<string> scaleOverrides: [] // apps with a size of their own
                property bool askPassword: true
                property int screenTimeout: 60 // seconds, 0 = never
                property bool rotationLock: false
                property bool standby: true
                property bool serverAwake: false // no standby above 20 %, for the home server
                property string recordSound: "app" // none, app, mic
                property string deskSize: "1280x720" // the desktop on a laptop
                property int deskHz: 60 // its screen's refresh rate: 60 or 90
                property list<string> deskDock: ["firefox-esr", "org.gnome.Nautilus", "org.gnome.Console", "org.gnome.TextEditor", "phone-gallery", "phone-messages", "phone-store", "phone-settings"]
                property bool deskSound: true // plays there
                property int refreshRate: 90 // read by hyprland.lua too
                property list<string> pinned: ["phone-messages", "phone-store", "phone-settings", "org.gnome.TextEditor", "phone-gallery", "htop"]
                property list<string> dock: ["org.gnome.Console", "firefox-esr", "org.gnome.Nautilus", "org.gnome.Calculator"]
            }
        }
    }
}
