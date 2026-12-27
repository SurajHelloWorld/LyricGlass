// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 SurajHelloWorld
// Crisp, HarfBuzz-safe, Apple-Music-grade synchronized lyric row.
//   - Soft diffused shadow (replaces ugly pixelated Text.Raised)
//   - Qt distance-field rendering (PreferNoHinting) for silky scaled animations
//   - Per-script typography (Latin tight tracking, Devanagari/Gurmukhi tall lineHeight,
//     Urdu/Arabic Nastaliq lineHeight + RTL bidi direction)
//   - Pixel-accurate contentWidth-aligned karaoke sweep weighted by word character span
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
    property int fontSize: 30
    property int fontWeight: Font.DemiBold
    property int textAlign: Text.AlignHCenter
    property color textColor: "#ffffff"
    property color dimColor: Qt.rgba(1.0, 1.0, 1.0, 0.36)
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

    // Add a subtle RTL mark when displaying RTL text so mixed punctuation stays on the correct side.
    readonly property string displayText: root.isRtl && root.rawText.length > 0
        ? ("\u200F" + root.rawText)
        : root.rawText

    readonly property real scriptLineHeight: {
        if (root.script === "urdu") return 1.62;
        if (root.script === "devanagari" || root.script === "gurmukhi" || root.script === "indic") return 1.38;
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
            if (w.startChar > cursor) {
                out += escapeHtml(txt.substring(cursor, w.startChar));
            }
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
            if (positionMs < w.beginMs) {
                return Math.max(0, Math.min(1, w.startChar / totalChars));
            }
            if (positionMs <= w.endMs) {
                var frac = (positionMs - w.beginMs) / Math.max(1, w.endMs - w.beginMs);
                var charPos = w.startChar + frac * Math.max(1, w.endChar - w.startChar);
                return Math.max(0, Math.min(1, charPos / totalChars));
            }
        }
        return 1.0;
    }

    // Exact rendered horizontal pixel span of the text inside baseText (fixes centered blank-space sweep!)
    readonly property real renderedWidth: Math.min(baseText.width, Math.max(1, baseText.contentWidth))
    readonly property real renderedLeft: {
        if (root.textAlign === Text.AlignLeft) return baseText.x;
        if (root.textAlign === Text.AlignRight) return baseText.x + (baseText.width - root.renderedWidth);
        return baseText.x + (baseText.width - root.renderedWidth) * 0.5;
    }

    readonly property bool useClipSweep: root.isActive && root.hasWords && root.wordHighlightEnabled && !root.isWrapped
    readonly property bool useWrappedMarkup: root.wrappedKey.length > 0

    implicitWidth: parent ? parent.width : 500
    implicitHeight: Math.max(baseText.implicitHeight + 14, root.fontSize * root.scriptLineHeight + 12)

    opacity: isActive ? 1.0 : (distanceFromActive === 1 ? 0.50 : (distanceFromActive === 2 ? 0.28 : 0.14))
    scale: isActive ? 1.0 : (distanceFromActive === 1 ? 0.94 : 0.90)
    transformOrigin: textAlign === Text.AlignLeft ? Item.Left
                    : textAlign === Text.AlignRight ? Item.Right : Item.Center

    Behavior on opacity { enabled: !root.reducedMotion; NumberAnimation { duration: 420; easing.type: Easing.OutQuint } }
    Behavior on scale { enabled: !root.reducedMotion; NumberAnimation { duration: 460; easing.type: Easing.OutQuint } }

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
        color: Qt.rgba(0, 0, 0, root.isActive ? 0.34 : 0.20)
        font: baseText.font
        renderType: Text.QtRendering
    }

    // Base text (PlainText by default — preserves HarfBuzz shaping for Devanagari, Gurmukhi & Urdu).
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
        font.family: root.fontFamily
        font.pixelSize: root.fontSize
        font.weight: root.isActive ? root.fontWeight : Font.Medium
        font.letterSpacing: root.scriptTracking
        font.hintingPreference: Font.PreferNoHinting
        renderType: Text.QtRendering
        Behavior on color { enabled: !root.reducedMotion; ColorAnimation { duration: 280; easing.type: Easing.OutCubic } }
    }

    // Pixel-accurate progressive dual-layer clipped sweep for single-line word-synced lyrics (LTR & RTL).
    Item {
        id: sweepClip
        visible: root.useClipSweep
        clip: true
        anchors { top: baseText.top; bottom: baseText.bottom }
        x: root.isRtl
            ? (root.renderedLeft + root.renderedWidth * (1.0 - root.lineProgress))
            : root.renderedLeft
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
            renderType: Text.QtRendering
        }
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: lineData.startMs >= 0 ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: if (lineData.startMs >= 0) root.clicked(lineData.startMs)
    }
}
