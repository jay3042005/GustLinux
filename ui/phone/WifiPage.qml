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
    property string failed: ""
    property bool counted: false
    function count(shown) { if (shown === counted) return; counted = shown; Sys.wifiPages += shown ? 1 : -1; }
    onVisibleChanged: { failed = ""; count(visible); }
    Component.onCompleted: count(visible)
    Component.onDestruction: count(false)

    StyledText {
        visible: !Sys.wifi
        width: parent.width - 32; x: 16; y: 24; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; color: Appearance.colors.colSubtext
        text: "Wi-Fi is not there yet. It starts about a minute after the phone. If it never comes, and Bluetooth and the SIM are missing too, the phone's factory data is empty. The installer's README says what to do."
    }
    ListView {
        anchors.fill: parent
        clip: true
        // Rows stay when the list changes, and only a clear difference in signal moves them.
        model: ScriptModel { values: (Sys.wifi?.networks.values ?? []).filter(n => n.name).sort((a, b) => (b.connected - a.connected) || (b.known - a.known) || (Math.round(b.signalStrength * 4) - Math.round(a.signalStrength * 4)) || a.name.localeCompare(b.name)) }
        delegate: Rectangle {
            id: row
            required property var modelData
            required property int index
            readonly property color ink: Appearance.m3colors.m3onSurface
            width: ListView.view.width
            height: 60
            topLeftRadius: index === 0 ? 24 : 0
            topRightRadius: topLeftRadius
            bottomLeftRadius: index === ListView.view.count - 1 ? 24 : 0
            bottomRightRadius: bottomLeftRadius
            color: Appearance.m3colors.m3surfaceContainerLow
            clip: true
            Connections {
                target: row.modelData
                function onConnectionFailed(reason) { if (Ui.wifiAsk !== "") return; root.failed = row.modelData.name; if (row.modelData.security !== WifiSecurityType.Open) Ui.wifiAsk = row.modelData.name; }
            }
            Rectangle { visible: row.index > 0; x: 52; width: parent.width - 52; height: 0.5; color: Appearance.colors.colOutlineVariant }
            MouseArea {
                width: parent.width; height: 60
                onClicked: {
                    const n = row.modelData;
                    root.failed = "";
                    if (n.connected) n.disconnect();
                    else if (n.known || n.security === WifiSecurityType.Open) n.connect();
                    else Ui.wifiAsk = n.name;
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
        }
    }
}
