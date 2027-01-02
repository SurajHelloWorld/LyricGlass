// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 SurajHelloWorld
// Single visual word renderer modeled on Apple Music Sing & AMLL:
//   - Sub-word syllable timing support (no fake spaces between syllables)
//   - Pixel-accurate GPU smoothstep gradient sweep shader (word_sweep.frag.qsb)
//     for BOTH LTR (English/Hindi/Punjabi) and RTL (Urdu) — zero harsh clip edge
//   - HarfBuzz shapes the word ONCE into the texture (never splits ligatures!)
//   - AMLL-style ease-out float (-0.06em) + asymmetric emphasis swell + halo bloom
//   - Graceful whole-word cross-fade fallback for Editorial Fade / reducedEffects
import QtQuick
import QtQuick.Effects

Item {
    id: tok

    property var wordGroup: ({ text: "", beginMs: 0, endMs: 0, segs: [] })
    property double positionMs: -1
    property bool isActiveLine: false
    property bool isComplexScript: false
    property bool isRtl: false
    property bool isLastWord: false
    property int animStyle: 0            // 0 = Apple Sing Fluid, 1 = Editorial Fade, 2 = Luminous Sweep
    property bool liftEnabled: true
    property bool glowEnabled: true
    property bool showShadow: true
    property bool reducedMotion: false
    property bool reducedEffects: false

    property string fontFamily: ""
    property int fontSize: 32
    property int fontWeight: Font.DemiBold
    property bool fontItalic: false
    property real letterSpacing: 0
    property int renderType: Text.QtRendering
    property int hintingPreference: Font.PreferNoHinting
    property real lineHeight: 1.18
    property color textColor: "#ffffff"
    property color dimColor: Qt.rgba(1.0, 1.0, 1.0, 0.48)
    property color accentColor: "#5cd6d0"

    signal clicked(var beginMs)

    readonly property string wordText: String(wordGroup.text || "")
    readonly property double wBegin: Number(wordGroup.beginMs || 0)
    readonly property double wEnd: Math.max(wBegin + 1, Number(wordGroup.endMs || (wBegin + 300)))
    readonly property double wDur: wEnd - wBegin

    // Exact sub-word syllable-weighted fill fraction (0..1)
    readonly property real fillFrac: {
        if (!tok.isActiveLine || tok.positionMs < 0) return 0.0;
        if (tok.positionMs <= tok.wBegin) return 0.0;
        if (tok.positionMs >= tok.wEnd) return 1.0;
        var segs = wordGroup.segs;
        if (Array.isArray(segs) && segs.length > 0) {
            for (var i = 0; i < segs.length; ++i) {
                var s = segs[i];
                if (tok.positionMs < s.beginMs) return Math.max(0, Math.min(1, s.startFrac));
                if (tok.positionMs <= s.endMs) {
                    var f = (tok.positionMs - s.beginMs) / Math.max(1, s.endMs - s.beginMs);
                    return Math.max(0, Math.min(1, s.startFrac + f * (s.endFrac - s.startFrac)));
                }
            }
            return 1.0;
        }
        return Math.max(0, Math.min(1, (tok.positionMs - tok.wBegin) / Math.max(1, tok.wDur)));
    }

    readonly property bool isSinging: tok.isActiveLine && tok.fillFrac > 0.0 && tok.fillFrac < 1.0
    readonly property bool isSung: tok.isActiveLine && tok.fillFrac >= 1.0

    // AMLL asymmetric emphasis curve: fast attack (0..0.42), smooth slow release (0.42..1.0)
    readonly property real empCurve: {
        var x = tok.fillFrac;
        if (x <= 0.0 || x >= 1.0) return 0.0;
        if (x < 0.42) {
            var a = x / 0.42;
            return 1.0 - Math.pow(1.0 - a, 2.4); // ease-out attack
        }
        var b = (x - 0.42) / 0.58;
        return Math.pow(1.0 - b, 1.8); // silky decay
    }

    // Longer notes & line-ending words get slightly richer float/swell (capped tastefully)
    readonly property real sustainBoost: Math.min(1.45, Math.max(0.85, tok.wDur / 520.0)) * (tok.isLastWord ? 1.15 : 1.0)

    // AMLL ease-out float: rises gently (-0.06em) as sung, stays buoyed slightly on the line
    readonly property real liftOffsetY: {
        if (!tok.isActiveLine || !tok.liftEnabled || tok.reducedMotion || tok.animStyle === 1) return 0.0;
        var maxUp = Math.max(1.8, tok.fontSize * 0.068) * tok.sustainBoost;
        if (tok.isSinging) {
            var e = 1.0 - Math.pow(1.0 - tok.fillFrac, 2.2);
            return -maxUp * e;
        }
        if (tok.isSung) return -maxUp * 0.35;
        return 0.0;
    }

    readonly property real wordScale: {
        if (!tok.isActiveLine || tok.isComplexScript || !tok.liftEnabled || tok.reducedMotion || tok.animStyle === 1) return 1.0;
        if (tok.isSinging) return 1.0 + 0.036 * tok.sustainBoost * tok.empCurve;
        return 1.0;
    }

    readonly property real unsungAlpha: Math.max(0.32, Math.min(0.75, tok.dimColor.a))

    // Use GPU gradient shader whenever word sweeping is enabled and effects aren't disabled.
    readonly property bool useShaderSweep: tok.isActiveLine && !tok.reducedEffects && tok.animStyle !== 1

    // Soft gradient edge width = 0.50 * height (matches AMLL wordFadeWidth = 0.5),
    // expressed as a fraction of word width.
    readonly property real sweepFadeFrac: {
        var w = Math.max(12.0, baseGlyph.width);
        var h = Math.max(12.0, baseGlyph.height);
        return Math.max(0.20, Math.min(0.60, (h * 0.50) / w));
    }

    // Fallback color blend for Editorial Fade or reducedEffects mode
    readonly property color blendedColor: {
        var f = tok.fillFrac;
        var e = f * f * (3.0 - 2.0 * f);
        var a = tok.unsungAlpha + (1.0 - tok.unsungAlpha) * e;
        var target = (tok.animStyle === 2 && tok.isSinging)
            ? Qt.tint(tok.textColor, Qt.rgba(tok.accentColor.r, tok.accentColor.g, tok.accentColor.b, 0.34))
            : tok.textColor;
        return Qt.rgba(target.r, target.g, target.b, a);
    }

    implicitWidth: Math.ceil(baseGlyph.implicitWidth)
    implicitHeight: Math.ceil(baseGlyph.implicitHeight)
    width: implicitWidth
    height: implicitHeight

    Item {
        id: visualContainer
        anchors.fill: parent
        transformOrigin: Item.Center
        y: tok.liftOffsetY
        scale: tok.wordScale
        Behavior on y { enabled: !tok.reducedMotion && !tok.isSinging; NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }

        // Soft diffused shadow (keeps contrast high on bright wallpapers without ugly outline)
        Text {
            visible: tok.showShadow && tok.wordText.length > 0
            x: 0
            y: 1.5
            text: tok.wordText
            textFormat: Text.PlainText
            color: Qt.rgba(0, 0, 0, tok.isSinging ? 0.44 : (tok.isSung ? 0.36 : 0.24))
            font: baseGlyph.font
            lineHeight: tok.lineHeight
            renderType: tok.renderType
        }

        // Delicate halo bloom — ONLY active on the 1 currently singing word (near-zero GPU cost!)
        Text {
            id: glowGlyph
            visible: tok.glowEnabled && !tok.reducedEffects && tok.animStyle !== 1 && tok.isSinging
            anchors.fill: baseGlyph
            text: tok.wordText
            textFormat: Text.PlainText
            color: tok.animStyle === 2 ? tok.accentColor : tok.textColor
            opacity: (tok.animStyle === 2 ? 0.48 : 0.34) * tok.empCurve
            font: baseGlyph.font
            lineHeight: tok.lineHeight
            renderType: tok.renderType
            layer.enabled: visible
            layer.effect: MultiEffect {
                blurEnabled: true
                blur: 0.72
                blurMax: 18
            }
        }

        // HarfBuzz-shaped source glyph (hidden by wordTexSource.hideSource when shader sweep runs)
        Text {
            id: baseGlyph
            text: tok.wordText
            textFormat: Text.PlainText
            color: tok.useShaderSweep ? tok.textColor : (tok.isActiveLine ? tok.blendedColor : tok.dimColor)
            font.family: tok.fontFamily
            font.pixelSize: tok.fontSize
            font.weight: tok.fontWeight
            font.italic: tok.fontItalic
            font.letterSpacing: tok.letterSpacing
            font.hintingPreference: tok.hintingPreference
            lineHeight: tok.lineHeight
            renderType: tok.renderType
            visible: true
        }

        // CRITICAL: opacity: 0 (NOT visible: false!), otherwise Qt 6 skips updatePaintNode()
        // and leaves wordTex blank while baseGlyph stays drawn solid white!
        ShaderEffectSource {
            id: wordTexSource
            anchors.fill: baseGlyph
            opacity: 0
            visible: true
            sourceItem: tok.useShaderSweep ? baseGlyph : null
            live: tok.useShaderSweep
            smooth: true
            mipmap: false
            hideSource: tok.useShaderSweep
            textureMirroring: ShaderEffectSource.MirrorVertically
            onSourceItemChanged: if (sourceItem) scheduleUpdate()
            onWidthChanged: if (sourceItem) scheduleUpdate()
            onHeightChanged: if (sourceItem) scheduleUpdate()
        }

        // Pixel-accurate AMLL smoothstep sweep (works seamlessly on LTR & RTL Urdu + Indic!)
        ShaderEffect {
            id: sweepEffect
            visible: tok.useShaderSweep
            anchors.fill: baseGlyph
            blending: true

            property variant wordTex: wordTexSource
            property real progress: tok.fillFrac
            property real fadeFrac: tok.sweepFadeFrac
            property real dimAlpha: tok.unsungAlpha
            property real rtl: tok.isRtl ? 1.0 : 0.0
            property real glowBoost: (tok.glowEnabled && tok.animStyle !== 1) ? 0.45 : 0.0
            property real tintMix: tok.animStyle === 2 ? 0.38 : 0.0
            property color accentColor: tok.accentColor

            fragmentShader: Qt.resolvedUrl("../shaders/word_sweep.frag.qsb")
        }

        // Subtle hover highlight when pointing at an individually seekable word
        Rectangle {
            anchors.fill: baseGlyph
            anchors.margins: -3
            radius: 6
            color: Qt.rgba(tok.textColor.r, tok.textColor.g, tok.textColor.b, 0.14)
            visible: wordMouse.containsMouse && tok.isActiveLine && tok.wBegin >= 0
            z: -1
        }
    }

    MouseArea {
        id: wordMouse
        anchors.fill: parent
        anchors.margins: -2
        enabled: tok.isActiveLine && tok.wBegin >= 0
        hoverEnabled: true
        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: if (tok.wBegin >= 0) tok.clicked(tok.wBegin)
    }
}
