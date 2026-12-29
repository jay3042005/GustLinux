import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import qs
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets

import Quickshell.Networking
Item {
    id: root
    property var asking: null
    property string failed: ""
    onVisibleChanged: { asking = null; failed = ""; if (Sys.wifi) Sys.wifi.scannerEnabled = visible; }

    Component.onDestruction: if (visible && Sys.wifi) Sys.wifi.scannerEnabled = false

    ListView {
        anchors.fill: parent
        clip: true
        model: (Sys.wifi?.networks.values ?? []).filter(n => n.name).slice().sort((a, b) => (b.connected - a.connected) || (b.known - a.known) || (b.signalStrength - a.signalStrength))
        delegate: Rectangle {
            id: row
            required property var modelData
            required property int index
            readonly property bool open: root.asking === modelData
            readonly property color ink: Appearance.m3colors.m3onSurface
            width: ListView.view.width
            height: open ? 122 : 60
            topLeftRadius: index === 0 ? 24 : 0
            topRightRadius: topLeftRadius
            bottomLeftRadius: index === ListView.view.count - 1 ? 24 : 0
            bottomRightRadius: bottomLeftRadius
            color: Appearance.m3colors.m3surfaceContainerLow
            Behavior on height { Glide { duration: 340 } }
            clip: true
            Connections {
                target: row.modelData
                function onConnectionFailed(reason) { root.failed = row.modelData.name; root.asking = row.modelData; }
            }
            Rectangle { visible: row.index > 0; x: 52; width: parent.width - 52; height: 0.5; color: Appearance.colors.colOutlineVariant }
            MouseArea {
                width: parent.width; height: 60
                onClicked: {
                    const n = row.modelData;
                    root.failed = "";
                    if (n.connected) n.disconnect();
                    else if (n.known || n.security === WifiSecurityType.Open) n.connect();
                    else root.asking = row.open ? null : n;
                }
            }
            MaterialSymbol { x: 16; y: 19; text: Sys.wifiIcon(row.modelData); iconSize: 22; fill: 1; color: row.ink }
            Column {
                x: 52; y: 11; width: parent.width - 90
                StyledText { width: parent.width; elide: Text.ElideRight; text: row.modelData.name; color: row.ink; font.weight: Font.Medium }
                StyledText {
                    readonly property bool bad: root.failed === row.modelData.name
                    width: parent.width; elide: Text.ElideRight; font.pixelSize: Appearance.font.pixelSize.smaller; color: bad ? Appearance.colors.colError : Appearance.colors.colSubtext
                    text: bad ? "Could not connect" : row.modelData.stateChanging ? "Working…" : row.modelData.connected ? "Connected, tap to disconnect" : row.modelData.known ? "Saved" : row.modelData.security === WifiSecurityType.Open ? "Open" : "Password needed"
                }
            }
            MaterialSymbol { anchors { right: parent.right; rightMargin: 16 } y: 21; visible: row.modelData.security !== WifiSecurityType.Open; text: row.modelData.connected ? "check" : "lock"; iconSize: 18; color: row.modelData.connected ? Appearance.colors.colPrimary : Appearance.colors.colSubtext }
            Rectangle {
                visible: row.open
                x: 12; y: 64; width: parent.width - 24; height: 46; radius: 23
                color: Appearance.m3colors.m3surfaceContainerHighest
                TextInput {
                    id: psk
                    anchors { fill: parent; leftMargin: 18; rightMargin: 92 }
                    verticalAlignment: Text.AlignVCenter
                    color: Appearance.m3colors.m3onSurface
                    font { family: Appearance.font.family.main; pixelSize: Appearance.font.pixelSize.normal }
                    echoMode: show.toggled ? TextInput.Normal : TextInput.Password
                    inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
                    clip: true
                    onVisibleChanged: if (visible) { forceActiveFocus(); Ui.keyboard("show"); }
                    onAccepted: if (text.length >= 8) { row.modelData.connectWithPsk(text); text = ""; root.asking = null; }
                }
                IconButton { id: show; size: 38; anchors { right: ok.left; rightMargin: 4; verticalCenter: parent.verticalCenter } symbol: toggled ? "visibility_off" : "visibility"; colBackground: "transparent"; onClicked: toggled = !toggled }
                IconButton { id: ok; size: 38; anchors { right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter } symbol: "check"; toggled: psk.text.length >= 8; onClicked: psk.accepted() }
            }
        }
    }
}
