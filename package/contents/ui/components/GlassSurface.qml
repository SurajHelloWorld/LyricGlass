// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 SurajHelloWorld
import QtQuick
import QtQuick.Effects

Item {
    id: root
    property string wallpaperPath: ""
    property color accentColor: "#5cd6d0"
    property real cornerRadius: 28
    property real bevelWidth: 44
    property real refractionStrength: 28
    property real dispersionStrength: 3.2
    property real blurStrength: 8
    property real tintOpacity: 0.14
    property bool lightMode: false
    property bool reducedEffects: false
    property point lightNorm: Qt.point(0.35, 0.25)

    readonly property bool hasStaticWallpaper: wallpaperPath.length > 0 && bgImage.status === Image.Ready

    // Hidden static wallpaper texture source (Tier 1 zero-hack SDF refraction).
    Image {
        id: bgImage
        visible: false
        asynchronous: true
        cache: true
        source: root.wallpaperPath.length > 0 ? ("file://" + root.wallpaperPath) : ""
        fillMode: Image.PreserveAspectCrop
    }

    // Soft layered drop shadow (disabled in reduced-effects mode).
    Rectangle {
        id: shadowBase
        anchors.fill: parent
        radius: root.cornerRadius
        color: "#000000"
        opacity: root.reducedEffects ? 0.0 : 0.28
        layer.enabled: !root.reducedEffects
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: Qt.rgba(0, 0, 0, 0.45)
            shadowBlur: 0.85
            shadowVerticalOffset: 10
        }
    }

    ShaderEffect {
        id: glassShader
        anchors.fill: parent
        visible: !root.reducedEffects

        property variant uBg: bgImage
        property size uViewport: Qt.size(Math.max(1, Screen.width), Math.max(1, Screen.height))
        property point uWidgetPos: {
            var p = root.mapToGlobal(0, 0);
            return Qt.point(p.x, p.y);
        }
        property size uWidgetSize: Qt.size(Math.max(1, root.width), Math.max(1, root.height))
        property real uRadius: root.cornerRadius
        property real uBevel: root.bevelWidth
        property real uRefract: root.refractionStrength
        property real uDispersion: root.dispersionStrength
        property real uBlur: root.blurStrength
        property real uTintAlpha: root.tintOpacity
        property color uTintColor: root.accentColor
        property point uLight: root.lightNorm
        property real uLightMode: root.lightMode ? 1.0 : 0.0
        property real uHasTexture: root.hasStaticWallpaper ? 1.0 : 0.0

        vertexShader: Qt.resolvedUrl("../shaders/liquidglass.vert.qsb")
        fragmentShader: Qt.resolvedUrl("../shaders/liquidglass.frag.qsb")
    }

    // Graceful low-power / reduced-effects fallback.
    Rectangle {
        anchors.fill: parent
        visible: root.reducedEffects
        radius: root.cornerRadius
        color: root.lightMode
            ? Qt.rgba(0.96, 0.97, 1.0, Math.min(0.9, 0.55 + root.tintOpacity))
            : Qt.rgba(0.08, 0.10, 0.14, Math.min(0.9, 0.55 + root.tintOpacity))
        border.width: 1
        border.color: root.lightMode ? Qt.rgba(0, 0, 0, 0.12) : Qt.rgba(1, 1, 1, 0.18)
    }
}
