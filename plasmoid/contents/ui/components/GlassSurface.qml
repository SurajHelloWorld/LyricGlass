// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 SurajHelloWorld
// Liquid Glass multi-pass Dual Kawase / Gaussian + Snell-on-a-dome SDF pipeline
// adapted from jaxparrow07/liquidglass-kde-widgets (GPL-3.0) &
// iyinchao/liquid-glass-studio, integrated for LyricGlass on KDE Plasma 6.
//
// Pipeline:
//   wallpaperTex (mipmap: true, opacity: 0 — NOT visible: false!)
//     -> cropPass (exact widget UV slice)
//     -> Dual Kawase downsample 1..6 -> upsample 6..1 (or half-res separable Gaussian)
//     -> liquidglass.frag (superellipse squircle SDF, Snell dome refraction,
//        RGB chromatic dispersion, antipodal cursor-following specular rim)
//
// Zero-idle-CPU burst gating: on static wallpapers the pyramid runs ONLY in short
// 250 ms bursts after move/resize/slideshow/wake/theme changes. Toggle
// realtimeRefraction on for animated/video wallpapers.
import QtQuick
import QtQuick.Effects
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasmoid

Item {
    id: glass

    // LyricGlass integration props
    property var containmentRef: null
    property string wallpaperPath: ""
    property color accentColor: "#ffffff"
    property bool lightMode: false
    property bool reducedEffects: false
    property bool trackDragPosition: false
    property Item visibilitySource: null

    // Superellipse squircle shape & Snell-on-a-dome optics
    property real cornerRadius: 34
    property real roundness: 6.0              // 2 = rounded rect, 5-7.5 = Apple squircle
    property real bevelWidth: 36              // refractThickness in px
    property real refractIOR: 1.70            // glass index of refraction
    property real refractScale: 65            // Snell displacement multiplier
    property real chromaStrength: 0.30        // 0..1 chromatic aberration
    property real blurRadius: 8               // blur spread in px (0 = clear glass)
    property int blurAlgorithm: 0             // 0 = Dual Kawase (fast), 1 = Gaussian half-res, 2 = Gaussian full-res
    property real tintOpacity: 0.10
    property real brightness: 1.00            // 0.40..1.60
    property real saturation: 1.18            // 0.00..2.00 (Apple Music vibrancy lift)
    property real contrast: 1.02              // 0.50..1.60
    property bool specEnabled: true
    property real specStrength: 0.72
    property bool realtimeRefraction: false
    property vector4d overlayDarken: Qt.vector4d(0, 0, 0, 0)
    property real fallbackOpacity: 0.30

    // Optional local image override (strictly local file:// or /path — zero network fetches!)
    readonly property string safeWallpaperUrl: {
        var p = String(wallpaperPath || "").trim();
        if (!p) return "";
        if (p.indexOf("file://") === 0) return p;
        if (p.indexOf("/") === 0) return "file://" + p;
        return "";
    }

    function isLoader(n) {
        return n && n.sourceComponent !== undefined && n.item !== undefined;
    }

    // Pick topmost sized item; only descend into Loaders or zero-size wrappers so we
    // never land on hidden iChannel Images inside shader-wallpaper plugins.
    function findRenderableSource(node) {
        if (!node) return null;
        if (isLoader(node)) return findRenderableSource(node.item);
        if (typeof node.width === "number" && node.width > 0 && node.height > 0) return node;
        if (node.children && node.children.length > 0) {
            for (var i = 0; i < node.children.length; i++) {
                var inner = findRenderableSource(node.children[i]);
                if (inner) return inner;
            }
        }
        return null;
    }

    readonly property var liveWallpaperItem: {
        if (glass.safeWallpaperUrl.length > 0) return null;
        var c = glass.containmentRef || Plasmoid.containment;
        if (!c) return null;
        try {
            return findRenderableSource(c.wallpaperGraphicsObject);
        } catch (e) {
            return null;
        }
    }

    readonly property bool useLiveWallpaper: glass.liveWallpaperItem !== null
    readonly property bool useStaticWallpaper: !glass.useLiveWallpaper && glass.safeWallpaperUrl.length > 0 && staticImg.status === Image.Ready
    readonly property var wallpaperItem: glass.useLiveWallpaper ? glass.liveWallpaperItem : (glass.useStaticWallpaper ? staticImg : null)
    readonly property bool active: !glass.reducedEffects && glass.wallpaperItem !== null
                                && glass.wallpaperItem.width > 0 && glass.wallpaperItem.height > 0

    // --- Position tracking relative to wallpaperItem ---
    property real _offX: 0
    property real _offY: 0

    function updateGeometry() {
        if (!glass.wallpaperItem) return;
        var p;
        if (glass.useLiveWallpaper) {
            p = glass.mapToItem(glass.wallpaperItem, 0, 0);
        } else {
            var gp = glass.mapToGlobal(0, 0);
            p = Qt.point(gp.x - (Screen.virtualX || 0), gp.y - (Screen.virtualY || 0));
        }
        var moved = false;
        if (Math.abs(p.x - _offX) > 0.25) { _offX = p.x; moved = true; }
        if (Math.abs(p.y - _offY) > 0.25) { _offY = p.y; moved = true; }
        if (moved && !glass._effectiveRealtime) wallpaperTex.scheduleUpdate();
        if (moved) markDirty();
    }

    // --- Zero-idle-CPU redraw burst gating ---
    property bool _dirtyBurst: false
    function markDirty() {
        _dirtyBurst = true;
        settleTimer.restart();
    }
    Timer {
        id: settleTimer
        interval: 260
        onTriggered: glass._dirtyBurst = false
    }

    // --- Slideshow transition sync ---
    property bool _wallpaperTransition: false
    property var _wallpaperStackView: null
    property var _wallpaperCurrentItem: null

    function findWallpaperStackView() {
        if (!glass.liveWallpaperItem || !glass.liveWallpaperItem.children) return null;
        for (var i = 0; i < glass.liveWallpaperItem.children.length; i++) {
            var child = glass.liveWallpaperItem.children[i];
            if (child && child.currentItem !== undefined && child.busy !== undefined) return child;
        }
        return null;
    }

    function updateWallpaperStackView() {
        _wallpaperStackView = findWallpaperStackView();
        _wallpaperCurrentItem = _wallpaperStackView ? _wallpaperStackView.currentItem : null;
    }

    function refreshWallpaperCapture() {
        if (!glass.reducedEffects && !glass._effectiveRealtime && glass.active) {
            wallpaperTex.scheduleUpdate();
            markDirty();
        }
    }

    Connections {
        target: glass._wallpaperStackView
        function onCurrentItemChanged() {
            glass._wallpaperCurrentItem = glass._wallpaperStackView.currentItem;
            if (glass.reducedEffects || glass._effectiveRealtime || !glass.active) return;
            glass._wallpaperTransition = true;
            wallpaperTex.scheduleUpdate();
            glass.markDirty();
            if (glass._wallpaperCurrentItem && glass._wallpaperCurrentItem.opacity >= 1.0) {
                glass._wallpaperTransition = false;
                glass.refreshWallpaperCapture();
            }
        }
    }

    Connections {
        target: glass._wallpaperCurrentItem
        function onOpacityChanged() {
            if (!glass._wallpaperTransition) return;
            if (glass._wallpaperCurrentItem.opacity >= 1.0) {
                glass._wallpaperTransition = false;
                glass.refreshWallpaperCapture();
            } else {
                glass.markDirty();
            }
        }
    }

    Connections {
        target: glass.visibilitySource
        function onVisibleChanged() {
            if (glass.visibilitySource && glass.visibilitySource.visible) glass.refreshWallpaperCapture();
        }
    }

    // --- Suspend/resume black-glass recovery (Plasma 6.4+ Loader-guarded) ---
    property bool _resumePending: false
    property bool _detachSource: false
    Loader {
        id: resumeWatcher
        source: "ResumeWatcher.qml"
    }
    Connections {
        target: resumeWatcher.item
        function onResumed() {
            if (!glass.reducedEffects && !glass._effectiveRealtime) glass._resumePending = true;
        }
    }
    Connections {
        target: glass._resumePending ? glass.Window.window : null
        function onFrameSwapped() {
            if (glass._detachSource) {
                glass._detachSource = false;
                glass._resumePending = false;
                glass.markDirty();
            } else {
                glass._detachSource = true;
            }
        }
    }

    Connections {
        target: Kirigami.Theme
        function onColorsChanged() { glass.refreshWallpaperCapture(); }
    }

    readonly property string _wallpaperPluginId: {
        var c = glass.containmentRef || Plasmoid.containment;
        try {
            return c && c.wallpaperPlugin ? String(c.wallpaperPlugin).toLowerCase() : "";
        } catch (e) {
            return "";
        }
    }

    // Standard KDE static wallpaper plugins use zero-GPU burst gating;
    // video, shader, and animated wallpaper plugins automatically refract live while visible.
    readonly property bool _isAnimatedWallpaperPlugin: {
        if (!glass.useLiveWallpaper) return false;
        var id = glass._wallpaperPluginId;
        if (!id) return true; // unknown plugin -> stay safe & live
        var staticPlugins = {
            "org.kde.image": true,
            "org.kde.slideshow": true,
            "org.kde.color": true,
            "org.kde.potd": true,
            "org.kde.haenau": true,
            "org.kde.hunyango": true
        };
        return !Boolean(staticPlugins[id]);
    }

    readonly property bool _effectiveRealtime: glass.realtimeRefraction || glass._isAnimatedWallpaperPlugin

    readonly property bool _blurActive: !glass.reducedEffects && glass.blurRadius > 0 && glass.active
    readonly property bool _chainLive: glass.visible && glass._blurActive && (glass._effectiveRealtime || glass._dirtyBurst)

    onWidthChanged: { updateGeometry(); markDirty(); }
    onHeightChanged: { updateGeometry(); markDirty(); }
    onBlurRadiusChanged: markDirty()
    onBlurAlgorithmChanged: markDirty()
    onReducedEffectsChanged: markDirty()
    onWallpaperItemChanged: { updateGeometry(); updateWallpaperStackView(); markDirty(); }
    onRealtimeRefractionChanged: { markDirty(); if (!glass._effectiveRealtime) refreshWallpaperCapture(); }
    onActiveChanged: markDirty()
    onVisibleChanged: if (visible) refreshWallpaperCapture()

    // --- Mouse tracking for dual antipodal cursor-following specular ---
    property real _mouseU: -1
    property real _mouseV: -1
    property real _mouseFade: 0

    Behavior on _mouseFade {
        NumberAnimation { duration: 180; easing.type: Easing.OutQuad }
    }

    MouseArea {
        id: hoverArea
        anchors.fill: parent
        hoverEnabled: glass.specEnabled && !glass.reducedEffects
        acceptedButtons: Qt.NoButton
        propagateComposedEvents: true
        onPositionChanged: function(mouse) {
            glass._mouseU = mouse.x / Math.max(1, glass.width);
            glass._mouseV = mouse.y / Math.max(1, glass.height);
            glass._mouseFade = 1;
        }
        onEntered: glass._mouseFade = 1
        onExited: {
            glass._mouseFade = 0;
            glass._mouseU = -1;
            glass._mouseV = -1;
        }
    }

    // Slow rest polling (500 ms), drops to 16 ms during drags / Edit Mode.
    Timer {
        interval: (glass._dirtyBurst || glass.trackDragPosition) ? 16 : 500
        repeat: true
        running: !glass.reducedEffects && glass.active && glass.visible && glass.width > 0 && glass.height > 0
        onTriggered: glass.updateGeometry()
    }

    Component.onCompleted: {
        updateGeometry();
        updateWallpaperStackView();
        refreshWallpaperCapture();
    }

    // Optional user-picked static wallpaper override (properly sized to screen aspect).
    Image {
        id: staticImg
        width: Math.max(1, Screen.width)
        height: Math.max(1, Screen.height)
        opacity: 0
        asynchronous: true
        cache: true
        source: glass.safeWallpaperUrl
        fillMode: Image.PreserveAspectCrop
        onStatusChanged: if (status === Image.Ready) glass.refreshWallpaperCapture()
    }

    // --- Wallpaper capture (opacity: 0, NOT visible: false, so Qt 6 always renders it!) ---
    ShaderEffectSource {
        id: wallpaperTex
        anchors.fill: parent
        opacity: 0
        sourceItem: glass.reducedEffects || glass._detachSource ? null : glass.wallpaperItem
        live: glass.visible && !glass.reducedEffects && (glass._effectiveRealtime || glass._wallpaperTransition)
        hideSource: false
        recursive: false
        smooth: true
        mipmap: true
        textureMirroring: ShaderEffectSource.MirrorVertically

        onSourceItemChanged: scheduleUpdate()
        Connections {
            target: glass
            function onWidthChanged() { if (!glass.reducedEffects && !glass._effectiveRealtime) wallpaperTex.scheduleUpdate(); }
            function onHeightChanged() { if (!glass.reducedEffects && !glass._effectiveRealtime) wallpaperTex.scheduleUpdate(); }
        }
    }

    readonly property int _maxBlurIters: glass._effectiveRealtime ? 4 : 6
    readonly property int _blurIters: {
        if (!_blurActive) return 0;
        var r = glass.blurRadius;
        var iters;
        if (r <= 2) iters = 1;
        else if (r <= 4) iters = 2;
        else if (r <= 8) iters = 3;
        else if (r <= 16) iters = 4;
        else if (r <= 32) iters = 5;
        else iters = 6;
        return Math.min(iters, _maxBlurIters);
    }

    readonly property vector2d _uvOff: glass.active
        ? Qt.vector2d(glass._offX / Math.max(1, glass.wallpaperItem.width),
                      glass._offY / Math.max(1, glass.wallpaperItem.height))
        : Qt.vector2d(0, 0)
    readonly property vector2d _uvSc: glass.active
        ? Qt.vector2d(glass.width / Math.max(1, glass.wallpaperItem.width),
                      glass.height / Math.max(1, glass.wallpaperItem.height))
        : Qt.vector2d(1, 1)

    readonly property real _widgetW: Math.max(1, glass.width)
    readonly property real _widgetH: Math.max(1, glass.height)

    // --- Crop pass ---
    ShaderEffect {
        id: cropPass
        anchors.fill: parent
        visible: false
        fragmentShader: Qt.resolvedUrl("../shaders/crop.frag.qsb")
        property variant source: wallpaperTex
        property vector2d uvOffset: glass._uvOff
        property vector2d uvScale: glass._uvSc
    }
    ShaderEffectSource {
        id: cropTex
        anchors.fill: parent
        opacity: 0
        sourceItem: glass._blurActive ? cropPass : null
        live: glass._chainLive
        hideSource: true
        smooth: true
    }

    // --- Dual Kawase downsample pyramid (levels 1..6) ---
    ShaderEffect {
        id: down1
        anchors.fill: parent; visible: false
        fragmentShader: Qt.resolvedUrl("../shaders/kawase_down.frag.qsb")
        property variant source: cropTex
        property vector2d halfpixel: Qt.vector2d(0.5 / glass._widgetW, 0.5 / glass._widgetH)
    }
    ShaderEffectSource {
        id: down1Tex; anchors.fill: parent; opacity: 0
        sourceItem: glass._blurActive && glass.blurAlgorithm === 0 && glass._blurIters >= 1 ? down1 : null
        live: glass._chainLive; hideSource: true; smooth: true
        textureSize: Qt.size(Math.max(1, Math.round(glass._widgetW / 2)),
                             Math.max(1, Math.round(glass._widgetH / 2)))
    }

    ShaderEffect {
        id: down2
        anchors.fill: parent; visible: false
        fragmentShader: Qt.resolvedUrl("../shaders/kawase_down.frag.qsb")
        property variant source: down1Tex
        property vector2d halfpixel: Qt.vector2d(0.5 / Math.max(1, down1Tex.textureSize.width),
                                                 0.5 / Math.max(1, down1Tex.textureSize.height))
    }
    ShaderEffectSource {
        id: down2Tex; anchors.fill: parent; opacity: 0
        sourceItem: glass._blurActive && glass.blurAlgorithm === 0 && glass._blurIters >= 2 ? down2 : null
        live: glass._chainLive; hideSource: true; smooth: true
        textureSize: Qt.size(Math.max(1, Math.round(glass._widgetW / 4)),
                             Math.max(1, Math.round(glass._widgetH / 4)))
    }

    ShaderEffect {
        id: down3
        anchors.fill: parent; visible: false
        fragmentShader: Qt.resolvedUrl("../shaders/kawase_down.frag.qsb")
        property variant source: down2Tex
        property vector2d halfpixel: Qt.vector2d(0.5 / Math.max(1, down2Tex.textureSize.width),
                                                 0.5 / Math.max(1, down2Tex.textureSize.height))
    }
    ShaderEffectSource {
        id: down3Tex; anchors.fill: parent; opacity: 0
        sourceItem: glass._blurActive && glass.blurAlgorithm === 0 && glass._blurIters >= 3 ? down3 : null
        live: glass._chainLive; hideSource: true; smooth: true
        textureSize: Qt.size(Math.max(1, Math.round(glass._widgetW / 8)),
                             Math.max(1, Math.round(glass._widgetH / 8)))
    }

    ShaderEffect {
        id: down4
        anchors.fill: parent; visible: false
        fragmentShader: Qt.resolvedUrl("../shaders/kawase_down.frag.qsb")
        property variant source: down3Tex
        property vector2d halfpixel: Qt.vector2d(0.5 / Math.max(1, down3Tex.textureSize.width),
                                                 0.5 / Math.max(1, down3Tex.textureSize.height))
    }
    ShaderEffectSource {
        id: down4Tex; anchors.fill: parent; opacity: 0
        sourceItem: glass._blurActive && glass.blurAlgorithm === 0 && glass._blurIters >= 4 ? down4 : null
        live: glass._chainLive; hideSource: true; smooth: true
        textureSize: Qt.size(Math.max(1, Math.round(glass._widgetW / 16)),
                             Math.max(1, Math.round(glass._widgetH / 16)))
    }

    ShaderEffect {
        id: down5
        anchors.fill: parent; visible: false
        fragmentShader: Qt.resolvedUrl("../shaders/kawase_down.frag.qsb")
        property variant source: down4Tex
        property vector2d halfpixel: Qt.vector2d(0.5 / Math.max(1, down4Tex.textureSize.width),
                                                 0.5 / Math.max(1, down4Tex.textureSize.height))
    }
    ShaderEffectSource {
        id: down5Tex; anchors.fill: parent; opacity: 0
        sourceItem: glass._blurActive && glass.blurAlgorithm === 0 && glass._blurIters >= 5 ? down5 : null
        live: glass._chainLive; hideSource: true; smooth: true
        textureSize: Qt.size(Math.max(1, Math.round(glass._widgetW / 32)),
                             Math.max(1, Math.round(glass._widgetH / 32)))
    }

    ShaderEffect {
        id: down6
        anchors.fill: parent; visible: false
        fragmentShader: Qt.resolvedUrl("../shaders/kawase_down.frag.qsb")
        property variant source: down5Tex
        property vector2d halfpixel: Qt.vector2d(0.5 / Math.max(1, down5Tex.textureSize.width),
                                                 0.5 / Math.max(1, down5Tex.textureSize.height))
    }
    ShaderEffectSource {
        id: down6Tex; anchors.fill: parent; opacity: 0
        sourceItem: glass._blurActive && glass.blurAlgorithm === 0 && glass._blurIters >= 6 ? down6 : null
        live: glass._chainLive; hideSource: true; smooth: true
        textureSize: Qt.size(Math.max(1, Math.round(glass._widgetW / 64)),
                             Math.max(1, Math.round(glass._widgetH / 64)))
    }

    // --- Dual Kawase upsample pyramid (levels 6..1) ---
    ShaderEffect {
        id: up6
        anchors.fill: parent; visible: false
        fragmentShader: Qt.resolvedUrl("../shaders/kawase_up.frag.qsb")
        property variant source: down6Tex
        property vector2d halfpixel: Qt.vector2d(0.5 / Math.max(1, down5Tex.textureSize.width),
                                                 0.5 / Math.max(1, down5Tex.textureSize.height))
    }
    ShaderEffectSource {
        id: up6Tex; anchors.fill: parent; opacity: 0
        sourceItem: glass._blurActive && glass.blurAlgorithm === 0 && glass._blurIters >= 6 ? up6 : null
        live: glass._chainLive; hideSource: true; smooth: true
        textureSize: down5Tex.textureSize
    }

    ShaderEffect {
        id: up5
        anchors.fill: parent; visible: false
        fragmentShader: Qt.resolvedUrl("../shaders/kawase_up.frag.qsb")
        property variant source: glass._blurIters >= 6 ? up6Tex : down5Tex
        property vector2d halfpixel: Qt.vector2d(0.5 / Math.max(1, down4Tex.textureSize.width),
                                                 0.5 / Math.max(1, down4Tex.textureSize.height))
    }
    ShaderEffectSource {
        id: up5Tex; anchors.fill: parent; opacity: 0
        sourceItem: glass._blurActive && glass.blurAlgorithm === 0 && glass._blurIters >= 5 ? up5 : null
        live: glass._chainLive; hideSource: true; smooth: true
        textureSize: down4Tex.textureSize
    }

    ShaderEffect {
        id: up4
        anchors.fill: parent; visible: false
        fragmentShader: Qt.resolvedUrl("../shaders/kawase_up.frag.qsb")
        property variant source: glass._blurIters >= 5 ? up5Tex : down4Tex
        property vector2d halfpixel: Qt.vector2d(0.5 / Math.max(1, down3Tex.textureSize.width),
                                                 0.5 / Math.max(1, down3Tex.textureSize.height))
    }
    ShaderEffectSource {
        id: up4Tex; anchors.fill: parent; opacity: 0
        sourceItem: glass._blurActive && glass.blurAlgorithm === 0 && glass._blurIters >= 4 ? up4 : null
        live: glass._chainLive; hideSource: true; smooth: true
        textureSize: down3Tex.textureSize
    }

    ShaderEffect {
        id: up3
        anchors.fill: parent; visible: false
        fragmentShader: Qt.resolvedUrl("../shaders/kawase_up.frag.qsb")
        property variant source: glass._blurIters >= 4 ? up4Tex : down3Tex
        property vector2d halfpixel: Qt.vector2d(0.5 / Math.max(1, down2Tex.textureSize.width),
                                                 0.5 / Math.max(1, down2Tex.textureSize.height))
    }
    ShaderEffectSource {
        id: up3Tex; anchors.fill: parent; opacity: 0
        sourceItem: glass._blurActive && glass.blurAlgorithm === 0 && glass._blurIters >= 3 ? up3 : null
        live: glass._chainLive; hideSource: true; smooth: true
        textureSize: down2Tex.textureSize
    }

    ShaderEffect {
        id: up2
        anchors.fill: parent; visible: false
        fragmentShader: Qt.resolvedUrl("../shaders/kawase_up.frag.qsb")
        property variant source: glass._blurIters >= 3 ? up3Tex : down2Tex
        property vector2d halfpixel: Qt.vector2d(0.5 / Math.max(1, down1Tex.textureSize.width),
                                                 0.5 / Math.max(1, down1Tex.textureSize.height))
    }
    ShaderEffectSource {
        id: up2Tex; anchors.fill: parent; opacity: 0
        sourceItem: glass._blurActive && glass.blurAlgorithm === 0 && glass._blurIters >= 2 ? up2 : null
        live: glass._chainLive; hideSource: true; smooth: true
        textureSize: down1Tex.textureSize
    }

    ShaderEffect {
        id: up1
        anchors.fill: parent; visible: false
        fragmentShader: Qt.resolvedUrl("../shaders/kawase_up.frag.qsb")
        property variant source: glass._blurIters >= 2 ? up2Tex : down1Tex
        property vector2d halfpixel: Qt.vector2d(0.5 / glass._widgetW, 0.5 / glass._widgetH)
    }
    ShaderEffectSource {
        id: up1Tex; anchors.fill: parent; opacity: 0
        sourceItem: glass._blurActive && glass.blurAlgorithm === 0 ? up1 : null
        live: glass._chainLive; hideSource: true; smooth: true
        textureSize: Qt.size(Math.round(glass._widgetW), Math.round(glass._widgetH))
    }

    // --- Optional separable 13-tap Gaussian blur (1 = half-res balanced, 2 = full-res crisp) ---
    readonly property bool _isGaussian: glass.blurAlgorithm === 1 || glass.blurAlgorithm === 2
    readonly property bool _isFullResGauss: glass.blurAlgorithm === 2
    readonly property size _gaussWorkSize: glass._isFullResGauss
        ? Qt.size(Math.max(1, Math.round(glass._widgetW)), Math.max(1, Math.round(glass._widgetH)))
        : Qt.size(Math.max(1, Math.round(glass._widgetW / 2)), Math.max(1, Math.round(glass._widgetH / 2)))

    ShaderEffect {
        id: gaussianDown
        anchors.fill: parent; visible: false
        fragmentShader: Qt.resolvedUrl("../shaders/kawase_down.frag.qsb")
        property variant source: cropTex
        property vector2d halfpixel: Qt.vector2d(0.5 / glass._widgetW, 0.5 / glass._widgetH)
    }
    ShaderEffectSource {
        id: gaussianDownTex; anchors.fill: parent; opacity: 0
        sourceItem: glass._blurActive && glass.blurAlgorithm === 1 ? gaussianDown : null
        live: glass._chainLive; hideSource: true; smooth: true
        textureSize: glass._gaussWorkSize
    }
    ShaderEffect {
        id: gaussianH
        anchors.fill: parent; visible: false
        fragmentShader: Qt.resolvedUrl("../shaders/blur_h.frag.qsb")
        property variant source: glass._isFullResGauss ? cropTex : gaussianDownTex
        property real radiusPx: glass._isFullResGauss ? glass.blurRadius : (glass.blurRadius * 0.5)
        property vector2d sourceSizePx: Qt.vector2d(glass._gaussWorkSize.width, glass._gaussWorkSize.height)
    }
    ShaderEffectSource {
        id: gaussianHTex; anchors.fill: parent; opacity: 0
        sourceItem: glass._blurActive && glass._isGaussian ? gaussianH : null
        live: glass._chainLive; hideSource: true; smooth: true
        textureSize: glass._gaussWorkSize
    }
    ShaderEffect {
        id: gaussianV
        anchors.fill: parent; visible: false
        fragmentShader: Qt.resolvedUrl("../shaders/blur_v.frag.qsb")
        property variant source: gaussianHTex
        property real radiusPx: glass._isFullResGauss ? glass.blurRadius : (glass.blurRadius * 0.5)
        property vector2d sourceSizePx: Qt.vector2d(glass._gaussWorkSize.width, glass._gaussWorkSize.height)
    }
    ShaderEffectSource {
        id: gaussianVTex; anchors.fill: parent; opacity: 0
        sourceItem: glass._blurActive && glass._isGaussian ? gaussianV : null
        live: glass._chainLive; hideSource: true; smooth: true
        textureSize: glass._gaussWorkSize
    }

    // Soft floating elevation shadow behind the glass squircle.
    Rectangle {
        anchors.fill: parent
        radius: glass.cornerRadius
        color: Qt.rgba(0, 0, 0, 0.16)
        opacity: glass.reducedEffects ? 0.0 : 0.9
        layer.enabled: !glass.reducedEffects
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: Qt.rgba(0, 0, 0, 0.40)
            shadowBlur: 0.9
            shadowVerticalOffset: 10
        }
    }

    // --- Final Snell-on-a-dome + chromatic dispersion + color adjust + specular shader ---
    ShaderEffect {
        id: glassShader
        anchors.fill: parent
        visible: glass.active
        fragmentShader: Qt.resolvedUrl("../shaders/liquidglass.frag.qsb")

        property variant backdrop: glass._blurActive
            ? (glass._isGaussian ? gaussianVTex : up1Tex)
            : wallpaperTex
        property size size: Qt.size(glass._widgetW, glass._widgetH)
        property real radius: glass.cornerRadius
        property real roundness: glass.roundness
        property real refractThickness: glass.bevelWidth
        property real refractIOR: glass.refractIOR
        property real refractScale: glass.refractScale
        property real chromaStrength: glass.chromaStrength
        property vector4d tint: Qt.vector4d(glass.accentColor.r, glass.accentColor.g, glass.accentColor.b, glass.tintOpacity)
        property vector4d tintBottom: Qt.vector4d(0, 0, 0, 0)
        property vector2d mousePos: Qt.vector2d(glass._mouseU, glass._mouseV)
        property real mouseFade: glass._mouseFade
        property real specStrength: glass.specEnabled ? glass.specStrength : 0.0
        property vector4d overlayDarken: glass.overlayDarken
        property real brightness: glass.brightness
        property real saturation: glass.saturation
        property real contrast: glass.contrast
        property vector2d uvOffset: glass._blurActive ? Qt.vector2d(0, 0) : glass._uvOff
        property vector2d uvScale: glass._blurActive ? Qt.vector2d(1, 1) : glass._uvSc
    }

    // --- Fallback when wallpaper containment is unavailable (panels / plasmawindowed) ---
    Rectangle {
        id: fallback
        anchors.fill: parent
        visible: !glass.active
        color: glass.reducedEffects
            ? Qt.rgba(0.08, 0.10, 0.14, 0.65)
            : Qt.rgba(glass.accentColor.r * 0.25, glass.accentColor.g * 0.25, glass.accentColor.b * 0.25, glass.fallbackOpacity)
        radius: glass.cornerRadius
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.24)
    }
}
