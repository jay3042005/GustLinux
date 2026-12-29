import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs

// The desktop on a laptop: wallpaper, bar, dock, apps, windows and a panel. A part of this program, so it is
// there as soon as phone-desk has made the screen DESK, and gone with it.
Scope {
    Variants {
        model: Work.screens
        Scope {
            id: desk
            required property var modelData
            Wall { screen: desk.modelData }
            Bar { screen: desk.modelData }
            Dock { screen: desk.modelData }
            Banner { screen: desk.modelData }
            Apps { screen: desk.modelData }
            Windows { screen: desk.modelData }
            Panel { screen: desk.modelData }
        }
    }
    // The keys are in hyprland.lua. Super alone comes as an event: a shortcut would also fire after Super+Q.
    Connections { target: Hyprland; function onRawEvent(e) { if (e.name === "custom" && e.data === "desk-apps") Work.toggle("apps"); } }
    component Key: GlobalShortcut { appid: "phone" }
    Key { name: "deskWindows"; onPressed: Work.toggle("windows") }
    Key { name: "deskPanel"; onPressed: Work.toggle("panel") }
    Key { name: "deskSettings"; onPressed: if (Desk.on) Work.settings("") }
    Key { name: "deskShot"; onPressed: if (Desk.on) Work.shot() }
}
