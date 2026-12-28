// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 SurajHelloWorld
// Single visual word renderer with Apple Music Sing-inspired physics:
//   - Sub-word syllable timing support (no fake spaces between syllables)
//   - 3-layer soft-edge progressive fill on Latin (zero harsh knife-edge wipe)
//   - Whole-word HarfBuzz-safe luminosity fill on Hindi/Punjabi/Urdu/Indic
//   - Subtle micro-lift & plush breath swell scaled by note duration
//   - Optional active-word halo bloom (active ONLY on the currently singing word)
import QtQuick
import QtQuick.Effects

Item {
    id: tok

    property var wordGroup: ({ text: "", beginMs: 0, endMs: 0, segs: [] })
    property double positionMs: -1
    property bool isActiveLine: false
    property bool isComplexScript: false
    property bool isRtl: false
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
    property color dimColor: Qt.rgba(1.0, 1.0, 1.0, 0.34)
    property color accentColor: "#ffffff"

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

    // Soft bell curve peaking mid-word (0 at start/end, 1 in middle)
    readonly property real bell: Math.sin(tok.fillFrac * Math.PI)
    readonly property real sustainBoost: Math.min(1.45, Math.max(0.85, tok.wDur / 520.0))

    // Tasteful micro-lift & subtle breath swell (disabled in Editorial Fade / reducedMotion)
    readonly property real liftOffsetY: {
        if (!tok.isActiveLine || !tok.liftEnabled || tok.reducedMotion || tok.animStyle === 1) return 0.0;
        if (tok.isSinging) return -2.2 * tok.sustainBoost * tok.bell;
        if (tok.isSung) return -0.4;
        return 0.0;
    }

    readonly property real wordScale: {
        if (!tok.isActiveLine || tok.isComplexScript || !tok.liftEnabled || tok.reducedMotion || tok.animStyle === 1) return 1.0;
        if (tok.isSinging) return 1.0 + 0.032 * tok.sustainBoost * tok.bell;
        return 1.0;
    }

    // Active filled color (Style 2 adds a delicate luminous accent tint while singing)
    readonly property color filledColor: {
        if (tok.animStyle === 2 && tok.isSinging) {
            return Qt.tint(tok.textColor, Qt.rgba(tok.accentColor.r, tok.accentColor.g, tok.accentColor.b, 0.32));
        }
        return tok.textColor;
    }

    // Blend dim -> filled smoothly for Editorial Fade or complex Indic/RTL scripts
    readonly property color blendedColor: {
        var f = tok.fillFrac;
        var e = f * f * (3.0 - 2.0 * f); // smoothstep
        return Qt.rgba(
            tok.dimColor.r + (tok.filledColor.r - tok.dimColor.r) * e,
            tok.dimColor.g + (tok.filledColor.g - tok.dimColor.g) * e,
            tok.dimColor.b + (tok.filledColor.b - tok.dimColor.b) * e,
            tok.dimColor.a + (tok.filledColor.a - tok.dimColor.a) * e
        );
    }

    readonly property bool useProgressiveWipe: tok.isActiveLine && !tok.isComplexScript && tok.animStyle !== 1
    readonly property real fillWidthPx: Math.max(0, baseGlyph.contentWidth * tok.fillFrac)
    readonly property real featherPx: 11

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
        Behavior on y { enabled: !tok.reducedMotion && !tok.isSinging; NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }

        // Soft diffused shadow (zero pixelated outline)
        Text {
            visible: tok.showShadow && tok.wordText.length > 0
            x: 0
            y: 1.5
            text: tok.wordText
            textFormat: Text.PlainText
            color: Qt.rgba(0, 0, 0, tok.isSinging ? 0.42 : (tok.isSung ? 0.34 : 0.18))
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
            opacity: (tok.animStyle === 2 ? 0.46 : 0.30) * tok.bell
            font: baseGlyph.font
            lineHeight: tok.lineHeight
            renderType: tok.renderType
            layer.enabled: visible
            layer.effect: MultiEffect {
                blurEnabled: true
                blur: 0.65
                blurMax: 16
            }
        }

        // Base word (dim during progressive wipe; smoothly interpolated during Editorial Fade / Indic / RTL)
        Text {
            id: baseGlyph
            text: tok.wordText
            textFormat: Text.PlainText
            color: tok.useProgressiveWipe ? tok.dimColor : (tok.isActiveLine ? tok.blendedColor : tok.dimColor)
            font.family: tok.fontFamily
            font.pixelSize: tok.fontSize
            font.weight: tok.fontWeight
            font.italic: tok.fontItalic
            font.letterSpacing: tok.letterSpacing
            font.hintingPreference: tok.hintingPreference
            lineHeight: tok.lineHeight
            renderType: tok.renderType
        }

        // Soft-edge feather lead sliver (eliminates harsh rectangular wipe edge!)
        Item {
            visible: tok.useProgressiveWipe && tok.isSinging
            clip: true
            x: 0
            y: 0
            height: baseGlyph.height
            width: Math.min(baseGlyph.width, tok.fillWidthPx + tok.featherPx)

            Text {
                text: tok.wordText
                textFormat: Text.PlainText
                color: Qt.rgba(tok.filledColor.r, tok.filledColor.g, tok.filledColor.b, 0.62)
                font: baseGlyph.font
                lineHeight: tok.lineHeight
                renderType: tok.renderType
            }
        }

        // Crisp filled word sweep
        Item {
            visible: tok.useProgressiveWipe && tok.fillFrac > 0.0
            clip: true
            x: 0
            y: 0
            height: baseGlyph.height
            width: tok.isSung ? baseGlyph.width : Math.min(baseGlyph.width, tok.fillWidthPx)

            Text {
                text: tok.wordText
                textFormat: Text.PlainText
                color: tok.filledColor
                font: baseGlyph.font
                lineHeight: tok.lineHeight
                renderType: tok.renderType
            }
        }
    }
}
