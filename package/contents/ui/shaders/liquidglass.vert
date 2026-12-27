#version 440
// SPDX-License-Identifier: GPL-3.0-or-later
// Qt 6 RHI Liquid Glass vertex shader (compiled with qsb).

layout(location = 0) in vec4 qt_Vertex;
layout(location = 1) in vec2 qt_MultiTexCoord0;

layout(location = 0) out vec2 qt_TexCoord0;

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

void main() {
    qt_TexCoord0 = qt_MultiTexCoord0;
    gl_Position = qt_Matrix * qt_Vertex;
}
