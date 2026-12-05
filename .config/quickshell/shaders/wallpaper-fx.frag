// wallpaper-fx.frag — GPU-accelerated wallpaper transition fragment shader
//
// Implements two transition modes coordinated with awww-daemon:
//   Mode 0 (Pixel Colony): Multiple organic pixel colonies spread along a
//   precomputed arrival field with crisp pixel boundaries, brief edge embers,
//   forward sparks, and a soft aura riding the advancing front.
//   Mode 1 (Subject Outline): Draws a dual-pen silhouette contour around a
//   segmented foreground subject, fills the subject inward, and expands the
//   remaining background outward via organic pixel-colony tendrils.
//
// Invariants:
//   - At t = 0.0: output is 100% identical to oldTex (cropOld) -> invisible fade-in.
//   - At t = 1.0: output is 100% identical to newTex (cropNew) -> seamless awww handover.

#version 440

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

// Keep qt_Matrix + qt_Opacity first per Qt ShaderEffect requirements, then
// pad scalar floats to a multiple of 4 (16 bytes) before vec4s for std140 safety.
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float t;          // 0..1 linear normalized time
    float mode;       // 0 = Pixel Colony, 1 = Subject Outline
    float sw;         // screen width in physical px
    float sh;         // screen height in physical px
    float fw;         // fieldTex width in texels
    float fh;         // fieldTex height in texels
    float lw;         // lineTex width in texels
    float lh;         // lineTex height in texels
    float cellPx;     // pixel cell size in physical px
    float glow;       // 0..1.5 edge/ember glow intensity
    float lineW;      // silhouette outline width in physical px
    float drawFrac;   // fraction of duration for outline drawing
    float sdRange;    // fieldTex B spans +-sdRange map texels
    float seed;       // per-transition random seed for spark flicker
    float _pad0;      // std140 alignment padding
    vec4 cropOld;     // cover-crop UV transform (xy = offset, zw = scale)
    vec4 cropNew;
    vec4 ember;       // Matugen-derived colony burn / front highlight color
    vec4 ink;         // Matugen-derived silhouette outline color
};

layout(binding = 1) uniform sampler2D oldTex;
layout(binding = 2) uniform sampler2D newTex;
layout(binding = 3) uniform sampler2D fieldTex;
layout(binding = 4) uniform sampler2D lineTex;

const float PI = 3.14159265;

float ease(float x) {
    x = clamp(x, 0.0, 1.0);
    return x * x * (3.0 - 2.0 * x);
}

float hash21(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33 + seed * 0.13);
    return fract((p3.x + p3.y) * p3.z);
}

// Smooth 2D value noise for HD organic ink-blot edge detail at native screen resolution
float vnoise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (3.0 - 2.0 * f);
    return mix(
        mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
        mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x),
        u.y
    );
}

float fbm3(vec2 p) {
    float v = 0.0;
    float a = 0.55;
    mat2 rot = mat2(0.80, -0.60, 0.60, 0.80);
    for (int i = 0; i < 3; ++i) {
        v += a * vnoise(p);
        p = rot * p * 2.07 + vec2(17.3, 9.2);
        a *= 0.48;
    }
    return v;
}

float luma(vec3 c) {
    return dot(c, vec3(0.299, 0.587, 0.114));
}

vec2 cam(vec2 uv, float z) {
    return 0.5 + (uv - 0.5) / z;
}

vec3 oldAt(vec2 uv) {
    return texture(oldTex, cropOld.xy + uv * cropOld.zw).rgb;
}

vec2 newUv(vec2 uv, float z) {
    return cropNew.xy + cam(uv, z) * cropNew.zw;
}

// Reconstruct 16-bit value stored in lineTex G (high) and B (low) without
// hardware bilinear filtering corrupting the high/low byte boundary.
float sampleLine16(vec2 texel) {
    texel = clamp(texel, vec2(0.0), vec2(lw, lh) - 1.0);
    vec4 f = texture(lineTex, (texel + 0.5) / vec2(lw, lh));
    return (floor(f.g * 255.0 + 0.5) * 256.0 + floor(f.b * 255.0 + 0.5)) / 65535.0;
}

float smoothSurface(vec2 tuv) {
    vec2 p = tuv * vec2(lw, lh) - 0.5;
    vec2 i = floor(p);
    vec2 f = p - i;
    return mix(
        mix(sampleLine16(i), sampleLine16(i + vec2(1.0, 0.0)), f.x),
        mix(sampleLine16(i + vec2(0.0, 1.0)), sampleLine16(i + vec2(1.0, 1.0)), f.x),
        f.y
    );
}

// Decode 16-bit arrival time stored in fieldTex R (high) and G (low).
float arrivalAtUv(vec2 suv) {
    vec2 tc = clamp(floor(suv * vec2(fw, fh)), vec2(0.0), vec2(fw, fh) - 1.0);
    vec4 f = texture(fieldTex, (tc + 0.5) / vec2(fw, fh));
    return (floor(f.r * 255.0 + 0.5) * 256.0 + floor(f.g * 255.0 + 0.5)) / 65535.0;
}

vec3 renderColony(vec2 uv) {
    const float LIFE = 0.055;
    float tn = clamp(t, 0.0, 1.0);
    float e = ease(tn);
    float energy = sin(PI * tn);
    float T = e * (1.0 + LIFE + 0.04) - 0.02;

    // Smooth 16-bit macro arrival field + native-resolution organic fbm edge sculpting
    float s = smoothSurface(uv);
    vec2 px = uv * vec2(sw, sh);
    float scale = max(cellPx, 2.0) * 6.5;
    float detail = (fbm3(px / scale) - 0.5) * 0.055 * energy;
    float field = s + detail;

    // Signed distance across the advancing ink-blot front (>0 = revealed new wallpaper)
    float d = T - field;
    float aa = max(fwidth(d) * 1.15, 0.0012);
    float mask = smoothstep(-aa, aa, d);

    vec3 oldCol = oldAt(uv);
    float zoom = 1.0 + 0.018 * (1.0 - e);
    vec3 newCol = texture(newTex, newUv(uv, zoom)).rgb;

    vec3 hot = mix(ember.rgb, vec3(1.0), 0.24);
    vec3 c = mix(oldCol, newCol, mask);

    if (energy > 0.001) {
        // Crisp anti-aliased bright rim right on the advancing blot frontier
        float rimWidth = max(aa * 2.4, 0.0045);
        float rim = exp(-abs(d) / rimWidth);

        // Soft trailing burn just inside the newly revealed blot
        float life = clamp(d / LIFE, 0.0, 1.0);
        float trail = (1.0 - life) * (1.0 - life) * mask;

        // High-res organic shimmer along the edge (no blocky pixel cells)
        float shimmer = 0.65 + 0.35 * vnoise(px / max(cellPx * 1.8, 3.0) + vec2(tn * 3.5, -tn * 2.2));

        // Delicate HD micro-sparks just ahead of the blot boundary
        float ahead = max(-d, 0.0);
        float sparkMask = smoothstep(0.018, 0.0, ahead) * (1.0 - mask);
        float sparkNoise = vnoise(px / max(cellPx * 1.1, 2.5) + vec2(seed * 7.1, tn * 4.0));
        float spark = smoothstep(0.84, 0.96, sparkNoise) * sparkMask;

        float edgeGlow = (rim * 0.72 + trail * 0.42) * shimmer * glow * energy;
        c = mix(c, hot, clamp(edgeGlow * 0.78, 0.0, 0.85));
        c += hot * spark * 0.65 * glow * energy;

        // Soft riding aura along the macro smooth front
        c += ember.rgb * 0.18 * glow * energy * exp(-abs(s - T) / 0.008);
    }

    return c;
}

vec3 renderOutline(vec2 uv) {
    float e = ease(t);
    float energy = sin(PI * clamp(t, 0.0, 1.0));
    float zSub = 1.0 + 0.028 * (1.0 - e);
    float zBg  = 1.0 + 0.014 * (1.0 - e);

    vec4 f = texture(fieldTex, newUv(uv, zSub));
    float sdPx = (f.b * 2.0 - 1.0) * sdRange * sw * zSub / max(fw * cropNew.z, 1.0);
    float inside = clamp(0.5 - sdPx / max(fwidth(sdPx), 1e-3), 0.0, 1.0);

    // Briefly step back the old wallpaper as the outline begins drawing
    float dimP = ease(t / 0.18);
    vec3 st = oldAt(uv);
    st = mix(st, vec3(luma(st)), 0.25 * dimP) * (1.0 - 0.20 * dimP);

    vec2 grid = max(vec2(1.0), vec2(sw, sh) / max(cellPx, 2.0));
    vec2 cuv = (floor(uv * grid) + 0.5) / grid;

    // 1. Inward fill of the subject silhouette
    float fillStart = clamp(drawFrac * 0.90, 0.12, 0.55);
    float Ti = ease((t - fillStart) / 0.32) * 1.02 - 0.01;
    vec3 cIn = texture(fieldTex, newUv(cuv, zSub)).g <= Ti
        ? texture(newTex, newUv(uv, zSub)).rgb
        : st;

    // 2. Outward pixel-colony expansion for the background
    float To = ease((t - 0.44) / 0.54) * 1.02 - 0.01;
    float sOut = smoothSurface(newUv(cuv, zBg));
    vec3 cOut = sOut <= To
        ? texture(newTex, newUv(uv, zBg)).rgb
        : st;
    if (To > 0.0 && To < 1.0) {
        cOut += ember.rgb * 0.10 * glow * energy * exp(-abs(sOut - To) / 0.008) * (1.0 - inside);
    }

    vec3 c = mix(cOut, cIn, inside);

    // 3. Thin dual-pen contour outline that fades out after the subject fills in
    float drawP = ease((t - 0.02) / max(drawFrac, 0.10));
    float lp = texture(lineTex, newUv(uv, zSub)).r;
    float lineFade = 1.0 - ease((t - 0.45) / 0.25);
    if (lp > 0.0 && lp <= drawP && lineFade > 0.0) {
        float d = abs(sdPx) - lineW * 0.5;
        float core = clamp(0.5 - d / max(fwidth(sdPx), 1e-3), 0.0, 1.0);
        c = mix(c, ink.rgb, core * 0.78 * lineFade);
    }
    return c;
}

void main() {
    vec2 uv = qt_TexCoord0;
    vec3 c = (mode < 0.5) ? renderColony(uv) : renderOutline(uv);
    fragColor = vec4(clamp(c, 0.0, 1.0), 1.0) * qt_Opacity;
}
