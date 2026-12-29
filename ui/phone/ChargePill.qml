import QtQuick
import qs
import qs.modules.common.widgets

// The charge while the phone is in use. It takes no touches.
Glass {
    id: root
    property real k: Charge.shown && Power.on ? 1 : 0
    Behavior on k { Glide {} }
    property real rise: 90          // it comes up from where the cable goes in
    visible: k > 0
    dark: true; solid: 0.94
    width: row.width + 36; height: 66; radius: 33
    opacity: Math.min(1, k * 1.6)
    scale: 0.9 + 0.1 * k
    transform: Translate { y: root.rise * (1 - root.k) }
    Row {
        id: row
        x: 12; anchors.verticalCenter: parent.verticalCenter
        spacing: 12
        Ring {
            width: 44; height: 44; line: 4; glide: 1000
            value: root.k > 0 ? Sys.battery : 0
            color: Charge.tone
            MaterialSymbol { anchors.centerIn: parent; text: "bolt"; iconSize: 24; fill: 1; color: Charge.tone }
        }
        Column {
            anchors.verticalCenter: parent.verticalCenter
            StyledText { text: Sys.battery + "%"; color: "white"; font { pixelSize: 19; weight: Font.Bold } }
            StyledText { text: Charge.word; color: "white"; opacity: 0.75; font { pixelSize: 14; weight: Font.Medium } }
        }
    }
}
