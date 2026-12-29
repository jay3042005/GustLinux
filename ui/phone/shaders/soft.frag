#version 440
// Enlarges a tiny picture without squares (cubic B-spline out of four samples): the frosted wallpaper.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf { mat4 qt_Matrix; float qt_Opacity; vec2 cells; };
layout(binding = 1) uniform sampler2D tiny;
void main() {
    vec2 p = qt_TexCoord0 * cells - 0.5, f = fract(p); p -= f;
    vec2 f2 = f * f, f3 = f2 * f;
    vec2 w0 = (1.0 - 3.0 * f + 3.0 * f2 - f3) / 6.0, w1 = (4.0 - 6.0 * f2 + 3.0 * f3) / 6.0, w3 = f3 / 6.0, w2 = 1.0 - w0 - w1 - w3;
    vec2 a = w0 + w1, b = w2 + w3, u = (p - 0.5 + w1 / a) / cells, v = (p + 1.5 + w3 / b) / cells;
    fragColor = vec4((texture(tiny, u).rgb * a.x + texture(tiny, vec2(v.x, u.y)).rgb * b.x) * a.y
                   + (texture(tiny, vec2(u.x, v.y)).rgb * a.x + texture(tiny, v).rgb * b.x) * b.y, 1.0) * qt_Opacity;
}
