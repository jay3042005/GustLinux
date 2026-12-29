import QtQuick
import qs
import qs.modules.common
import qs.modules.common.widgets

// One picture or video on black. Sideways: the next one. Two fingers or a double tap: closer.
// Down: back. A tap hides the buttons.
Rectangle {
    id: root
    color: "black"
    property bool bars: true
    property bool turned: false        // a wide one lying across the screen
    property bool info: false
    property bool sure: false
    readonly property var item: Media.item
    onItemChanged: { sure = false; info = false; }
    MouseArea { anchors.fill: parent }

    Item {
        id: stage
        anchors.centerIn: parent
        width: root.turned ? parent.height : parent.width
        height: root.turned ? parent.width : parent.height
        rotation: root.turned ? 90 : 0
        ListView {
            id: pages
            anchors.fill: parent
            orientation: ListView.Horizontal
            snapMode: ListView.SnapOneItem
            highlightRangeMode: ListView.StrictlyEnforceRange
            preferredHighlightBegin: 0; preferredHighlightEnd: width
            highlightMoveDuration: 0; highlightMoveVelocity: -1
            boundsBehavior: Flickable.DragOverBounds
            cacheBuffer: Math.max(0, width)
            interactive: !(currentItem?.busy ?? false)
            property bool set: false          // the list is being filled; its own moves do not count
            function fill() { set = true; model = Media.shown; currentIndex = Media.at; positionViewAtIndex(Media.at, ListView.Beginning); set = false; }
            Component.onCompleted: fill()
            onWidthChanged: Qt.callLater(() => positionViewAtIndex(Media.at, ListView.Beginning))
            onCurrentIndexChanged: if (!set && currentIndex >= 0) Media.at = currentIndex
            Connections { target: Media; function onShownChanged() { if (Media.at >= 0) pages.fill(); } }
            delegate: Page {
                required property var modelData
                required property int index
                width: pages.width; height: pages.height
                item: modelData
                current: index === Media.at
                bars: root.bars
                onTapped: root.bars = !root.bars
                onDismissed: Media.close()
            }
        }
    }

    component Button: IconButton { ink: "white"; colBackground: Qt.rgba(0.16, 0.16, 0.18, 0.8) }
    // Buttons
    Item {
        anchors.fill: parent
        opacity: root.bars ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 160 } }
        Rectangle { width: parent.width; height: 76; gradient: Gradient { GradientStop { position: 0; color: Qt.rgba(0, 0, 0, 0.6) } GradientStop { position: 1; color: "transparent" } } }
        Button { x: 12; y: 10; symbol: "arrow_back"; onClicked: Media.close() }
        Column {
            anchors { left: parent.left; leftMargin: 68; right: tools.left; rightMargin: 8 }
            y: 13
            StyledText { width: parent.width; elide: Text.ElideRight; text: root.item?.t ? Media.day(root.item.t) : ""; color: "white"; font { pixelSize: 16; weight: Font.DemiBold } }
            StyledText { width: parent.width; elide: Text.ElideMiddle; text: root.item ? (root.item.t ? Qt.locale().toString(new Date(root.item.t * 1000), Config.options.time.format) : "") : ""; color: "white"; opacity: 0.75; font.pixelSize: 12 }
        }
        Row {
            id: tools
            anchors { right: parent.right; rightMargin: 12 }
            y: 10; spacing: 8
            Button { symbol: "screen_rotation"; onClicked: root.turned = !root.turned }
            Button { symbol: "info"; onClicked: root.info = !root.info }
            Button { symbol: "delete"; onClicked: root.sure = true }
        }
    }

    // What it is
    Rectangle {
        visible: root.info
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 14; bottomMargin: 20 }
        height: about.height + 32; radius: 24; color: "#1c1c1e"
        MouseArea { anchors.fill: parent; onClicked: root.info = false }
        Column {
            id: about
            x: 18; y: 16; width: parent.width - 36; spacing: 6
            StyledText { width: parent.width; wrapMode: Text.WrapAnywhere; text: root.item ? Media.nameOf(root.item.p) : ""; color: "white"; font { pixelSize: 16; weight: Font.DemiBold } }
            StyledText { width: parent.width; wrapMode: Text.WrapAnywhere; text: root.item ? Media.folderOf(root.item) : ""; color: "white"; opacity: 0.7 }
            StyledText { text: root.item ? [pages.currentItem?.measure, root.item.s ? (root.item.s >= 1048576 ? (root.item.s / 1048576).toFixed(1) + " MB" : Math.ceil(root.item.s / 1024) + " KB") : ""].filter(x => x).join("  ·  ") : ""; color: "white"; opacity: 0.7 }
        }
    }

    // Delete?
    Rectangle {
        anchors.fill: parent
        visible: root.sure
        color: Qt.rgba(0, 0, 0, 0.5)
        MouseArea { anchors.fill: parent; onClicked: root.sure = false }
        Rectangle {
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 14; bottomMargin: 20 }
            height: 124; radius: 28; color: "#1c1c1e"
            MouseArea { anchors.fill: parent }
            StyledText { anchors.horizontalCenter: parent.horizontalCenter; y: 18; text: root.item?.v ? "Move this video to the trash?" : "Move this picture to the trash?"; color: "white"; font.weight: Font.DemiBold }
            Row {
                x: 14; y: 60; spacing: 8
                readonly property real part: (parent.width - 36) / 2
                GelButton { width: parent.part; height: 48; colBackground: "#3a3a3c"; onClicked: root.sure = false; Item { anchors.fill: parent; StyledText { anchors.centerIn: parent; text: "Keep"; color: "white"; font.weight: Font.DemiBold } } }
                GelButton { width: parent.part; height: 48; colBackground: "#ff3b30"; onClicked: { root.sure = false; Media.trash(); } Item { anchors.fill: parent; StyledText { anchors.centerIn: parent; text: "Delete"; color: "white"; font.weight: Font.DemiBold } } }
            }
        }
    }
    Rectangle {
        id: note
        visible: say.text !== ""
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 110 }
        width: say.width + 32; height: 40; radius: 20; color: "#3a3a3c"
        StyledText { id: say; anchors.centerIn: parent; text: ""; color: "white" }
        Timer { id: gone; interval: 3000; onTriggered: say.text = "" }
        Connections { target: Media; function onProblem(text) { say.text = text; gone.restart(); } }
    }
}
