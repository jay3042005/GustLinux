#version 440
// Two panes of glass that run together like drops while they are close: a card and its button.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float radius;
    float shine;
    float melt;     // how far they reach for each other
    vec2 size;
    vec2 finger;    // light under a finger
    vec4 one;       // x, y, width, height
    vec4 two;       // no width: not there
    vec4 tint;      // premultiplied
    float glow;
};
float pane(vec2 p, vec4 b) {
    float r = min(radius, min(b.z, b.w) * 0.5);
    vec2 q = abs(p - b.xy - b.zw * 0.5) - b.zw * 0.5 + r;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}
float field(vec2 p) {
    float a = pane(p, one);
    if (two.z < 1.0) return a;
    float b = pane(p, two), h = max(melt - abs(a - b), 0.0) / melt;
    return min(a, b) - h * h * melt * 0.25;
}
void main() {
    vec2 p = qt_TexCoord0 * size, s = vec2(0.5, 0.0);
    float e = -field(p);
    vec2 n = vec2(field(p + s.xy) - field(p - s.xy), field(p + s.yx) - field(p - s.yx));
    n /= max(length(n), 0.001);
    vec4 g = tint;
    vec2 f = p - finger;
    g += (1.0 - g) * 0.32 * glow * exp(-dot(f, f) / 1400.0);
    float light = smoothstep(1.5, 0.4, e) * (0.22 + 0.7 * pow(abs(n.y), 1.6)) + 0.10 * exp(-max(e, 0.0) / 5.0) * abs(n.y);
    g += (1.0 - g) * light * shine;
    fragColor = g * clamp(0.5 + e * 2.0, 0.0, 1.0) * qt_Opacity;
}
