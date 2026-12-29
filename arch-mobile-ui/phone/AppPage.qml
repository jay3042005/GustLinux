import QtQuick
import "appfit.js" as Fit
import Quickshell
import qs
import qs.modules.common
import qs.modules.common.widgets

// Settings > Apps > one app: open, close, size, remove.
Rectangle {
    id: root
    property string appId
    property var info: ({})
    signal back()
    readonly property var app: Ui.byId.get(appId) ?? null
    readonly property var about: info[appId] ?? ({})
    readonly property var windows: Ui.windows.filter(w => Ui.entry(w)?.id === appId)
    readonly property bool removing: !!about.key && Store.jobs[about.key] !== undefined
    property bool sure: false
    onAppIdChanged: sure = false
    // Removed: back to the list. The id goes a moment later, with the page.
    onAppChanged: if (!app && appId) back()
    color: Appearance.m3colors.m3background
    MouseArea { anchors.fill: parent } // nothing below takes the touch

    component Wide: GelButton {
        id: wide
        property string label
        property color ink: Appearance.colors.colPrimary
        width: parent.width; implicitHeight: 48; radius: 24
        Item { anchors.fill: parent; StyledText { anchors.centerIn: parent; text: wide.label; color: wide.ink; font.weight: Font.DemiBold } }
    }

    Flickable {
        anchors { fill: parent; topMargin: 64 }
        contentHeight: col.height + 50
        Column {
            id: col
            x: 14; y: 4; width: parent.width - 28
            spacing: 14
            Column {
                width: parent.width; spacing: 8; bottomPadding: 6
                Tile { anchors.horizontalCenter: parent.horizontalCenter; size: 76; icon: root.app?.icon ?? "" }
                StyledText { width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight; text: root.app?.name ?? ""; color: Appearance.m3colors.m3onBackground; font { family: Appearance.font.family.title; pixelSize: 22; weight: Font.DemiBold } }
            }
            Wide { label: "Open"; colBackground: Appearance.colors.colPrimary; ink: Appearance.colors.colOnPrimary; onClicked: Ui.launch(root.app) }
            // Settings itself is not closed from here.
            Wide { visible: root.windows.length > 0 && root.appId !== "phone-settings"; label: "Close App"; onClicked: { for (const w of root.windows) Ui.quit(w); } }
            Section {
                visible: Fit.supported(root.app) === true
                footer: "Close the app fully and reopen it. Scales Qt and selected Chromium apps, and text in GTK apps. Some apps ignore scaling."
                Choice {
                    title: "App Size"
                    current: Fit.choice(root.appId, Config.options.phone.scaleOverrides)
                    options: [{ text: "Use Default", value: "default" }, { text: "Normal", value: "normal" },
                              { text: "Compact, 85%", value: "compact" }, { text: "Small, 70%", value: "small" }]
                    onPicked: mode => Config.options.phone.scaleOverrides = Fit.change(root.appId, mode, Config.options.phone.scaleOverrides)
                }
            }
            Section {
                InfoRow { visible: !!root.about.version; name: "Version"; value: root.about.version ?? "" }
                InfoRow { visible: !!root.about.size; name: "App Size"; value: root.about.size ? Store.size(root.about.size) : "" }
                InfoRow { visible: !!root.about.data; name: "Its Data"; value: root.about.data ? Store.size(root.about.data) : "" }
                InfoRow { name: "From"; value: ({ store: "App Store", system: "Arch Linux", phone: "Made for this phone", own: "Added by hand" })[root.about.from] ?? "" }
                InfoRow { name: "Now"; value: root.windows.length ? "Open" : "Closed" }
            }
            Wide {
                visible: root.about.from === "store" && !!Store.installed[root.about.key]
                enabled: !root.removing
                label: root.removing ? "Removing…" : root.sure ? "Tap again: its data is deleted too" : "Remove App"
                colBackground: root.sure ? Appearance.colors.colErrorContainer : Appearance.m3colors.m3surfaceContainerHigh
                ink: root.sure ? Appearance.colors.colOnErrorContainer : Appearance.colors.colError
                onClicked: if (root.sure) { root.sure = false; Store.remove(root.about.key); } else root.sure = true
            }
            Note { visible: root.about.from !== undefined && root.about.from !== "store"; leftPadding: 16; rightPadding: 16; text: root.about.from === "own" ? "This app was added by hand, so it cannot be removed here." : "This app belongs to the system and cannot be removed here." }
        }
    }
    Rectangle { width: parent.width; height: 78; gradient: Gradient { GradientStop { position: 0.7; color: Appearance.m3colors.m3background } GradientStop { position: 1; color: Qt.alpha(Appearance.m3colors.m3background, 0) } } }
    IconButton { x: 12; y: 10; symbol: "chevron_left"; onClicked: root.back() }
}
