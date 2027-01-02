#version 440

// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 SurajHelloWorld
// Apple Music Sing / AMLL-inspired smooth word-by-word gradient sweep shader.
//
// Renders a HarfBuzz-shaped word texture with a silky smoothstep alpha mask:
//   * fadeWidth = 0.50 * textHeight (matches AMLL wordFadeWidth = 0.5)
//   * Sweep travels across [-fadeWidth, 1 + fadeWidth] so the first glyph
//     never pre-lights and the final glyph always reaches 100% brightness.
//   * Supports both LTR (Latin/Devanagari/Gurmukhi) and RTL (Urdu/Arabic).
//   * Output stays strictly premultiplied RGBA (zero dark fringes).

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4  qt_Matrix;
    float qt_Opacity;
    float progress;     // 0.0 (unsung) .. 1.0 (fully sung)
    float fadeFrac;     // soft edge width as fraction of word width (e.g. 0.18..0.55)
    float dimAlpha;     // unsung word opacity (e.g. 0.48)
    float rtl;          // 0.0 = LTR, 1.0 = RTL
    float glowBoost;    // 0.0..1.0 subtle leading-edge luminosity peak
    float tintMix;      // 0.0..0.45 accent tint while sweeping (Luminous Sweep style)
    vec4  accentColor;  // premultiplied-safe tint rgb
};

layout(binding = 1) uniform sampler2D wordTex;

void main() {
    vec4 tex = texture(wordTex, qt_TexCoord0);
    if (tex.a < 0.002) {
        fragColor = vec4(0.0);
        return;
    }

    float u = (rtl > 0.5) ? (1.0 - qt_TexCoord0.x) : qt_TexCoord0.x;
    float fw = clamp(fadeFrac, 0.08, 0.65);

    // Travel from -fw*0.5 (smoothstep ends right at u=0, zero pre-light) to 1.0 + fw*0.5 (smoothstep starts at u=1, 100% lit).
    // Avoids the ~15-25% dead lead-in delay before the first glyph starts illuminating at wBegin.
    float head = mix(-fw * 0.5, 1.0 + fw * 0.5, clamp(progress, 0.0, 1.0));
    // Strict ascending edge0 < edge1 (reversed smoothstep is undefined in GLSL/HLSL!)
    float mask = 1.0 - smoothstep(head - fw * 0.5, head + fw * 0.5, u);

    // Smooth opacity ramp from dimAlpha (unsung) -> 1.0 (sung)
    float alphaMul = mix(dimAlpha, 1.0, mask);

    // Subtle sheen/bloom concentrated along the moving leading edge
    float edgeBand = exp(-pow((u - head) / (fw * 0.55), 2.0)) * glowBoost;
    float activeWindow = smoothstep(0.0, 0.08, progress) * (1.0 - smoothstep(0.90, 1.0, progress));
    float sheen = edgeBand * activeWindow;

    vec3 rgb = tex.rgb;
    if (tintMix > 0.001) {
        float w = clamp(mask * tintMix + sheen * 0.45, 0.0, 0.65);
        rgb = mix(rgb, accentColor.rgb * tex.a, w);
    }
    rgb *= (alphaMul + sheen * 0.22);

    float outA = tex.a * clamp(alphaMul + sheen * 0.14, 0.0, 1.0);
    fragColor = vec4(clamp(rgb, 0.0, outA + 0.001), outA) * qt_Opacity;
}
