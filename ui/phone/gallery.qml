//@ pragma AppId phone-gallery
//@ pragma Env LANG=C.UTF-8
//@ pragma Env QT_QUICK_CONTROLS_STYLE=Basic
// The Gallery app. A program of its own, so that a broken picture or video cannot take the phone's
// interface down with it. Started by phone-gallery; GALLERY_FILE = show only this file and its folder.
import QtQuick
import Quickshell
import Quickshell.Io
import qs
import qs.modules.common
import qs.modules.common.widgets
import qs.gallery

ShellRoot {
    id: root
    // Not Theme.qml: that one also changes the system's colours.
    FileView {
        path: Config.state + "/colors.json"
        blockLoading: true
        onLoaded: {
            const dark = Config.options.appearance.dark, set = JSON.parse(text())[dark ? "dark" : "light"];
            for (const key in set) {
                const name = "m3" + key.replace(/_([a-z])/g, g => g[1].toUpperCase());
                if (name in Appearance.m3colors) Appearance.m3colors[name] = set[key];
            }
            Appearance.m3colors.darkmode = dark;
            for (const k of ["main", "numbers", "title"]) Appearance.font.variableAxes[k] = {};
        }
    }
    FloatingWindow {
        id: win
        title: "Gallery"
        color: Media.single ? "black" : Appearance.m3colors.m3background
        onClosed: Qt.quit()
        Component.onCompleted: Media.window = win

        Loader {
            anchors.fill: parent
            active: !Media.single
            sourceComponent: Item {
                id: lib
                property string tab: "photos"
                Item {
                    id: front
                    width: parent.width; height: parent.height
                    Days { anchors.fill: parent; visible: lib.tab === "photos"; title: "Photos"; items: Media.items; empty: "Photos, screenshots and downloads show up here" }
                    Days { anchors.fill: parent; visible: lib.tab === "videos"; title: "Videos"; items: Media.videos; empty: "Videos and screen recordings show up here" }
                    Albums { anchors.fill: parent; visible: lib.tab === "albums"; onPicked: folder => pages.folder = folder }
                }
                TabGlass {
                    tabs: [["photos", "photo_library", "Photos"], ["albums", "photo_album", "Albums"], ["videos", "movie", "Videos"]]
                    current: lib.tab
                    onPicked: id => { pages.folder = ""; lib.tab = id; }
                }
                PageStack {
                    id: pages
                    property string folder: ""
                    property string last: ""
                    onFolderChanged: if (folder) last = folder
                    z: 6
                    open: folder !== ""
                    ready: last !== ""
                    under: front
                    onBack: folder = ""
                    page: Rectangle {
                        color: Appearance.m3colors.m3background
                        Days { anchors.fill: parent; title: Media.nameOf(pages.last); items: Media.items.filter(i => Media.folderOf(i) === pages.last); empty: "Nothing in here any more"; back: true; onLeave: pages.folder = "" }
                    }
                }
            }
        }
        Loader {
            anchors.fill: parent
            active: Media.at >= 0
            sourceComponent: Viewer {}
        }
        StyledText { visible: Media.single && Media.missing; anchors.centerIn: parent; text: "This file cannot be opened"; color: "white" }
    }
}
