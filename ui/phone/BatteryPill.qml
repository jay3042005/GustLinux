import QtQuick
import qs
import qs.modules.common
import qs.modules.common.widgets

// The battery in the status bar, with its number inside and a bolt behind it while the cable is in.
Item {
    id: root
    property color ink: "white"
    readonly property bool low: Sys.battery <= 20 && !Sys.charging
    readonly property bool strong: Sys.charging || low
    implicitWidth: Sys.plugged ? 35 : 28; implicitHeight: 13
    Rectangle { width: 25.500; height: 13; radius: 4.500; color: Qt.alpha(root.ink, 0.4) }
    Rectangle { width: Math.max(5, 25.500 * Sys.battery / 100); height: 13; radius: 4.500; color: Sys.charging ? "#34c759" : root.low ? "#ff3b30" : root.ink }
    MaterialSymbol { visible: Sys.plugged; x: 24.500; anchors.verticalCenter: parent.verticalCenter; text: "bolt"; iconSize: 14; fill: 1; color: Sys.charging ? "#34c759" : root.ink }
    Rectangle { visible: !Sys.plugged; x: 26.500; y: 4.500; width: 1.500; height: 4; radius: 1; color: Qt.alpha(root.ink, 0.5) }
    StyledText {
        x: 0; width: 25.500; height: 13
        horizontalAlignment: Text.AlignHCenter
        text: Sys.battery
        color: root.strong || (Sys.battery < 45 && root.ink.hslLightness > 0.5) ? "white" : root.ink.hslLightness > 0.5 ? "black" : Sys.battery < 45 ? "black" : "white"
        font { pixelSize: 10; weight: Font.Bold }
    }
}
