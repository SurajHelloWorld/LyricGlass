#version 440
// SPDX-License-Identifier: GPL-3.0-or-later
// Real SDF Liquid Glass fragment shader for Qt 6 ShaderEffect (compiled with qsb).
// Ported 1:1 from LyricGlass Phase 2 WebGL prototype:
//   - Rounded-box analytical SDF bevel normal
//   - Snell-style inward UV refraction & subtle lens magnification
//   - RGB chromatic dispersion along curved rim
//   - Interior Poisson-like frosted blur (razor-sharp bevel)
//   - Interactive Fresnel specular highlight & caustic bounce
//   - Micro-dithering to eliminate gradient banding

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 uViewport;
    vec2 uWidgetPos;
    vec2 uWidgetSize;
    float uRadius;
    float uBevel;
    float uRefract;
    float uDispersion;
    float uBlur;
    float uTintAlpha;
    vec4 uTintColor;
    vec2 uLight;
    float uLightMode;
    float uHasTexture;
};

layout(binding = 1) uniform sampler2D uBg;

float sdRoundBox(vec2 p, vec2 b, float r) {
    vec2 q = abs(p) - b + vec2(r);
    return min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - r;
}

vec3 sampleBlurred(vec2 uv, vec2 texel, float rad) {
    vec2 cUv = clamp(uv, vec2(0.001), vec2(0.999));
    if (rad < 0.25) return texture(uBg, cUv).rgb;
    vec3 col = texture(uBg, cUv).rgb * 0.22;
    vec2 r = texel * rad;
    col += texture(uBg, clamp(uv + vec2( 1.0,  0.0) * r, vec2(0.001), vec2(0.999))).rgb * 0.11;
    col += texture(uBg, clamp(uv + vec2(-1.0,  0.0) * r, vec2(0.001), vec2(0.999))).rgb * 0.11;
    col += texture(uBg, clamp(uv + vec2( 0.0,  1.0) * r, vec2(0.001), vec2(0.999))).rgb * 0.11;
    col += texture(uBg, clamp(uv + vec2( 0.0, -1.0) * r, vec2(0.001), vec2(0.999))).rgb * 0.11;
    col += texture(uBg, clamp(uv + vec2( 0.72,  0.72) * r * 1.35, vec2(0.001), vec2(0.999))).rgb * 0.085;
    col += texture(uBg, clamp(uv + vec2(-0.72,  0.72) * r * 1.35, vec2(0.001), vec2(0.999))).rgb * 0.085;
    col += texture(uBg, clamp(uv + vec2( 0.72, -0.72) * r * 1.35, vec2(0.001), vec2(0.999))).rgb * 0.085;
    col += texture(uBg, clamp(uv + vec2(-0.72, -0.72) * r * 1.35, vec2(0.001), vec2(0.999))).rgb * 0.085;
    return col;
}

float hash(vec2 p) {
    return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

void main() {
    vec2 halfSize = uWidgetSize * 0.5;
    vec2 localPx = qt_TexCoord0 * uWidgetSize;
    vec2 p = localPx - halfSize;
    float r = min(uRadius, min(halfSize.x, halfSize.y) - 1.0);
    float d = sdRoundBox(p, halfSize, r);

    float alpha = 1.0 - smoothstep(-1.0, 0.8, d);
    if (alpha <= 0.001) {
        fragColor = vec4(0.0);
        return;
    }

    float eps = 1.5;
    float dx = sdRoundBox(p + vec2(eps, 0.0), halfSize, r) - sdRoundBox(p - vec2(eps, 0.0), halfSize, r);
    float dy = sdRoundBox(p + vec2(0.0, eps), halfSize, r) - sdRoundBox(p - vec2(0.0, eps), halfSize, r);
    vec2 n2 = normalize(vec2(dx, dy) + vec2(1e-5));

    float edgeDist = max(0.0, -d);
    float t = clamp(1.0 - edgeDist / max(8.0, uBevel), 0.0, 1.0);
    float dome = pow(t, 2.15);

    vec3 col;
    float baseAlpha = alpha;
    if (uHasTexture > 0.5) {
        vec2 safeViewport = max(uViewport, vec2(1.0));
        vec2 magOffset = -p / max(halfSize.x, halfSize.y) * (uRefract * 0.14);
        vec2 baseUv = (uWidgetPos + localPx) / safeViewport;
        vec2 texel = 1.0 / safeViewport;
        vec2 dispDir = -n2 * (dome * uRefract) + magOffset;

        vec2 uvR = baseUv + (dispDir * (1.0 + uDispersion * 0.055)) * texel;
        vec2 uvG = baseUv + dispDir * texel;
        vec2 uvB = baseUv + (dispDir * (1.0 - uDispersion * 0.055)) * texel;
        float localBlur = uBlur * (1.0 - dome * 0.72);

        col.r = sampleBlurred(uvR, texel, localBlur).r;
        col.g = sampleBlurred(uvG, texel, localBlur).g;
        col.b = sampleBlurred(uvB, texel, localBlur).b;

        float lum = dot(col, vec3(0.299, 0.587, 0.114));
        col = mix(vec3(lum), col, 1.24);
        vec3 bodyTint = mix(vec3(0.08, 0.10, 0.15), vec3(0.97, 0.98, 1.0), uLightMode);
        bodyTint = mix(bodyTint, uTintColor.rgb, 0.34);
        col = mix(col, bodyTint, uTintAlpha * (0.72 + 0.28 * (1.0 - dome)));
    } else {
        // Fallback optical glass tint when no static wallpaper file is exposed
        // (e.g., animated/video wallpaper or shader-only surface).
        vec3 base = mix(vec3(0.09, 0.11, 0.16), vec3(0.96, 0.97, 1.0), uLightMode);
        col = mix(base, uTintColor.rgb, 0.22);
        baseAlpha = alpha * clamp(0.45 + uTintAlpha, 0.2, 0.85);
    }

    vec2 lightVec = normalize((uLight - vec2(0.5)) * 2.0 + vec2(-0.55, -0.75));
    float facing = clamp(dot(n2, lightVec), 0.0, 1.0);
    float backFacing = clamp(dot(n2, -lightVec), 0.0, 1.0);
    float rimBand = smoothstep(0.45, 0.98, t);
    float hairline = smoothstep(-2.4, -0.6, d) * (1.0 - smoothstep(-0.6, 0.6, d));

    col += vec3(1.0) * (pow(facing, 1.8) * rimBand * 0.42 + hairline * (0.28 + 0.55 * facing));
    col += mix(vec3(0.72, 0.88, 1.0), uTintColor.rgb, 0.5) * (pow(backFacing, 2.2) * rimBand * 0.28);

    float ptrDist = length(qt_TexCoord0 - uLight);
    col += vec3(1.0) * exp(-ptrDist * ptrDist * 6.5) * 0.08;
    col += (hash(localPx) - 0.5) * 0.008;

    col = clamp(col, 0.0, 1.0);
    fragColor = vec4(col * baseAlpha * qt_Opacity, baseAlpha * qt_Opacity);
}
