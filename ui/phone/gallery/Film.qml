import QtQuick
import QtMultimedia
import Quickshell.Wayland
import qs
import qs.modules.common
import qs.modules.common.widgets

// The video player.
Item {
    id: root
    property alias source: player.source
    property bool bars: true
    readonly property alias seeking: finger.pressed
    readonly property bool playing: player.playbackState === MediaPlayer.PlayingState
    property bool showing: false            // the first picture is there
    readonly property string measure: view.sourceRect.width > 0 ? view.sourceRect.width + " x " + view.sourceRect.height : ""

    MediaPlayer {
        id: player
        audioOutput: AudioOutput {}
        videoOutput: view
        onSourceChanged: play()
        onPositionChanged: if (player.position > 0) root.showing = true
    }
    VideoOutput { id: view; anchors.fill: parent; fillMode: VideoOutput.PreserveAspectFit }
    // The screen stays on while it plays.
    IdleInhibitor { window: Media.window; enabled: root.playing }
    StyledText { visible: player.error !== MediaPlayer.NoError; anchors.centerIn: parent; width: parent.width - 60; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; color: "white"; text: "This video cannot be played" }

    Item {
        id: controls
        anchors.fill: parent
        opacity: root.bars || !root.playing ? 1 : 0
        visible: opacity > 0 && player.error === MediaPlayer.NoError
        Behavior on opacity { NumberAnimation { duration: 160 } }
        IconButton {
            anchors.centerIn: parent
            size: 72; ink: "white"; colBackground: Qt.rgba(0.16, 0.16, 0.18, 0.7)
            symbol: root.playing ? "pause" : "play_arrow"
            onClicked: { if (root.playing) player.pause(); else { if (player.mediaStatus === MediaPlayer.EndOfMedia) player.position = 0; player.play(); } }
        }
        Item {
            id: bar
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 18; rightMargin: 18; bottomMargin: 18 }
            height: 48
            readonly property real k: finger.pressed ? finger.k : player.duration > 0 ? player.position / player.duration : 0
            StyledText { text: Media.clock((finger.pressed ? finger.k * player.duration : player.position) / 1000); color: "white"; font { pixelSize: 13; weight: Font.DemiBold } }
            StyledText { anchors.right: parent.right; text: Media.clock(player.duration / 1000); color: "white"; font { pixelSize: 13; weight: Font.DemiBold } }
            Rectangle { y: 30; width: parent.width; height: 5; radius: 3; color: Qt.rgba(1, 1, 1, 0.35) }
            Rectangle { y: 30; width: parent.width * bar.k; height: 5; radius: 3; color: "white" }
            Rectangle { x: (parent.width - width) * bar.k; y: 32.5 - height / 2; width: finger.pressed ? 24 : 16; height: width; radius: width / 2; color: "white"; Behavior on width { NumberAnimation { duration: 120 } } }
            MouseArea {
                id: finger
                property real k: 0
                property real sent: 0
                anchors { fill: parent; topMargin: 6; margins: -10 }
                preventStealing: true
                function to(x) { k = Math.max(0, Math.min(1, (x - 10) / bar.width)); }
                onPressed: e => { to(e.x); sent = 0; }
                // The picture follows the finger, a few times a second.
                onPositionChanged: e => { to(e.x); if (Date.now() - sent > 200) { sent = Date.now(); player.position = k * player.duration; } }
                onReleased: player.position = k * player.duration
            }
        }
    }
}
