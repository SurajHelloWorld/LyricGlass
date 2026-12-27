// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 SurajHelloWorld
// Genuine Tier 1 Liquid Glass surface for KDE Plasma 6:
//   1. Automatically samples Plasmoid.containment.wallpaperGraphicsObject via a tiny
//      sourceRect ShaderEffectSource (works for static, slideshow, animated & video
//      wallpapers on multi-monitor & fractional DPI setups — ZERO user setup!).
//   2. Optional user-picked local image override (properly cropped to Screen aspect).
//   3. Truly translucent crystal-clear Fresnel glass fallback when no wallpaper exists.
import QtQuick
import QtQuick.Effects

Item {
    id: root
    property var containmentRef: null
    property string wallpaperPath: ""
    property color accentColor: "#5cd6d0"
    property real cornerRadius: 28
    property real bevelWidth: 44
    property real refractionStrength: 34
    property real dispersionStrength: 4.5
    property real blurStrength: 10
    property real tintOpacity: 0.10
    property bool lightMode: false
    property bool reducedEffects: false
    property bool trackDragPosition: false
    property point lightNorm: Qt.point(0.32, 0.22)

    // Smoothly glide pointer light reflection like liquid
    property real smoothLightX: lightNorm.x
    property real smoothLightY: lightNorm.y
    Behavior on smoothLightX { enabled: !root.reducedEffects; NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
    Behavior on smoothLightY { enabled: !root.reducedEffects; NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

    // Strictly allow local wallpaper paths only — never trigger remote network fetches.
    readonly property string safeWallpaperUrl: {
        var p = String(wallpaperPath || "").trim();
        if (!p) return "";
        if (p.indexOf("file://") === 0) return p;
        if (p.indexOf("/") === 0) return "file://" + p;
        return "";
    }

    // Auto-discover the live KDE Plasma 6 desktop wallpaper QQuickItem (sibling in plasmashell).
    readonly property var liveWallpaperItem: {
        if (root.safeWallpaperUrl.length > 0) return null;
        if (!root.containmentRef) return null;
        try {
            var wp = root.containmentRef.wallpaperGraphicsObject;
            if (wp && typeof wp.width === "number" && wp.width > 1 && wp.height > 1) return wp;
        } catch (e) {}
        return null;
    }

    readonly property bool useLiveWallpaper: root.liveWallpaperItem !== null
    readonly property bool useStaticWallpaper: !root.useLiveWallpaper && root.safeWallpaperUrl.length > 0 && bgImage.status === Image.Ready
    readonly property bool hasTexture: root.useLiveWallpaper || root.useStaticWallpaper

    // Extra sample padding so refraction & blur never clip against texture edges.
    readonly property real samplePad: Math.max(48, root.refractionStrength * 1.6 + root.blurStrength * 2.0)

    property rect sampleRectLocal: Qt.rect(0, 0, Math.max(1, width), Math.max(1, height))
    property point widgetInSample: Qt.point(0, 0)
    property size sampleSize: Qt.size(Math.max(1, width), Math.max(1, height))

    function updateSampleCoords() {
        if (root.useLiveWallpaper) {
            try {
                var wp = root.liveWallpaperItem;
                var p = root.mapToItem(wp, 0, 0);
                var pad = root.samplePad;
                var rx = Math.max(0, p.x - pad);
                var ry = Math.max(0, p.y - pad);
                var rx2 = Math.min(wp.width, p.x + root.width + pad);
                var ry2 = Math.min(wp.height, p.y + root.height + pad);
                var rw = Math.max(1, rx2 - rx);
                var rh = Math.max(1, ry2 - ry);
                root.sampleRectLocal = Qt.rect(rx, ry, rw, rh);
                root.widgetInSample = Qt.point(p.x - rx, p.y - ry);
                root.sampleSize = Qt.size(rw, rh);
                return;
            } catch (e) {}
        }
        var gp = root.mapToGlobal(0, 0);
        var sx = Screen.virtualX || 0;
        var sy = Screen.virtualY || 0;
        root.widgetInSample = Qt.point(gp.x - sx, gp.y - sy);
        root.sampleSize = Qt.size(Math.max(1, Screen.width), Math.max(1, Screen.height));
    }

    Component.onCompleted: updateSampleCoords()
    onXChanged: updateSampleCoords()
    onYChanged: updateSampleCoords()
    onWidthChanged: updateSampleCoords()
    onHeightChanged: updateSampleCoords()
    onVisibleChanged: if (visible) updateSampleCoords()
    onLiveWallpaperItemChanged: updateSampleCoords()
    onSafeWallpaperUrlChanged: updateSampleCoords()

    // Recompute sample origin whenever widget moves on desktop (low-rate in normal use, 60 Hz only in Edit Mode).
    Timer {
        interval: root.trackDragPosition ? 16 : 300
        repeat: true
        running: root.visible && root.hasTexture && !root.reducedEffects && (root.trackDragPosition || root.useLiveWallpaper)
        onTriggered: root.updateSampleCoords()
    }

    // 1. Live KDE Plasma 6 desktop wallpaper sub-region texture (tiny VRAM footprint!)
    ShaderEffectSource {
        id: liveBgSource
        visible: false
        sourceItem: root.useLiveWallpaper ? root.liveWallpaperItem : null
        hideSource: false
        recursive: false
        live: root.visible && !root.reducedEffects && root.useLiveWallpaper
        smooth: true
        sourceRect: root.sampleRectLocal
    }

    // 2. Optional user-picked static wallpaper override (properly sized to screen aspect!)
    Image {
        id: bgImage
        visible: false
        width: Math.max(1, Screen.width)
        height: Math.max(1, Screen.height)
        asynchronous: true
        cache: true
        source: root.safeWallpaperUrl
        fillMode: Image.PreserveAspectCrop
        onStatusChanged: if (status === Image.Ready) { staticBgSource.scheduleUpdate(); root.updateSampleCoords(); }
    }

    ShaderEffectSource {
        id: staticBgSource
        visible: false
        sourceItem: root.useStaticWallpaper ? bgImage : null
        hideSource: true
        recursive: false
        live: false
        smooth: true
    }

    // Soft floating elevation shadow (disabled in reduced-effects mode).
    Rectangle {
        id: shadowBase
        anchors.fill: parent
        radius: root.cornerRadius
        color: Qt.rgba(0, 0, 0, 0.22)
        opacity: root.reducedEffects ? 0.0 : 0.85
        layer.enabled: !root.reducedEffects
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: Qt.rgba(0, 0, 0, 0.42)
            shadowBlur: 0.9
            shadowVerticalOffset: 12
        }
    }

    ShaderEffect {
        id: glassShader
        anchors.fill: parent
        visible: !root.reducedEffects

        property variant uBg: root.useLiveWallpaper ? liveBgSource : staticBgSource
        property size uViewport: root.sampleSize
        property point uWidgetPos: root.widgetInSample
        property size uWidgetSize: Qt.size(Math.max(1, root.width), Math.max(1, root.height))
        property real uRadius: root.cornerRadius
        property real uBevel: root.bevelWidth
        property real uRefract: root.refractionStrength
        property real uDispersion: root.dispersionStrength
        property real uBlur: root.blurStrength
        property real uTintAlpha: root.tintOpacity
        property color uTintColor: root.accentColor
        property point uLight: Qt.point(root.smoothLightX, root.smoothLightY)
        property real uLightMode: root.lightMode ? 1.0 : 0.0
        property real uHasTexture: root.hasTexture ? 1.0 : 0.0

        vertexShader: Qt.resolvedUrl("../shaders/liquidglass.vert.qsb")
        fragmentShader: Qt.resolvedUrl("../shaders/liquidglass.frag.qsb")
    }

    // Graceful low-power / reduced-effects fallback.
    Rectangle {
        anchors.fill: parent
        visible: root.reducedEffects
        radius: root.cornerRadius
        color: root.lightMode
            ? Qt.rgba(0.96, 0.97, 1.0, Math.min(0.6, 0.28 + root.tintOpacity))
            : Qt.rgba(0.08, 0.10, 0.14, Math.min(0.6, 0.28 + root.tintOpacity))
        border.width: 1
        border.color: root.lightMode ? Qt.rgba(0, 0, 0, 0.12) : Qt.rgba(1, 1, 1, 0.22)
    }
}
