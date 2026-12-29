import QtQuick
import QtQuick.Layouts
import qs
import qs.modules.common
import qs.modules.common.widgets

// One app of the home server: what it is, open, restart, login, last messages, remove.
Rectangle {
    id: root
    property var app: null
    property string symbol: ""
    readonly property bool built: !!app && app.installed === undefined // part of Homedroid itself
    readonly property bool there: built || !!app?.installed
    readonly property bool busy: Server.job.running && Server.jobId === app?.id
    property bool showLogs: false
    property bool sure: false
    onAppChanged: if (app?.id !== shownId) { shownId = app?.id ?? ""; showLogs = false; sure = false; flick.contentY = 0; }
    property string shownId: ""
    color: Appearance.m3colors.m3background
    MouseArea { anchors.fill: parent } // nothing below takes the touch

    component Wide: GelButton {
        id: wide
        property string label
        property string symbol
        property color ink: Appearance.colors.colPrimary
        Layout.fillWidth: true
        implicitHeight: 46; radius: 23
        colBackground: Appearance.m3colors.m3surfaceContainerHigh
        Item { anchors.fill: parent; Row { anchors.centerIn: parent; spacing: 7; MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; text: wide.symbol; iconSize: 19; color: wide.ink } StyledText { anchors.verticalCenter: parent.verticalCenter; text: wide.label; color: wide.ink; font.weight: Font.DemiBold } } }
    }

    IconButton { id: back; x: 8; y: 12; size: 44; symbol: "chevron_left"; onClicked: Server.page = "" }
    Flickable {
        id: flick
        anchors { left: parent.left; right: parent.right; top: back.bottom; bottom: parent.bottom; topMargin: 8 }
        clip: true
        contentHeight: col.height + 96
        Column {
            id: col
            anchors { left: parent.left; right: parent.right; margins: 14 }
            spacing: 14
            Item {
                width: parent.width; height: 76
                ServerIcon { id: pic; size: 76; app: root.app; symbol: root.symbol }
                Column {
                    anchors { left: pic.right; leftMargin: 14; right: parent.right; verticalCenter: parent.verticalCenter }
                    StyledText { width: parent.width; wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight; text: root.app?.name ?? ""; color: Appearance.m3colors.m3onBackground; font { family: Appearance.font.family.title; pixelSize: 22; weight: Font.DemiBold } }
                    StyledText { width: parent.width; elide: Text.ElideRight; text: !root.app ? "" : root.busy || root.there ? Server.say(root.app) : root.app.size; color: Appearance.colors.colSubtext }
                }
            }
            RowLayout {
                visible: Server.up && !root.busy && !root.built && (!root.there || !!root.app?.enabled)
                width: parent.width; spacing: 8; uniformCellSizes: true
                Wide { visible: !root.there; label: "Get"; symbol: "download"; colBackground: Appearance.colors.colPrimary; ink: Appearance.colors.colOnPrimary; enabled: !Server.job.running; opacity: enabled ? 1 : 0.5; onClicked: Server.start("install", root.app) }
                Wide { visible: root.there && !root.built && !!root.app.openable && root.app.enabled; label: "Open"; symbol: "open_in_new"; colBackground: Appearance.colors.colPrimary; ink: Appearance.colors.colOnPrimary; onClicked: Server.open(root.app) }
                Wide { visible: root.there && !root.built && root.app.enabled; label: "Restart"; symbol: "restart_alt"; onClicked: Server.restart(root.app) }
            }
            Section {
                visible: root.busy
                Row {
                    width: parent.width; spacing: 14; topPadding: 14
                    Ring { id: ring; width: 36; height: 36; color: Appearance.colors.colPrimary; value: Server.job.percent }
                    Column {
                        width: parent.width - 50; anchors.verticalCenter: ring.verticalCenter
                        StyledText { width: parent.width; elide: Text.ElideRight; text: Server.job.title + (Server.job.percent >= 0 ? "  " + Server.job.percent + " %" : ""); color: Appearance.m3colors.m3onSurface; font.weight: Font.Medium }
                        StyledText { width: parent.width; elide: Text.ElideRight; text: Server.job.line; color: Appearance.colors.colSubtext; font.pixelSize: Appearance.font.pixelSize.smaller }
                    }
                }
                Note { text: "You can leave this page. Large apps take several minutes." }
            }
            Note { visible: Server.problem !== ""; text: Server.problem; color: Appearance.colors.colError }
            Section {
                visible: root.there && !root.busy && Server.up
                SwitchBox { text: "On"; icon: "power_settings_new"; tone: "#34c759"; checked: !!root.app && Server.isOn(root.app); onToggled: Server.turn(root.app, !Server.isOn(root.app)) }
                Note { visible: root.app?.id === "adguard"; text: "While this is off, devices that use this phone for DNS cannot open websites."; color: Appearance.colors.colError }
            }
            Section {
                Note { text: root.app?.description ?? ""; font.pixelSize: Appearance.font.pixelSize.smallie; color: Appearance.m3colors.m3onSurface }
                InfoRow { visible: (root.app?.port ?? 0) > 0; name: "Address"; value: Server.status.ip + ":" + (root.app?.port ?? "") }
                InfoRow { visible: !root.built; name: "Size"; value: root.app?.size ?? "" }
                InfoRow { visible: !!root.app?.storageLabel && root.there; name: root.app?.storageLabel ?? ""; value: root.app?.storageDir ?? "In the app" }
            }
            LoginBox { visible: root.there && Server.up && !!root.app?.login; app: root.app?.id ?? "" }
            Wide { visible: root.there && !root.built && !root.busy && Server.up; width: parent.width; label: root.showLogs ? "Read again" : "Last messages"; symbol: "notes"; onClicked: { root.showLogs = true; Server.readLogs(root.app); } }
            Repeater {
                model: root.showLogs ? root.app?.services ?? [] : []
                Section {
                    id: unit
                    required property string modelData
                    title: modelData
                    Text { width: parent.width; topPadding: 12; bottomPadding: 12; wrapMode: Text.WrapAnywhere; text: (Server.logs[unit.modelData] ?? []).join("\n") || "Nothing yet"; textFormat: Text.PlainText; color: Appearance.colors.colSubtext; font { family: Appearance.font.family.monospace; pixelSize: 10 } }
                }
            }
            Wide {
                visible: root.there && !root.built && !root.busy && Server.up && !Server.job.running
                width: parent.width
                label: root.sure ? "Tap again. Its data stays on the phone" : "Remove"; symbol: "delete"
                colBackground: root.sure ? Appearance.colors.colErrorContainer : Appearance.colors.colLayer1; ink: root.sure ? Appearance.colors.colOnErrorContainer : Appearance.colors.colError
                onClicked: if (root.sure) { root.sure = false; Server.start("remove", root.app); } else root.sure = true
            }
        }
    }
}
