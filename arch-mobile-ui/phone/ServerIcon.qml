import QtQuick
import qs
import qs.modules.common
import qs.modules.common.widgets

// The picture of a server app; the ones without a picture get a symbol.
Item {
    id: root
    property var app
    property string symbol: ""
    property real size: 46
    width: size; height: size
    readonly property bool drawn: symbol === "" && pic.status === Image.Ready
    Rectangle { anchors.fill: parent; visible: root.drawn; radius: root.size * 0.28; color: Appearance.m3colors.darkmode ? "#2c2c2e" : "white"; border { width: 0.5; color: Appearance.colors.colOutlineVariant } }
    Image { id: pic; anchors.centerIn: parent; width: root.size * 0.7; height: width; sourceSize: Qt.size(128, 128); source: root.symbol || !root.app ? "" : "file://" + Server.icon(root.app.id); asynchronous: true; mipmap: true; visible: root.drawn }
    Badge { anchors.fill: parent; visible: !root.drawn && (root.symbol !== "" || pic.status === Image.Error); size: root.size; symbol: root.symbol || "deployed_code"; tone: "#12a5a5" }
}
