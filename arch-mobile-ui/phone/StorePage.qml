import QtQuick
import Quickshell.Io
import qs
import qs.modules.common
import qs.modules.common.widgets

// One app: pictures, text, size.
Rectangle {
    id: root
    required property var app
    property var more: ({})
    property var net: null
    property bool all: false
    property bool sure: false
    color: Appearance.m3colors.m3background
    readonly property var job: Store.jobs[app.id]
    readonly property string runtime: (net?.metadata?.runtime ?? "").replace(/\/[^/]*\//, "/")
    onAppChanged: { all = false; sure = false; net = null; flick.contentY = 0; ask(); }
    Component.onCompleted: ask()
    function ask() {
        const x = new XMLHttpRequest(), id = app.id;
        x.onreadystatechange = () => { if (x.readyState === XMLHttpRequest.DONE && x.status === 200 && root.app.id === id) root.net = JSON.parse(x.responseText); };
        x.open("GET", "https://flathub.org/api/v2/summary/" + id); x.send();
    }
    FileView { path: Store.home + "/.cache/phone-store/d/" + root.app.id + ".json"; blockLoading: true; printErrors: false; onLoaded: root.more = JSON.parse(text()) }
    MouseArea { anchors.fill: parent }

    component Fact: Column {
        property string head
        property string text
        width: (root.width - 32) / 3
        spacing: 2
        StyledText { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: parent.head; color: Appearance.colors.colSubtext; font.pixelSize: 10 }
        StyledText { width: parent.width - 8; x: 4; elide: Text.ElideRight; horizontalAlignment: Text.AlignHCenter; text: parent.text; color: Appearance.colors.colOnLayer1; font { pixelSize: Appearance.font.pixelSize.smallie; weight: Font.DemiBold } }
    }

    Flickable {
        id: flick
        anchors { fill: parent; topMargin: 56 }
        clip: true
        contentHeight: col.height + 110
        Column {
            id: col
            x: 16; width: parent.width - 32
            spacing: 16
            Item {
                width: parent.width; height: 100
                Tile { id: pic; size: 96; icon: root.app.icon }
                StyledText { id: title; anchors { left: pic.right; leftMargin: 14; right: parent.right } text: root.app.name; elide: Text.ElideRight; color: Appearance.m3colors.m3onSurface; font { family: Appearance.font.family.title; pixelSize: 21; weight: Font.DemiBold } }
                StyledText { anchors { left: title.left; right: title.right; top: title.bottom } text: root.more.dev || root.app.sum; elide: Text.ElideRight; color: Appearance.colors.colSubtext; font.pixelSize: Appearance.font.pixelSize.smaller }
                GetButton { app: root.app; strong: true; anchors { left: title.left; bottom: pic.bottom } }
                StyledText { visible: (root.job ?? -1) >= 0; anchors { left: title.left; leftMargin: 80; bottom: pic.bottom; bottomMargin: 7 } text: root.job >= 100 ? "Almost done" : Math.round(root.job) + "%"; color: Appearance.colors.colSubtext; font.pixelSize: Appearance.font.pixelSize.smallie }
            }
            Rectangle {
                width: parent.width; height: 58
                radius: 22
                color: Appearance.colors.colLayer1
                Row {
                    anchors.verticalCenter: parent.verticalCenter
                    Fact { head: "SIZE"; text: root.net ? Store.size(root.net.download_size) : "…" }
                    Fact { head: "KIND"; text: Store.kind(root.app) }
                    Fact { head: "PHONE SCREEN"; text: root.app.fit ? "Fits" : "Not sure" }
                }
            }
            StyledText {
                visible: !root.app.fit
                width: parent.width; wrapMode: Text.Wrap; color: Appearance.colors.colSubtext; font.pixelSize: Appearance.font.pixelSize.smaller
                text: "Its makers do not say that it works on a small screen. Buttons may be tiny or cut off."
            }
            StyledText {
                visible: root.runtime !== "" && !Store.has(root.app) && !Store.runtimes.includes(root.runtime)
                width: parent.width; wrapMode: Text.Wrap; color: Appearance.colors.colSubtext; font.pixelSize: Appearance.font.pixelSize.smaller
                text: "Also needs shared parts your phone does not have yet, about " + Store.size(root.net?.metadata?.runtimeInstalledSize ?? 0) + " of storage. Other apps use the same parts, so this happens once."
            }
            ListView {
                visible: count > 0
                x: -16; width: root.width; height: 200
                orientation: ListView.Horizontal; spacing: 10
                leftMargin: 16; rightMargin: 16
                model: root.more.shots ?? []
                delegate: Rectangle {
                    required property var modelData
                    height: 200; width: Math.min(300, 200 * modelData.w / modelData.h)
                    radius: 18; color: Appearance.colors.colLayer1; clip: true
                    Image { anchors.fill: parent; source: modelData.src; fillMode: Image.PreserveAspectFit; asynchronous: true; opacity: status === Image.Ready ? 1 : 0; Behavior on opacity { NumberAnimation { duration: 200 } } }
                }
            }
            StyledText { width: parent.width; wrapMode: Text.Wrap; text: root.app.sum; color: Appearance.m3colors.m3onSurface; font { pixelSize: Appearance.font.pixelSize.normal; weight: Font.Medium } }
            StyledText {
                id: words
                width: parent.width; wrapMode: Text.Wrap; textFormat: Text.PlainText; text: root.more.desc ?? ""
                maximumLineCount: root.all ? 1000 : 6; elide: Text.ElideRight
                color: Appearance.colors.colOnLayer1; font.pixelSize: Appearance.font.pixelSize.smallie
                MouseArea { anchors.fill: parent; enabled: !root.all; onClicked: root.all = true }
            }
            StyledText { visible: words.truncated; text: "Show more"; color: Appearance.colors.colPrimary; font { pixelSize: Appearance.font.pixelSize.smallie; weight: Font.DemiBold } MouseArea { anchors { fill: parent; margins: -8 } onClicked: root.all = true } }
            StyledText {
                width: parent.width; wrapMode: Text.Wrap; color: Appearance.colors.colSubtext; font.pixelSize: Appearance.font.pixelSize.smaller
                text: [root.more.version ? "Version " + root.more.version : "", root.more.date ? Qt.formatDate(new Date(root.more.date * 1000), "d MMM yyyy") : "", root.more.license ?? "", "from Flathub"].filter(t => t).join("  •  ")
            }
            GelButton {
                visible: !!Store.installed[root.app.id] && root.job === undefined
                width: parent.width; implicitHeight: 48
                radius: 24
                colBackground: Appearance.colors.colLayer1
                onClicked: if (root.sure) { root.sure = false; Store.remove(root.app.id); } else root.sure = true
                Item { anchors.fill: parent; StyledText { anchors.centerIn: parent; text: root.sure ? "Tap again: removes the app and its data" : "Remove app"; color: Appearance.colors.colError; font.weight: Font.DemiBold } }
            }
        }
    }
    IconButton { x: 8; y: 8; symbol: "chevron_left"; onClicked: Store.page = "" }
}
