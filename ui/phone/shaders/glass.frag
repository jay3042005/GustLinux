#version 440
// A pane of glass over the wallpaper: a soft picture of what is behind it, bent at the rim, a thin
// dark edge and light on the upper and lower rim. Compiled twice: PLAIN has no wallpaper to look at.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float radius;
    float shine;
    float clear;    // 1: the sharp wallpaper, 0: the soft one
    vec2 size;
    vec2 at;        // where the pane lies on the wallpaper
    vec2 area;      // size of the wallpaper
    vec4 tint;      // premultiplied
    vec2 finger;    // light under a finger
    float glow;
};
#ifndef PLAIN
layout(binding = 1) uniform sampler2D soft;
layout(binding = 2) uniform sampler2D sharp;
#endif
void main() {
    vec2 p = qt_TexCoord0 * size, c = p - size * 0.5, q = abs(c) - size * 0.5 + radius;
    float e = radius - length(max(q, 0.0)) - min(max(q.x, q.y), 0.0);   // way to the rim
    vec2 n = (q.x > 0.0 && q.y > 0.0 ? normalize(q) : q.x > q.y ? vec2(1.0, 0.0) : vec2(0.0, 1.0)) * sign(c);
    vec4 g = tint;
#ifndef PLAIN
    float bend = 1.0 - clamp(e / 15.0, 0.0, 1.0);
    vec2 uv = (at + p - n * bend * bend * 20.0) / area;
    vec3 b = mix(texture(soft, uv).rgb, texture(sharp, uv).rgb, clear);
    b = clamp(mix(vec3(dot(b, vec3(0.3, 0.59, 0.11))), b, 1.25), 0.0, 1.0);
    g = vec4(b * (1.0 - tint.a) + tint.rgb, 1.0);
    g.rgb *= 1.0 - 0.22 * smoothstep(3.0, 0.5, e);
#endif
    vec2 f = p - finger;
    g += (1.0 - g) * 0.32 * glow * exp(-dot(f, f) / 1400.0);
    float light = smoothstep(1.5, 0.4, e) * (0.22 + 0.7 * pow(abs(n.y), 1.6)) + 0.10 * exp(-max(e, 0.0) / 5.0) * abs(n.y);
    g += (1.0 - g) * light * shine;
    fragColor = g * clamp(0.5 + e * 2.0, 0.0, 1.0) * qt_Opacity;
}
