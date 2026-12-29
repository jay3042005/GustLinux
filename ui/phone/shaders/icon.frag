#version 440
// An app icon: a picture on a plate, cut to a superellipse, with light on the rim.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float size;
    float art;      // size of the picture on the plate, 0: none yet
    float mode;     // 0 colour, 1 tinted, 2 clear
    vec4 plate;
    vec4 tone;
};
layout(binding = 1) uniform sampler2D picture;
void main() {
    vec2 u = qt_TexCoord0 * 2.0 - 1.0, a = abs(u);
    float f = max(pow(pow(a.x, 5.0) + pow(a.y, 5.0), 0.2), 0.3);
    vec2 s = pow(a / f, vec2(4.0));
    float e = (1.0 - f) / max(length(s), 0.2) * size * 0.5;
    vec2 n = normalize(s * sign(u) + 0.0001);
    vec4 c = plate;
    vec2 at = art > 0.0 ? u / art * 0.5 + 0.5 : vec2(-1.0);
    if (at == clamp(at, 0.0, 1.0)) { vec4 t = texture(picture, at); c = t + plate * (1.0 - t.a); }
    float l = dot(c.rgb, vec3(0.3, 0.59, 0.11));
    if (mode > 1.5) c = vec4(vec3(0.15 + 0.85 * l), 1.0) * (0.3 + 0.55 * l);
    else if (mode > 0.5) c = vec4(mix(tone.rgb * 0.22, mix(tone.rgb, vec3(1.0), 0.45), l), 1.0);
    c += (1.0 - c) * (smoothstep(1.3, 0.2, e) * (0.12 + 0.5 * pow(abs(dot(n, vec2(0.45, 0.89))), 3.0)) + 0.10 * exp(-max(e, 0.0) / 4.0) * max(-n.y, 0.0));
    fragColor = c * clamp(e / fwidth(e) + 0.5, 0.0, 1.0) * qt_Opacity;
}
