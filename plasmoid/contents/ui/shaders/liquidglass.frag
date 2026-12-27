#version 440
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 SurajHelloWorld
// Genuine SDF Liquid Glass fragment shader for Qt 6 ShaderEffect (compiled with qsb).
// Features:
//   - Spherical-cap rounded-box SDF meniscus & analytical surface normal
//   - Snell-style inward UV refraction & convex lens magnification
//   - Smooth RGB chromatic dispersion around curved optical rim
//   - 21-tap golden-angle Vogel spiral interior frosted blur (zero cross banding)
//   - Sharp Fresnel specular rim, internal caustic bounce & hairline meniscus edge
//   - Crystal-clear translucent optical glass fallback when no wallpaper texture exists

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

// 21-tap golden-angle Vogel disk blur — silky frosted glass with zero cross-kernel artifacts.
vec3 sampleVogelBlur(vec2 uv, vec2 texel, float radiusPx) {
    vec2 cUv = clamp(uv, vec2(0.001), vec2(0.999));
    if (radiusPx < 0.35) {
        return texture(uBg, cUv).rgb;
    }
    const float GOLDEN_ANGLE = 2.39996323;
    const int TAPS = 21;
    vec3 acc = vec3(0.0);
    float wSum = 0.0;
    for (int i = 0; i < TAPS; ++i) {
        float fi = float(i);
        float frac = sqrt((fi + 0.5) / float(TAPS));
        float theta = fi * GOLDEN_ANGLE;
        vec2 offset = vec2(cos(theta), sin(theta)) * (frac * radiusPx) * texel;
        // Soft Gaussian-like radial weight
        float w = exp(-frac * frac * 1.45);
        acc += texture(uBg, clamp(uv + offset, vec2(0.001), vec2(0.999))).rgb * w;
        wSum += w;
    }
    return acc / max(wSum, 1e-4);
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

    // Smooth anti-aliased rounded mask
    float alpha = 1.0 - smoothstep(-1.0, 0.75, d);
    if (alpha <= 0.001) {
        fragColor = vec4(0.0);
        return;
    }

    // Analytical gradient normal of rounded-box SDF
    float eps = 1.25;
    float dx = sdRoundBox(p + vec2(eps, 0.0), halfSize, r) - sdRoundBox(p - vec2(eps, 0.0), halfSize, r);
    float dy = sdRoundBox(p + vec2(0.0, eps), halfSize, r) - sdRoundBox(p - vec2(0.0, eps), halfSize, r);
    vec2 n2 = normalize(vec2(dx, dy) + vec2(1e-5));

    // Spherical-cap lens thickness profile: steep bend near the rim, gently flat across the interior.
    float edgeDist = max(0.0, -d);
    float bevelW = max(10.0, uBevel);
    float t = clamp(1.0 - edgeDist / bevelW, 0.0, 1.0);
    // Smooth convex dome curve (Apple Liquid Glass meniscus)
    float dome = 1.0 - sqrt(max(0.0, 1.0 - t * t));
    float rimSteep = pow(t, 2.6);

    vec2 lightVec = normalize((uLight - vec2(0.5)) * 1.45 + vec2(-0.55, -0.82));
    float facing = clamp(dot(n2, lightVec), 0.0, 1.0);
    float backFacing = clamp(dot(n2, -lightVec), 0.0, 1.0);

    vec3 col;
    float outAlpha = alpha;

    if (uHasTexture > 0.5) {
        vec2 safeViewport = max(uViewport, vec2(1.0));
        vec2 texel = 1.0 / safeViewport;
        vec2 baseUv = (uWidgetPos + localPx) / safeViewport;

        // Subtle whole-pill lens magnification + strong inward refraction along curved meniscus
        vec2 normP = p / max(halfSize, vec2(1.0));
        vec2 magOffset = -normP * (uRefract * 0.09);
        vec2 refractOffset = -n2 * (dome * uRefract * 1.15) + magOffset;

        // Optical RGB chromatic dispersion strongest at the steep curved rim
        float dispScale = uDispersion * (0.38 + 0.62 * rimSteep) * 0.052;
        vec2 uvR = baseUv + (refractOffset * (1.0 + dispScale)) * texel;
        vec2 uvG = baseUv + refractOffset * texel;
        vec2 uvB = baseUv + (refractOffset * (1.0 - dispScale)) * texel;

        // Frosted interior, optically clearer near the curved refracting glass rim
        float localBlur = uBlur * (1.0 - dome * 0.78);
        vec3 sR = sampleVogelBlur(uvR, texel, localBlur);
        vec3 sG = sampleVogelBlur(uvG, texel, localBlur);
        vec3 sB = sampleVogelBlur(uvB, texel, localBlur);
        col = vec3(sR.r, sG.g, sB.b);

        // Vibrancy / saturation lift so refracted wallpaper glows through like real glass
        float lum = dot(col, vec3(0.299, 0.587, 0.114));
        col = mix(vec3(lum), col, 1.28);

        // Gentle adaptive body wash (never muddy)
        vec3 wash = mix(vec3(0.08, 0.10, 0.14), vec3(0.96, 0.98, 1.0), uLightMode);
        wash = mix(wash, uTintColor.rgb, 0.28);
        float bodyMix = clamp(uTintAlpha * (0.85 + 0.15 * (1.0 - dome)), 0.0, 0.45);
        col = mix(col, wash, bodyMix);

        // Subtle inner meniscus darkening right inside the bright rim for physical glass depth
        float innerDepth = smoothstep(0.18, 0.65, t) * (1.0 - smoothstep(0.65, 0.96, t));
        col *= 1.0 - innerDepth * (uLightMode > 0.5 ? 0.04 : 0.14);
    } else {
        // Truly translucent crystal-clear optical glass fallback (NO muddy opaque grey box!)
        vec3 glassDark = mix(vec3(0.12, 0.15, 0.22), uTintColor.rgb, 0.26);
        vec3 glassLight = mix(vec3(0.95, 0.97, 1.0), uTintColor.rgb, 0.16);
        col = mix(glassDark, glassLight, uLightMode);

        // Subtle prismatic edge tint mimicking dispersion through clear curved glass
        vec3 prism = mix(vec3(0.45, 0.78, 1.0), vec3(1.0, 0.62, 0.85), clamp(dot(n2, vec2(0.7, 0.7)) * 0.5 + 0.5, 0.0, 1.0));
        col += prism * rimSteep * 0.26;

        // Vertical Fresnel sheen across the curved front face
        float topSheen = pow(clamp(1.0 - qt_TexCoord0.y, 0.0, 1.0), 2.4) * 0.16;
        col += vec3(1.0) * topSheen;

        outAlpha = alpha * clamp(0.14 + uTintAlpha * 0.65 + rimSteep * 0.28, 0.14, 0.56);
    }

    // Dual-sided Fresnel specular reflections & top-left key light arc
    float rimBand = smoothstep(0.42, 0.985, t);
    float crispBevel = smoothstep(0.76, 0.99, t);
    float hairline = smoothstep(-2.0, -0.55, d) * (1.0 - smoothstep(-0.55, 0.45, d));

    float keySpec = pow(facing, 1.9) * rimBand * 0.46 + pow(facing, 5.0) * crispBevel * 0.48;
    float fillSpec = pow(backFacing, 2.2) * rimBand * 0.26;
    col += vec3(1.0) * (keySpec + hairline * (0.24 + 0.62 * facing));
    col += mix(vec3(0.72, 0.89, 1.0), uTintColor.rgb, 0.45) * (fillSpec + hairline * 0.16 * backFacing);

    // Soft interactive sheen following the pointer like liquid glass
    float ptrDist = length(qt_TexCoord0 - uLight);
    col += vec3(1.0) * exp(-ptrDist * ptrDist * 5.2) * 0.07;

    // Gentle top-to-bottom internal gloss band
    float gloss = smoothstep(0.0, 0.42, qt_TexCoord0.y) * (1.0 - smoothstep(0.0, 0.42, qt_TexCoord0.y));
    col += vec3(1.0) * gloss * 0.06;

    // Subtle film micro-dither to prevent 8-bit gradient banding
    col += (hash(localPx) - 0.5) * 0.007;

    col = clamp(col, 0.0, 1.0);
    fragColor = vec4(col * outAlpha * qt_Opacity, outAlpha * qt_Opacity);
}
