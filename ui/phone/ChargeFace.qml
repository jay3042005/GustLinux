import QtQuick
import QtQuick.Shapes
import qs
import qs.modules.common.widgets

// Over the lock screen when the cable woke it: black, and nothing but the charge. A finger or the power key
// goes on to the lock screen.
Rectangle {
    id: root
    color: "black"
    opacity: Power.covered ? 1 : 0
    visible: opacity > 0
    Behavior on opacity { enabled: Power.on; NumberAnimation { duration: 240 } }
    readonly property bool lit: Power.lit
    onLitChanged: if (lit) { leave.stop(); enter.restart(); } else { enter.stop(); leave.restart(); }
    MouseArea { anchors.fill: parent; enabled: root.lit; onPressed: Power.wake() }

    property real k: 0          // everything
    property real bolt: 0
    property real label: 0
    SequentialAnimation {
        id: enter
        ScriptAction { script: { root.k = root.bolt = root.label = 0; ring.glide = 0; ring.value = 0; } }
        PauseAnimation { duration: 200 } // the panel needs a moment
        ScriptAction { script: { ring.glide = 1200; ring.value = Qt.binding(() => Sys.battery); wave.restart(); } }
        ParallelAnimation {
            NumberAnimation { target: root; property: "k"; to: 1; duration: 420; easing.type: Easing.OutCubic }
            SequentialAnimation { PauseAnimation { duration: 120 } Spring { target: root; property: "bolt"; to: 1 } }
            SequentialAnimation { PauseAnimation { duration: 240 } NumberAnimation { target: root; property: "label"; to: 1; duration: 420; easing.type: Easing.OutCubic } }
        }
    }
    NumberAnimation { id: leave; target: root; property: "k"; to: 0; duration: 150 }

    Item {
        width: 220; height: 220
        anchors { horizontalCenter: parent.horizontalCenter; verticalCenter: parent.verticalCenter; verticalCenterOffset: -40 }
        opacity: root.k
        scale: 0.9 + 0.1 * root.k

        Shape {
            id: glow
            anchors.centerIn: parent
            width: 360; height: 360
            property real breath: 0
            opacity: 0.16 + 0.16 * breath
            SequentialAnimation on breath {
                running: root.lit && Charge.flows; loops: Animation.Infinite
                NumberAnimation { to: 1; duration: 900; easing.type: Easing.InOutSine }
                NumberAnimation { to: 0; duration: 900; easing.type: Easing.InOutSine }
            }
            ShapePath {
                strokeColor: "transparent"
                fillGradient: RadialGradient {
                    centerX: 180; centerY: 180; centerRadius: 180; focalX: 180; focalY: 180
                    GradientStop { position: 0.4; color: Charge.tone }
                    GradientStop { position: 1; color: Qt.alpha(Charge.tone, 0) }
                }
                PathAngleArc { centerX: 180; centerY: 180; radiusX: 180; radiusY: 180; startAngle: 0; sweepAngle: 360 }
            }
        }
        // A wave goes out from the ring when the power arrives.
        Rectangle {
            id: ripple
            property real at: 1
            anchors.centerIn: parent
            width: 220 + 120 * at; height: width; radius: width / 2
            color: "transparent"
            border { width: 2; color: Charge.tone }
            opacity: 0.55 * (1 - at)
            visible: Charge.flows && at < 1
            SequentialAnimation {
                id: wave
                loops: 2
                PauseAnimation { duration: 260 }
                NumberAnimation { target: ripple; property: "at"; from: 0; to: 1; duration: 1300; easing.type: Easing.OutCubic }
            }
        }
        Ring { id: ring; anchors.fill: parent; line: 11; value: 0; color: Charge.tone }
        MaterialSymbol { anchors.horizontalCenter: parent.horizontalCenter; y: 34; text: "bolt"; iconSize: 34; fill: 1; color: Charge.tone; scale: root.bolt }
        StyledText {
            anchors { horizontalCenter: parent.horizontalCenter; verticalCenter: parent.verticalCenter; verticalCenterOffset: 10 }
            text: Math.min(Math.round(ring.shown), Sys.battery) + "%"
            color: "white"
            font { pixelSize: 58; weight: Font.DemiBold; letterSpacing: -1.5; features: ({ "tnum": 1 }) }
        }
        StyledText {
            anchors { horizontalCenter: parent.horizontalCenter; top: parent.bottom; topMargin: 56 }
            text: Charge.word
            color: "white"
            opacity: 0.85 * root.label
            transform: Translate { y: 10 * (1 - root.label) }
            font { pixelSize: 19; weight: Font.Medium }
        }
    }
}
