import QtQuick
import qs
import qs.modules.common
import qs.modules.common.widgets

// One option of the config: options are [{ text, value }]. Up to three stand side by side,
// more of them unfold as a list with a check mark.
Column {
    id: root
    property string title
    property string path
    property var options: []
    property var current: path ? path.split(".").reduce((o, k) => o[k], Config.options) : undefined
    signal picked(var value)
    onPicked: v => { if (path) Ui.set(path, v); }
    readonly property bool few: options.length <= 3
    readonly property int at: options.findIndex(o => o.value === current)
    property bool open: false
    width: parent.width

    Item {
        width: parent.width; height: 48
        visible: root.title !== ""
        Hairline { visible: root.y > 0 }
        StyledText { anchors.verticalCenter: parent.verticalCenter; text: root.title; color: Appearance.m3colors.m3onSurface; font.pixelSize: Appearance.font.pixelSize.normal }
        Row {
            visible: !root.few
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            StyledText { text: root.options[root.at]?.text ?? ""; color: Appearance.colors.colSubtext; font.pixelSize: Appearance.font.pixelSize.normal }
            MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; text: "unfold_more"; iconSize: 18; color: Appearance.colors.colSubtext }
        }
        MouseArea { anchors.fill: parent; enabled: !root.few; onClicked: root.open = !root.open }
    }
    Item {
        visible: root.few
        width: parent.width; height: root.title === "" ? 60 : 50
        Rectangle {
            id: track
            y: root.title === "" ? 11 : 0
            width: parent.width; height: 38; radius: 19
            color: Appearance.m3colors.m3surfaceContainerHigh
            readonly property real cell: (width - 4) / Math.max(1, root.options.length)
            Lens {
                visible: root.at >= 0
                at: 2 + root.at * track.cell; span: track.cell; top0: 2; tall: 34
                color: Appearance.m3colors.darkmode ? "#636366" : "white"
                border { width: 0.5; color: Qt.rgba(0.5, 0.5, 0.5, 0.3) }
            }
            Row {
                x: 2; y: 2
                Repeater {
                    model: root.few ? root.options : []
                    Item {
                        required property var modelData
                        required property int index
                        width: track.cell; height: 34
                        StyledText { anchors.centerIn: parent; text: parent.modelData.text; color: Appearance.m3colors.m3onSurface; font { pixelSize: Appearance.font.pixelSize.small; weight: parent.index === root.at ? Font.DemiBold : Font.Medium } }
                        MouseArea { anchors.fill: parent; onClicked: root.picked(parent.modelData.value) }
                    }
                }
            }
        }
    }
    Item {
        visible: height > 0
        width: parent.width; height: root.open && !root.few ? list.height : 0
        clip: true
        Behavior on height { Glide { duration: 340 } }
        Column {
            id: list
            width: parent.width
            Repeater {
                model: root.few ? [] : root.options
                Item {
                    required property var modelData
                    required property int index
                    width: list.width; height: 44
                    Hairline { visible: true; inset: 28 }
                    MaterialSymbol { visible: parent.index === root.at; anchors.verticalCenter: parent.verticalCenter; text: "check"; iconSize: 20; color: Appearance.colors.colPrimary; fill: 1 }
                    StyledText { x: 28; anchors.verticalCenter: parent.verticalCenter; text: parent.modelData.text; color: Appearance.m3colors.m3onSurface }
                    MouseArea { anchors.fill: parent; onClicked: { root.picked(parent.modelData.value); root.open = false; } }
                }
            }
        }
    }
}
