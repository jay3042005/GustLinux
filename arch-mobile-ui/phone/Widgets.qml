import QtQuick
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets

// The widgets on the first page: clock, month, and three rings.
Item {
    id: root
    property var frost
    property real shift: 0          // the page moves over the wallpaper, the glass has to know
    readonly property date now: DateTime.clock.date
    readonly property real gap: 14
    readonly property real wide: width - 40
    readonly property real side: Math.min((wide - gap) / 2, (height - 2 * 22 - gap) * 0.54)
    component Pane: Glass { frost: root.frost; radius: 28; solid: 0.3; at: Qt.point(x + 20 + root.shift, y + 50) }
    component Name: StyledText { horizontalAlignment: Text.AlignHCenter; color: "white"; style: Text.Raised; styleColor: "#4c000000"; font { pixelSize: Appearance.font.pixelSize.smaller; weight: Font.Medium } }
    Item {
        x: 20; width: root.wide; height: parent.height
        Pane {
            id: one
            width: (root.wide - root.gap) / 2; height: root.side
            Rectangle {
                id: dial
                anchors.centerIn: parent
                width: Math.min(parent.width, parent.height) - 22; height: width; radius: width / 2
                color: Appearance.m3colors.darkmode ? "#1c1c1e" : "white"
                readonly property color ink: Appearance.m3colors.darkmode ? "white" : "black"
                Repeater {
                    model: 12
                    Item {
                        required property int index
                        anchors.fill: parent
                        rotation: index * 30
                        StyledText { anchors.horizontalCenter: parent.horizontalCenter; y: 5; rotation: -parent.rotation; text: parent.index || 12; color: dial.ink; font { pixelSize: dial.width * 0.105; weight: Font.DemiBold } }
                    }
                }
                component Hand: Item {
                    property real length
                    property real thick
                    anchors.fill: parent
                    Rectangle { anchors.horizontalCenter: parent.horizontalCenter; y: parent.height / 2 - parent.length; width: parent.thick; height: parent.length; radius: width / 2; color: dial.ink; antialiasing: true }
                }
                Hand { length: dial.width * 0.25; thick: 5; rotation: (root.now.getHours() % 12 + root.now.getMinutes() / 60) * 30 }
                Hand { length: dial.width * 0.38; thick: 4; rotation: root.now.getMinutes() * 6 }
                Rectangle { anchors.centerIn: parent; width: 8; height: 8; radius: 4; color: "#ff9f0a" }
            }
        }
        Name { anchors { top: one.bottom; topMargin: 4 } x: one.x; width: one.width; text: "Clock" }
        Pane {
            id: two
            x: one.width + root.gap; width: one.width; height: root.side
            Column {
                anchors { fill: parent; margins: 13; topMargin: 11 }
                spacing: 1
                StyledText { text: Qt.formatDate(root.now, "MMMM").toUpperCase(); color: "#ff453a"; font { pixelSize: 11; weight: Font.Bold } }
                Grid {
                    id: month
                    readonly property int first: new Date(root.now.getFullYear(), root.now.getMonth(), 1).getDay()
                    readonly property int days: new Date(root.now.getFullYear(), root.now.getMonth() + 1, 0).getDate()
                    readonly property real cell: parent.width / 7
                    readonly property real line: (two.height - 42) / (1 + Math.ceil((first + days) / 7))
                    columns: 7
                    Repeater { model: ["S", "M", "T", "W", "T", "F", "S"]; StyledText { required property string modelData; width: month.cell; height: month.line; horizontalAlignment: Text.AlignHCenter; text: modelData; color: two.ink; opacity: 0.55; font { pixelSize: 9; weight: Font.DemiBold } } }
                    Repeater {
                        model: month.first + month.days
                        Item {
                            required property int index
                            readonly property int day: index - month.first + 1
                            readonly property bool today: day === root.now.getDate()
                            width: month.cell; height: month.line
                            Rectangle { visible: parent.today; anchors.centerIn: parent; width: Math.min(18, month.line + 2); height: width; radius: width / 2; color: "#ff453a" }
                            StyledText { visible: parent.day > 0; anchors.centerIn: parent; text: parent.day; color: parent.today ? "white" : two.ink; font { pixelSize: 10; weight: parent.today ? Font.Bold : Font.Medium } }
                        }
                    }
                }
            }
        }
        Name { anchors { top: two.bottom; topMargin: 4 } x: two.x; width: two.width; text: "Calendar" }
        Pane {
            id: three
            y: root.side + 22 + root.gap
            width: root.wide; height: root.height - y - 22
            Row {
                anchors.centerIn: parent
                spacing: (root.wide - 3 * 88) / 4
                Repeater {
                    model: [[Sys.charging ? "bolt" : "smartphone", Sys.battery, "Battery", Sys.battery <= 20 && !Sys.charging ? "#ff453a" : "#34c759"], ["memory", Sys.memory, "Memory", "#0a84ff"], ["hard_drive", Sys.disk, "Storage", "#ff9f0a"]]
                    Column {
                        id: dot
                        required property var modelData
                        spacing: 4
                        Ring {
                            width: Math.min(88, three.height - 44); height: width; line: 7
                            anchors.horizontalCenter: parent.horizontalCenter
                            color: dot.modelData[3]; value: dot.modelData[1]
                            MaterialSymbol { anchors.centerIn: parent; text: dot.modelData[0]; iconSize: parent.width * 0.38; fill: 1; color: three.ink }
                        }
                        StyledText { anchors.horizontalCenter: parent.horizontalCenter; width: 88; horizontalAlignment: Text.AlignHCenter; text: dot.modelData[1] + "%"; color: three.ink; font { pixelSize: Appearance.font.pixelSize.small; weight: Font.DemiBold } }
                    }
                }
            }
        }
        Name { anchors { top: three.bottom; topMargin: 4 } width: three.width; text: "Battery, Memory, Storage" }
    }
}
