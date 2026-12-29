#version 440
// A window picture on a card with round corners. The card changes its size on every frame,
// the picture does not, so no texture has to be made anew.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float radius;
    float begin;     // where the picture starts
    vec2 size;      // of the card
    vec2 area;      // of the picture on the card
    vec4 fill;
};
layout(binding = 1) uniform sampler2D picture;
void main() {
    vec2 p = qt_TexCoord0 * size;
    vec2 at = vec2(p.x, p.y - begin) / area;
    vec4 c = fill;
    if (at.y >= 0.0 && at.y <= 1.0) { vec4 t = texture(picture, at); c = t + fill * (1.0 - t.a); }
    vec2 q = abs(p - size * 0.5) - size * 0.5 + radius;
    float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
    fragColor = c * clamp(0.5 - d * 2.0, 0.0, 1.0) * qt_Opacity;
}
