.pragma library
// What a finger on the line at the bottom means. Thumbs move in arcs, slow down before they lift, tremble
// and roll back a little, so nothing here asks for a straight or an even movement. Tests: ui/swipe-test.js
// track: [[ms, dx, dy], ...] since the touch, oldest first, in points (5.4 are 1 mm); up is negative.

// Speed over the last moment, points per ms.
function speed(track, now, ms) {
    const old = track.find(s => now - s[0] <= ms) ?? track[track.length - 1], end = track[track.length - 1], span = Math.max(16, now - old[0]);
    return { x: (end[1] - old[1]) / span, y: (end[2] - old[2]) / span };
}

// Hardly moved for 100 ms.
function resting(track, now) {
    if (now - track[0][0] < 100) return false;
    const end = track[track.length - 1];
    return track.every(s => now - s[0] > 100 || Math.hypot(s[1] - end[1], s[2] - end[2]) < 11);
}

// Up, also along the arc of a thumb. More sideways than this is changing the app.
function upward(dx, dy) { return -dy > Math.abs(dx) * 0.55; }

// The finger is gone. Counted is where it would have come to rest, so a short flick is as good as a long pull.
// top: the highest dy so far; held: it had stopped to see the other apps.
// Returns home, recents, back (stay in the app), left or right (the app beside it).
function end(track, now, top, held) {
    const [, dx, dy] = track[track.length - 1], v = speed(track, now, 80);
    const x = dx + v.x * 140, y = dy + v.y * 140;
    if (held && v.y > -0.5) return "recents";
    if (dy > -100 && Math.abs(x) > 45 && Math.abs(x) > Math.abs(y) * 1.8) return x < 0 ? "left" : "right";
    if (y > -45 || (v.y > 0.25 && dy > top * 0.65)) return "back";
    return "home";
}
