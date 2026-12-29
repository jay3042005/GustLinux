import QtQuick
import Quickshell
import Quickshell.Wayland
import qs
import qs.modules.common
import qs.modules.common.widgets

PanelWindow {
    id: win
    anchors.bottom: true
    margins.bottom: 6
    implicitWidth: Math.max(shelf.width, 260) + 40
    implicitHeight: 210             // room for the name and the menu; the mouse goes through it
    exclusiveZone: shelf.height + 4
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "desk-dock"
    color: "transparent"
    mask: Region { item: shelf; Region { item: win.menuFor ? menu : null } }

    readonly property int tile: 44
    property var under: null        // the icon under the mouse
    property var menuFor: null
    readonly property string menuId: menuFor?.app ?? ""

    component Spot: Item {
        id: spot
        property string app
        property string name
        property bool running: false
        default property alias picture: box.data
        signal clicked()
        width: win.tile + 10; height: win.tile + 14
        Item {
            id: box
            x: 5; y: 5; width: win.tile; height: win.tile
            transformOrigin: Item.Bottom
            scale: mouse.pressed ? 0.92 : mouse.containsMouse ? 1.14 : 1
            Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
        }
        Rectangle { visible: spot.running; anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 2 } width: 5; height: 5; radius: 3; color: shelf.ink }
        MouseArea {
            id: mouse
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
            onContainsMouseChanged: if (containsMouse) win.under = spot; else if (win.under === spot) win.under = null
            onClicked: e => {
                const shown = win.menuFor === spot;
                win.menuFor = null;
                if (e.button === Qt.LeftButton || !spot.app) spot.clicked();
                else if (e.button === Qt.MiddleButton) menu.fresh(spot.app);
                else if (!shown) win.menuFor = spot;
            }
        }
        Component.onDestruction: { if (win.under === spot) win.under = null; if (win.menuFor === spot) win.menuFor = null; }
    }
    component App: Spot {
        id: one
        required property string modelData
        app: modelData
        name: Ui.byId.get(modelData)?.name ?? DesktopEntries.byId(modelData)?.name ?? modelData
        running: Work.windows.some(w => Work.idOf(w) === modelData)
        onClicked: Work.start(modelData)
        Tile { size: win.tile; icon: DesktopEntries.byId(one.modelData)?.icon ?? "application-x-executable" }
    }

    Glass {
        id: shelf
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom }
        width: row.width + 14; height: win.tile + 18
        radius: 20; solid: 0.38
        Row {
            id: row
            x: 7; y: 2
            Spot { name: "Apps"; onClicked: Work.toggle("apps"); Badge { size: win.tile; symbol: "apps"; tone: "#5e5ce6" } }
            Repeater { model: ScriptModel { values: Work.kept } App {} }
            Item { visible: Work.others.length > 0; width: 9; height: row.height; Rectangle { anchors.centerIn: parent; width: 1; height: 34; color: shelf.ink; opacity: 0.35 } }
            Repeater { model: ScriptModel { values: Work.others } App {} }
        }
    }
    function middle(spot) { return spot ? row.x + shelf.x + spot.x + spot.width / 2 : 0; }
    Glass {
        visible: win.under !== null && !win.menuFor
        x: win.middle(win.under) - width / 2
        anchors { bottom: shelf.top; bottomMargin: 10 }
        width: name.implicitWidth + 20; height: 26; radius: 9; solid: 0.8
        StyledText { id: name; anchors.centerIn: parent; text: win.under?.name ?? ""; color: parent.ink; font { pixelSize: 13; weight: Font.Medium } }
    }
    Glass {
        id: menu
        visible: win.menuFor !== null
        x: Math.max(0, Math.min(win.width - width, win.middle(win.menuFor) - width / 2))
        anchors { bottom: shelf.top; bottomMargin: 8 }
        width: 190; height: rows.height + 12; radius: 14; solid: 0.86
        readonly property var mine: Work.windows.filter(w => Work.idOf(w) === win.menuId)
        function fresh(id) { const a = Ui.byId.get(id); if (a) Work.another(a); }
        HoverHandler { id: hover }
        Timer { running: menu.visible && !hover.hovered && win.under !== win.menuFor; interval: 900; onTriggered: win.menuFor = null }
        Column {
            id: rows
            x: 6; y: 6; width: parent.width - 12
            component Line: Rectangle {
                id: line
                property string text
                signal picked()
                width: parent.width; height: 30; radius: 9
                color: over.containsMouse ? Appearance.colors.colPrimary : "transparent"
                StyledText { x: 10; anchors.verticalCenter: parent.verticalCenter; text: line.text; color: over.containsMouse ? Appearance.colors.colOnPrimary : menu.ink; font.pixelSize: 13 }
                MouseArea { id: over; anchors.fill: parent; hoverEnabled: true; onClicked: { line.picked(); win.menuFor = null; } }
            }
            Line { text: "New Window"; visible: Ui.byId.has(win.menuId); onPicked: menu.fresh(win.menuId) }
            Line { text: Work.kept.includes(win.menuId) ? "Remove from Dock" : "Keep in Dock"; visible: Ui.byId.has(win.menuId); onPicked: Work.keep(win.menuId) }
            Line { text: menu.mine.length > 1 ? "Close All Windows" : "Close"; visible: menu.mine.length > 0; onPicked: menu.mine.forEach(Work.close) }
        }
    }
}
