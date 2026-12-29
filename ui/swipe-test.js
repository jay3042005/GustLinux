// bun ui/swipe-test.js: thumb-like swipes through ui/phone/swipe.js, the way GestureBar.qml uses it.
const src = await Bun.file(import.meta.dir + "/phone/swipe.js").text();
const S = new Function(src.replace(/^\.pragma.*$/m, "") + "; return { speed, resting, upward, end };")();
let seed = 7; const rnd = () => (seed = (seed * 16807) % 2147483647) / 2147483647, noise = n => (rnd() - 0.5) * 2 * n;
// path: t 0..1 => [dx, dy]; then hold ms; samples every 8 ms, with tremble and now and then a late one
function play(path, ms, hold = 0, after) {
    let track = [], top = 0, held = false, heldAt = 0, still = 0, tick = 0;
    const total = ms + hold + (after?.ms ?? 0);
    for (let t = 0; t <= total; t += rnd() < 0.05 ? 24 : 8) {
        let p = path(Math.min(1, t / ms));
        if (after && t > ms + hold) { const q = after.path((t - ms - hold) / after.ms); p = [p[0] + q[0], p[1] + q[1]]; }
        const x = p[0] + noise(1), y = p[1] + noise(1);
        track = [...track.filter(s => t - s[0] < 300), [t, x, y]]; top = Math.min(top, y);
        if (t - tick >= 16) { tick = t; still = S.resting(track, t) ? still + 1 : 0;
            if (y > -70 || (held && y < heldAt - 60)) held = false; else if (still >= 3) { held = true; heldAt = y; } }
    }
    return S.end(track, total + 8, top, held);
}
const out = p => 1 - (1 - p) ** 2.2, both = p => p * p * (3 - 2 * p);  // slows down before lifting; slow at both ends
const line = (x, y, e = out) => p => [x * e(p), y * e(p)], arc = (x, y) => p => [x * out(p) ** 2, y * out(p)], arc2 = (x, y) => p => [x * out(p), y * out(p) ** 1.6];
const cases = [
    ["short flick", "home", () => play(line(8, -45, p => p), 60)], ["normal swipe", "home", () => play(line(20, -220), 260)],
    ["lazy swipe", "home", () => play(line(15, -260, both), 550)], ["very slow pull", "home", () => play(line(10, -300, p => p), 1200)],
    ["right thumb arc", "home", () => play(arc(-110, -190), 280)], ["left thumb arc", "home", () => play(arc(110, -190), 280)],
    ["starts sideways", "home", () => play(arc2(90, -150), 250)], ["rolls back on lifting", "home", () => play(line(20, -200), 240, 0, { ms: 30, path: p => [0, 8 * p] })],
    ["pull and hold", "recents", () => play(line(10, -220), 300, 300)], ["hold low", "recents", () => play(line(-30, -110), 250, 300)],
    ["hold, then flick on", "home", () => play(line(10, -180), 250, 300, { ms: 90, path: p => [0, -160 * p] })],
    ["changed my mind", "back", () => play(line(10, -200), 250, 60, { ms: 220, path: p => [0, 170 * p] })], ["a touch", "back", () => play(line(3, -6), 90)], ["tiny slow pull", "back", () => play(line(4, -28), 300)],
    ["next app", "left", () => play(line(-130, -8), 200)], ["next app, arc up", "left", () => play(arc(-140, -40), 220)], ["last app, short flick", "right", () => play(line(40, -4, p => p), 60)], ["last app, arc", "right", () => play(arc2(150, -45), 240)],
];
let bad = 0;
for (const [name, want, run] of cases) {
    const got = {}; for (let i = 0; i < 200; i++) { const r = run(); got[r] = (got[r] ?? 0) + 1; }
    const ok = got[want] === 200; bad += !ok; console.log(ok ? "ok  " : "BAD ", name.padEnd(24), want.padEnd(8), ok ? "" : JSON.stringify(got));
}
process.exit(bad ? 1 : 0);
