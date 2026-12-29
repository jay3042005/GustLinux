#version 440
// The notification center on its way down: a sheet of glass whose lower edge is a rim that bends the
// wallpaper, catches light and bulges where the finger pulls. Only the rim takes more than one look
// at a picture, the rest of the screen is as cheap as before.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float edge;     // where the sheet ends, without the bulge
    float bow;      // how far it bulges at the finger, down is positive
    float pull;     // x of the finger
    float sky;      // where the sheet lies on the screen
    float radius;
    float lift;     // 0: closed, no shadow
    float free;     // 0: all the way open or closed, no rim
    float dim;
    float lamp;     // more light while the finger holds it
    vec2 size;
    vec2 area;      // size of the wallpaper
};
layout(binding = 1) uniform sampler2D soft;
layout(binding = 2) uniform sampler2D sharp;
void main() {
    vec2 p = qt_TexCoord0 * size, at = p + vec2(0.0, sky);
    float d = (p.x - pull) / 90.0, hill = bow * exp(-d * d), slope = -2.0 * d / 90.0 * hill;
    // The sides lie outside of the screen, so only the lower edge and its corners show.
    vec2 q = vec2(abs(p.x - area.x * 0.5) - area.x * 0.5 - 16.0, p.y - edge - hill) + radius;
    float e = (radius - length(max(q, 0.0)) - min(max(q.x, q.y), 0.0)) / sqrt(1.0 + slope * slope);
    float up = edge + hill - p.y;   // the rim is only down there, not along the sides
    if (e > 40.0 || up > 90.0 || (free == 0.0 && up > 0.0)) { fragColor = vec4(texture(soft, at / area).rgb * (1.0 - dim), 1.0) * qt_Opacity; return; }
    vec2 n = q.x > 0.0 && q.y > 0.0 ? normalize(q) * vec2(sign(p.x - area.x * 0.5), 1.0) : vec2(0.0, 1.0);
    n = normalize(n - vec2(slope, 0.0));
    float low = smoothstep(90.0, 30.0, up) * free, k = (1.0 - clamp(e / 40.0, 0.0, 1.0)) * low, bend = k * k * k;
    vec2 to = n * bend * 58.0;
    // Red and blue break a little differently.
    vec3 b = vec3(texture(sharp, (at - to * 0.90) / area).r, texture(sharp, (at - to) / area).g, texture(sharp, (at - to * 1.10) / area).b);
    b = mix(texture(soft, (at - to) / area).rgb, b, smoothstep(0.0, 0.7, k));
    b = clamp(mix(vec3(dot(b, vec3(0.3, 0.59, 0.11))), b, 1.0 + 0.3 * k), 0.0, 1.0) * (1.0 - dim * (1.0 - 0.8 * k));
    b *= 1.0 - 0.30 * smoothstep(5.0, 1.0, e) * low;
    float near = exp(-d * d * 0.5) * lamp;
    float light = smoothstep(2.2, 0.8, e) * (0.50 + 0.45 * near)                      // the edge itself
        + 0.16 * exp(-max(e, 0.0) / 9.0) * (0.6 + near)                               // glow inside of it
        + 0.13 * smoothstep(6.0, 0.0, abs(e - 15.0)) * (0.4 + near);                  // its reflection
    b += (1.0 - b) * min(light, 1.0) * lift * low;
    float in_ = clamp(0.5 + e * 2.0, 0.0, 1.0);
    float shade = 0.30 * exp(min(e, 0.0) / 9.0) * lift * smoothstep(size.y, size.y - 12.0, p.y);
    fragColor = vec4(b * in_, in_ + (1.0 - in_) * shade) * qt_Opacity;
}
