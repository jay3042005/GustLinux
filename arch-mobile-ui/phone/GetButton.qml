import QtQuick
import Quickshell
import qs
import qs.modules.common
import qs.modules.common.widgets

// Get, then a ring with a stop square, then Open.
Item {
    id: root
    required property var app
    property bool strong: false
    readonly property var job: Store.jobs[app?.id]
    readonly property bool there: !!app && Store.has(app)
    implicitWidth: 72; implicitHeight: 32
    GelButton {
        anchors.fill: parent
        visible: root.job === undefined
        radius: 16
        colBackground: root.strong ? Appearance.colors.colPrimary : Appearance.m3colors.m3surfaceContainerHigh
        onClicked: if (root.there) Ui.launch(DesktopEntries.byId(root.app.desk)); else Store.install(root.app)
        Item { anchors.fill: parent; StyledText { anchors.centerIn: parent; text: root.there ? "Open" : "Get"; color: root.strong ? Appearance.colors.colOnPrimary : Appearance.colors.colPrimary; font { pixelSize: Appearance.font.pixelSize.smallie; weight: Font.Bold } } }
    }
    Ring {
        visible: root.job !== undefined
        anchors.centerIn: parent
        width: 30; height: 30
        color: Appearance.colors.colPrimary
        value: root.job ?? -1
        Rectangle { anchors.centerIn: parent; width: 9; height: 9; radius: 2; color: Appearance.colors.colPrimary }
        MouseArea { anchors { fill: parent; margins: -7 } onClicked: Store.cancel(root.app.id) }
    }
}
