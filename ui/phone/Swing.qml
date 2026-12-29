import QtQuick
import qs.modules.common

// A spring that takes over the speed of the finger, so letting go never jumps.
FrameAnimation {
    id: root
    property real value: 0
    property real goal: 0
    property real v: 0            // per second
    property real time: 0.42
    property real damp: 0.85      // 1: no swinging over
    property real rest: 0.3       // this close counts as there
    signal arrived()
    running: false
    function hold(at) { stop(); v = 0; value = at; }
    function go(to, speed) { goal = to; if (speed !== undefined) v = speed; else if (!running) v = 0; start(); }
    onTriggered: {
        // A late frame slows it down a little instead of skipping a part.
        let left = Math.min(frameTime, 0.02) * Config.options.settings.animationSpeed;
        const w = 6.2832 / time;
        let x = value, u = v;
        while (left > 0) {
            const dt = Math.min(left, 0.004);
            left -= dt;
            u += (w * w * (goal - x) - 2 * damp * w * u) * dt;
            x += u * dt;
        }
        const there = Math.abs(x - goal) < rest && Math.abs(u) < rest * 20;
        v = there ? 0 : u; value = there ? goal : x;
        if (there) { stop(); arrived(); }
    }
}
