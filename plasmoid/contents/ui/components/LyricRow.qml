// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 SurajHelloWorld
// High-craft, HarfBuzz-safe synchronized lyric row.
//   - Text.NativeRendering + native script font families for Hindi (Devanagari),
//     Punjabi (Gurmukhi), Urdu (Nastaliq/Naskh), Bengali, Tamil, Telugu, etc.
//     (fixes clipped matras, broken conjuncts & jumbled SDF glyphs!)
//   - Distance-field QtRendering + PreferNoHinting for crisp animated Latin scaling
//   - Soft diffused shadow (zero pixelated Text.Raised)
//   - Pixel-accurate contentWidth-aligned karaoke sweep weighted by character span
import QtQuick

Item {
    id: root
    property var lineData: ({})
    property double positionMs: -1
    property bool isActive: false
    property int distanceFromActive: 1
    property bool wordHighlightEnabled: true
    property bool showShadow: true
    property string fontFamily: ""
    property string devanagariFont: ""
    property string gurmukhiFont: ""
    property string urduFont: ""
    property int fontSize: 30
    property int fontWeight: Font.DemiBold
    property int textAlign: Text.AlignHCenter
    property color textColor: "#ffffff"
    property color dimColor: Qt.rgba(1.0, 1.0, 1.0, 0.36)
    property real inactiveOpacity: 0.48
    property bool reducedMotion: false

    signal clicked(var startMs)

    readonly property string rawText: String(lineData.text || "")
    readonly property bool isRtl: Boolean(lineData.isRtl)
    readonly property string script: {
        if (lineData.script) return String(lineData.script);
        if (root.isRtl) return "urdu";
        if (/[\u0900-\u097F]/.test(root.rawText)) return "devanagari";
        if (/[\u0A00-\u0A7F]/.test(root.rawText)) return "gurmukhi";
        if (/[\u0980-\u09FF\u0A80-\u0AFF\u0B00-\u0DFF]/.test(root.rawText)) return "indic";
        return "latin";
    }
    readonly property bool isComplexScript: root.script !== "latin"
    readonly property bool hasWords: Array.isArray(lineData.words) && lineData.words.length > 0
    readonly property bool isWrapped: baseText.lineCount > 1

    // Pick a dedicated native font for Indic/Urdu scripts so HarfBuzz never picks a broken fallback.
    readonly property string effectiveFontFamily: {
        if (root.script === "devanagari" && root.devanagariFont.length > 0) return root.devanagariFont;
        if (root.script === "gurmukhi" && root.gurmukhiFont.length > 0) return root.gurmukhiFont;
        if (root.script === "urdu" && root.urduFont.length > 0) return root.urduFont;
        return root.fontFamily;
    }

    // NativeRendering uses HarfBuzz/FreeType directly — crucial for crisp, un-jumbled Hindi/Urdu/Indic shaping!
    readonly property int effectiveRenderType: root.isComplexScript ? Text.NativeRendering : Text.QtRendering
    readonly property int effectiveHinting: root.isComplexScript ? Font.PreferDefaultHinting : Font.PreferNoHinting
    readonly property int effectiveWeight: root.isComplexScript
        ? (root.isActive ? Font.DemiBold : Font.Normal)
        : (root.isActive ? root.fontWeight : Font.Medium)

    readonly property string displayText: root.isRtl && root.rawText.length > 0
        ? ("\u200F" + root.rawText)
        : root.rawText

    readonly property real scriptLineHeight: {
        if (root.script === "urdu") return 1.72;
        if (root.script === "devanagari" || root.script === "gurmukhi" || root.script === "indic") return 1.44;
        return 1.18;
    }

    // Never apply negative letter-spacing to Devanagari, Gurmukhi, Arabic, or Urdu (breaks shaping!).
    readonly property real scriptTracking: root.isComplexScript ? 0.0 : (root.isActive ? -0.35 : -0.15)

    // Quantized word sweep state for wrapped Latin lyrics so StyledText never thrashes glyph shaping at 60-144 Hz.
    readonly property string wrappedKey: {
        if (!isActive || !hasWords || !wordHighlightEnabled || !isWrapped || isComplexScript) return "";
        var words = lineData.words;
        var parts = [];
        for (var i = 0; i < words.length; ++i) {
            var w = words[i];
            var q = 0;
            if (positionMs >= w.endMs) q = 10;
            else if (positionMs > w.beginMs) q = Math.round(((positionMs - w.beginMs) / Math.max(1, w.endMs - w.beginMs)) * 10);
            parts.push(q);
        }
        return parts.join(",");
    }

    function escapeHtml(s) {
        return String(s)
            .replace(/&/g, "&amp;")
            .replace(/</g, "&lt;")
            .replace(/>/g, "&gt;")
            .replace(/"/g, "&quot;")
            .replace(/'/g, "&#39;");
    }

    function hexWithAlpha(c, alpha) {
        var r = Math.round(c.r * 255).toString(16).padStart(2, "0");
        var g = Math.round(c.g * 255).toString(16).padStart(2, "0");
        var b = Math.round(c.b * 255).toString(16).padStart(2, "0");
        var a = Math.round(Math.max(0, Math.min(1, alpha)) * 255).toString(16).padStart(2, "0");
        return "#" + a + r + g + b;
    }

    readonly property string wrappedMarkup: {
        if (!root.wrappedKey) return "";
        var txt = root.rawText;
        var words = lineData.words;
        var steps = root.wrappedKey.split(",");
        var out = "";
        var cursor = 0;
        for (var i = 0; i < words.length; ++i) {
            var w = words[i];
            if (w.startChar > cursor) out += escapeHtml(txt.substring(cursor, w.startChar));
            var frac = Number(steps[i] || 0) / 10.0;
            var alpha = 0.36 + 0.64 * frac;
            var seg = txt.substring(w.startChar, w.endChar);
            out += '<font color="' + hexWithAlpha(root.textColor, alpha) + '">' + escapeHtml(seg) + '</font>';
            cursor = w.endChar;
        }
        if (cursor < txt.length) out += escapeHtml(txt.substring(cursor));
        return out;
    }

    // Character-weighted sweep progress so short words ("I") & long words ("beautifully") move naturally.
    readonly property real lineProgress: {
        if (!hasWords || !isActive || positionMs < 0) return 0.0;
        var words = lineData.words;
        var totalChars = Math.max(1, root.rawText.length);
        var last = words[words.length - 1];
        if (positionMs >= last.endMs) return 1.0;
        for (var i = 0; i < words.length; ++i) {
            var w = words[i];
            if (positionMs < w.beginMs) return Math.max(0, Math.min(1, w.startChar / totalChars));
            if (positionMs <= w.endMs) {
                var frac = (positionMs - w.beginMs) / Math.max(1, w.endMs - w.beginMs);
                var charPos = w.startChar + frac * Math.max(1, w.endChar - w.startChar);
                return Math.max(0, Math.min(1, charPos / totalChars));
            }
        }
        return 1.0;
    }

    readonly property real renderedWidth: Math.min(baseText.width, Math.max(1, baseText.contentWidth))
    readonly property real renderedLeft: {
        if (root.textAlign === Text.AlignLeft) return baseText.x;
        if (root.textAlign === Text.AlignRight) return baseText.x + (baseText.width - root.renderedWidth);
        return baseText.x + (baseText.width - root.renderedWidth) * 0.5;
    }

    // Use crisp full-line cross-fade for complex Indic/RTL scripts if clip-sweeping would slice mid-matra;
    // keep silky clip sweep for Latin single-line word-synced tracks (and RTL/Indic when single-line word-synced).
    readonly property bool useClipSweep: root.isActive && root.hasWords && root.wordHighlightEnabled && !root.isWrapped && !root.isComplexScript
    readonly property bool useWrappedMarkup: root.wrappedKey.length > 0

    implicitWidth: parent ? parent.width : 500
    implicitHeight: Math.max(baseText.implicitHeight + 14, root.fontSize * root.scriptLineHeight + 12)

    opacity: isActive ? 1.0 : (distanceFromActive === 1 ? root.inactiveOpacity : (distanceFromActive === 2 ? root.inactiveOpacity * 0.58 : root.inactiveOpacity * 0.30))
    // Avoid fractional scale on NativeRendering complex scripts so FreeType/HarfBuzz stays razor-sharp!
    scale: (isActive || root.isComplexScript) ? 1.0 : (distanceFromActive === 1 ? 0.94 : 0.90)
    transformOrigin: textAlign === Text.AlignLeft ? Item.Left
                    : textAlign === Text.AlignRight ? Item.Right : Item.Center

    Behavior on opacity { enabled: !root.reducedMotion; NumberAnimation { duration: 400; easing.type: Easing.OutQuint } }
    Behavior on scale { enabled: !root.reducedMotion; NumberAnimation { duration: 440; easing.type: Easing.OutQuint } }

    // Soft diffused drop shadow layer (clean, never pixelated like Text.Raised).
    Text {
        visible: root.showShadow && root.rawText.length > 0
        x: baseText.x
        y: baseText.y + 1.5
        width: baseText.width
        height: baseText.height
        text: root.displayText
        textFormat: Text.PlainText
        wrapMode: Text.WordWrap
        horizontalAlignment: root.textAlign
        lineHeight: root.scriptLineHeight
        color: Qt.rgba(0, 0, 0, root.isActive ? 0.38 : 0.22)
        font: baseText.font
        renderType: root.effectiveRenderType
    }

    // Base text (PlainText preserves HarfBuzz shaping for Devanagari, Gurmukhi & Urdu).
    Text {
        id: baseText
        anchors {
            left: parent.left
            right: parent.right
            verticalCenter: parent.verticalCenter
            leftMargin: 10
            rightMargin: 10
        }
        text: root.useWrappedMarkup ? root.wrappedMarkup : root.displayText
        textFormat: root.useWrappedMarkup ? Text.StyledText : Text.PlainText
        wrapMode: Text.WordWrap
        horizontalAlignment: root.textAlign
        lineHeight: root.scriptLineHeight
        color: (root.isActive && !root.useClipSweep && !root.useWrappedMarkup) ? root.textColor : root.dimColor
        font.family: root.effectiveFontFamily
        font.pixelSize: root.fontSize
        font.weight: root.effectiveWeight
        font.letterSpacing: root.scriptTracking
        font.hintingPreference: root.effectiveHinting
        renderType: root.effectiveRenderType
        Behavior on color { enabled: !root.reducedMotion; ColorAnimation { duration: 260; easing.type: Easing.OutCubic } }
    }

    // Pixel-accurate progressive dual-layer clipped sweep for single-line Latin word-synced lyrics.
    Item {
        id: sweepClip
        visible: root.useClipSweep
        clip: true
        anchors { top: baseText.top; bottom: baseText.bottom }
        x: root.renderedLeft
        width: Math.max(0, root.renderedWidth * root.lineProgress)

        Text {
            x: baseText.x - sweepClip.x
            width: baseText.width
            height: baseText.height
            text: root.displayText
            textFormat: Text.PlainText
            wrapMode: Text.WordWrap
            horizontalAlignment: root.textAlign
            lineHeight: root.scriptLineHeight
            color: root.textColor
            font: baseText.font
            renderType: root.effectiveRenderType
        }
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: lineData.startMs >= 0 ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: if (lineData.startMs >= 0) root.clicked(lineData.startMs)
    }
}
