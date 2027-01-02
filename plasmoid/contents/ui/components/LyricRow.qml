// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 SurajHelloWorld
// High-craft, HarfBuzz-safe synchronized lyric row with true per-word
// Apple Music Sing rendering (via WordToken.qml):
//   - Groups TTML syllable spans into seamless visual words (no fake spaces!)
//   - Wraps words into Left / Center / Right aligned Rows (LTR & RTL Urdu!)
//   - Soft depth-of-field blur on distant Latin lines (keeps Indic/Urdu crisp)
//   - Never fabricates word timings when only line-level LRC / plain text exists
import QtQuick
import QtQuick.Effects

Item {
    id: root
    property var lineData: ({})
    property double positionMs: -1
    property bool isActive: false
    property int distanceFromActive: 1
    property bool wordHighlightEnabled: true
    property int wordAnimStyle: 0            // 0 = Apple Sing Fluid, 1 = Editorial Fade, 2 = Luminous Sweep
    property bool activeWordLift: true
    property bool activeWordGlow: true
    property bool inactiveDepthBlur: true
    property bool showShadow: true
    property string fontFamily: ""
    property bool fontItalic: false
    property real customLetterSpacing: -0.3
    property string devanagariFont: ""
    property string gurmukhiFont: ""
    property string urduFont: ""
    property int fontSize: 30
    property int fontWeight: Font.DemiBold
    property int textAlign: Text.AlignHCenter
    property color textColor: "#ffffff"
    property color dimColor: Qt.rgba(1.0, 1.0, 1.0, 0.34)
    property color accentColor: "#ffffff"
    property real inactiveOpacity: 0.44
    property bool reducedMotion: false
    property bool reducedEffects: false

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
    readonly property bool hasWords: Boolean(lineData && lineData.words && lineData.words.length > 0)

    // Use rich per-word WordToken flow whenever word timestamps exist & are enabled
    readonly property bool useWordTokens: root.hasWords && root.wordHighlightEnabled && root.isActive && root.wordGroups.length > 0

    readonly property string effectiveFontFamily: {
        if (root.script === "devanagari" && root.devanagariFont.length > 0) return root.devanagariFont;
        if (root.script === "gurmukhi" && root.gurmukhiFont.length > 0) return root.gurmukhiFont;
        if (root.script === "urdu" && root.urduFont.length > 0) return root.urduFont;
        return root.fontFamily;
    }

    readonly property int effectiveRenderType: root.isComplexScript ? Text.NativeRendering : Text.QtRendering
    readonly property int effectiveHinting: root.isComplexScript ? Font.PreferDefaultHinting : Font.PreferNoHinting
    readonly property int effectiveWeight: root.isComplexScript
        ? (root.isActive ? Font.DemiBold : Font.Normal)
        : (root.isActive ? root.fontWeight : Font.Medium)
    readonly property bool effectiveItalic: root.isComplexScript ? false : root.fontItalic

    readonly property string displayText: root.isRtl && root.rawText.length > 0
        ? ("\u200F" + root.rawText)
        : root.rawText

    readonly property real scriptLineHeight: {
        if (root.script === "urdu") return 1.72;
        if (root.script === "devanagari" || root.script === "gurmukhi" || root.script === "indic") return 1.44;
        return 1.18;
    }

    // Never apply non-zero letter-spacing to Devanagari, Gurmukhi, Arabic, or Urdu (breaks shaping!).
    readonly property real scriptTracking: root.isComplexScript ? 0.0 : root.customLetterSpacing

    // Merge consecutive TTML syllable spans with NO whitespace between them into seamless visual words.
    readonly property var wordGroups: {
        if (!root.hasWords || !root.rawText) return [];
        var txt = root.rawText;
        var words = lineData.words;
        var groups = [];
        var cur = null;
        var prevEndChar = -1;

        for (var i = 0; i < words.length; ++i) {
            var w = words[i];
            var s = Math.max(0, Math.min(txt.length, Number(w.startChar || 0)));
            var e = Math.max(s, Math.min(txt.length, Number(w.endChar || s)));
            if (e <= s) continue;
            var rawPiece = txt.substring(s, e);
            var trimPiece = rawPiece.trim();
            if (!trimPiece) { prevEndChar = e; continue; }

            var leadWs = rawPiece.length - rawPiece.replace(/^\s+/, "").length;
            var trailWs = rawPiece.length - rawPiece.replace(/\s+$/, "").length;
            var realS = s + leadWs;
            var realE = e - trailWs;
            if (realE <= realS) continue;

            var gap = (prevEndChar >= 0 && realS > prevEndChar) ? txt.substring(prevEndChar, realS) : "";
            var joinsPrev = cur !== null && prevEndChar >= 0 && (gap.length === 0 || !/\s/.test(gap));

            var wb = Number(w.beginMs || 0);
            var we = Math.max(wb + 1, Number(w.endMs || (wb + 300)));

            if (joinsPrev) {
                var newText = txt.substring(cur.startChar, realE);
                cur.text = newText;
                cur.endChar = realE;
                cur.endMs = Math.max(cur.endMs, we);
                cur._rawSegs.push({ s: realS - cur.startChar, e: realE - cur.startChar, beginMs: wb, endMs: we });
            } else {
                cur = {
                    text: txt.substring(realS, realE),
                    startChar: realS,
                    endChar: realE,
                    beginMs: wb,
                    endMs: we,
                    _rawSegs: [{ s: 0, e: realE - realS, beginMs: wb, endMs: we }]
                };
                groups.push(cur);
            }
            prevEndChar = e;
        }

        // Convert raw char spans inside each word into normalized [0..1] syllable fill fractions.
        for (var g = 0; g < groups.length; ++g) {
            var grp = groups[g];
            var totalLen = Math.max(1, grp.text.length);
            var segs = [];
            for (var k = 0; k < grp._rawSegs.length; ++k) {
                var rs = grp._rawSegs[k];
                segs.push({
                    beginMs: rs.beginMs,
                    endMs: rs.endMs,
                    startFrac: Math.max(0, Math.min(1, rs.s / totalLen)),
                    endFrac: Math.max(0, Math.min(1, rs.e / totalLen))
                });
            }
            grp.segs = segs;
            delete grp._rawSegs;
        }
        return groups;
    }

    FontMetrics {
        id: fm
        font.family: root.effectiveFontFamily
        font.pixelSize: root.fontSize
        font.weight: root.effectiveWeight
        font.italic: root.effectiveItalic
        font.letterSpacing: root.scriptTracking
    }

    readonly property real wordSpacePx: Math.max(Math.round(root.fontSize * (root.isComplexScript ? 0.30 : 0.25)), Math.round(fm.advanceWidth(" ")))

    // Greedy line wrapper producing perfectly aligned Row arrays (fixes Flow centering & RTL order!).
    readonly property var wrappedRows: {
        if (!root.useWordTokens) return [];
        var maxW = Math.max(140, root.width - 20);
        var rows = [];
        var curRow = [];
        var curW = 0;
        var sp = root.wordSpacePx;
        for (var i = 0; i < root.wordGroups.length; ++i) {
            var wg = root.wordGroups[i];
            var wPx = Math.ceil(fm.advanceWidth(wg.text)) + 4;
            if (curRow.length > 0 && curW + sp + wPx > maxW) {
                rows.push(curRow);
                curRow = [wg];
                curW = wPx;
            } else {
                curW += (curRow.length > 0 ? sp : 0) + wPx;
                curRow.push(wg);
            }
        }
        if (curRow.length > 0) rows.push(curRow);
        return rows;
    }

    readonly property real depthBlurAmount: {
        if (root.isActive || !root.inactiveDepthBlur || root.reducedEffects || root.isComplexScript) return 0.0;
        if (root.distanceFromActive <= 1) return 0.0;
        return Math.min(0.38, (root.distanceFromActive - 1) * 0.17);
    }

    implicitWidth: parent ? parent.width : 500
    implicitHeight: Math.max(
        plainText.implicitHeight + 14,
        root.useWordTokens ? (wordRowsCol.implicitHeight + 14) : 0,
        root.fontSize * root.scriptLineHeight + 12
    )

    // Apple Music / AMLL opacity ramp — single clean layer (NO double-multiplied dimColor alpha!).
    opacity: isActive ? 1.0 : (distanceFromActive === 1 ? root.inactiveOpacity : (distanceFromActive === 2 ? root.inactiveOpacity * 0.68 : root.inactiveOpacity * 0.45))
    // Avoid fractional scale on NativeRendering complex scripts so FreeType/HarfBuzz stays razor-sharp!
    scale: (isActive || root.isComplexScript) ? 1.0 : (distanceFromActive === 1 ? 0.95 : 0.91)
    transformOrigin: textAlign === Text.AlignLeft ? Item.Left
                    : textAlign === Text.AlignRight ? Item.Right : Item.Center

    Behavior on opacity { enabled: !root.reducedMotion; NumberAnimation { duration: 400; easing.type: Easing.OutQuint } }
    Behavior on scale { enabled: !root.reducedMotion; NumberAnimation { duration: 460; easing.type: Easing.OutQuint } }

    // Subtle Apple-Music-style depth-of-field blur on distant inactive Latin lines
    layer.enabled: root.depthBlurAmount > 0.01
    layer.smooth: true
    layer.effect: MultiEffect {
        blurEnabled: true
        blur: root.depthBlurAmount
        blurMax: 10
        autoPaddingEnabled: false
    }

    // Line-level click-to-seek sits BEHIND wordRowsCol so individual WordTokens receive word clicks.
    MouseArea {
        anchors.fill: parent
        cursorShape: lineData.startMs >= 0 ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: if (lineData.startMs >= 0) root.clicked(lineData.startMs)
    }

    // === 1. Rich per-word Apple Music Sing / AMLL renderer (active word-synced lines) ===
    Column {
        id: wordRowsCol
        visible: root.useWordTokens
        anchors {
            left: parent.left
            right: parent.right
            verticalCenter: parent.verticalCenter
            leftMargin: 10
            rightMargin: 10
        }
        spacing: root.script === "urdu" ? 8 : (root.isComplexScript ? 4 : 2)

        Repeater {
            id: rowRepeater
            model: root.wrappedRows
            delegate: Item {
                id: wrappedRowItem
                readonly property int rowIdx: index
                readonly property var rowWords: modelData
                width: wordRowsCol.width
                height: innerRow.implicitHeight

                Row {
                    id: innerRow
                    layoutDirection: root.isRtl ? Qt.RightToLeft : Qt.LeftToRight
                    spacing: root.wordSpacePx
                    x: root.textAlign === Text.AlignLeft ? 0
                     : root.textAlign === Text.AlignRight ? Math.max(0, parent.width - implicitWidth)
                     : Math.max(0, (parent.width - implicitWidth) * 0.5)

                    Repeater {
                        model: wrappedRowItem.rowWords
                        delegate: WordToken {
                            wordGroup: modelData
                            positionMs: root.positionMs
                            isActiveLine: root.isActive
                            isComplexScript: root.isComplexScript
                            isRtl: root.isRtl
                            isLastWord: (wrappedRowItem.rowIdx === rowRepeater.count - 1) && (index === wrappedRowItem.rowWords.length - 1)
                            animStyle: root.wordAnimStyle
                            liftEnabled: root.activeWordLift
                            glowEnabled: root.activeWordGlow
                            showShadow: root.showShadow
                            reducedMotion: root.reducedMotion
                            reducedEffects: root.reducedEffects
                            fontFamily: root.effectiveFontFamily
                            fontSize: root.fontSize
                            fontWeight: root.effectiveWeight
                            fontItalic: root.effectiveItalic
                            letterSpacing: root.scriptTracking
                            renderType: root.effectiveRenderType
                            hintingPreference: root.effectiveHinting
                            lineHeight: root.scriptLineHeight
                            textColor: root.textColor
                            dimColor: root.dimColor
                            accentColor: root.accentColor
                            onClicked: function(ms) { root.clicked(ms); }
                        }
                    }
                }
            }
        }
    }

    // === 2. Clean PlainText renderer (inactive lines + line-synced LRC / plain lyrics) ===
    Item {
        visible: !root.useWordTokens
        anchors.fill: parent

        // Soft diffused shadow (never pixelated Text.Raised)
        Text {
            visible: root.showShadow && root.rawText.length > 0
            x: plainText.x
            y: plainText.y + 1.5
            width: plainText.width
            height: plainText.height
            text: root.displayText
            textFormat: Text.PlainText
            wrapMode: Text.WordWrap
            horizontalAlignment: root.textAlign
            lineHeight: root.scriptLineHeight
            color: Qt.rgba(0, 0, 0, root.isActive ? 0.42 : 0.30)
            font: plainText.font
            renderType: root.effectiveRenderType
        }

        Text {
            id: plainText
            anchors {
                left: parent.left
                right: parent.right
                verticalCenter: parent.verticalCenter
                leftMargin: 10
                rightMargin: 10
            }
            text: root.displayText
            textFormat: Text.PlainText
            wrapMode: Text.WordWrap
            horizontalAlignment: root.textAlign
            lineHeight: root.scriptLineHeight
            // Use full-alpha textColor here — row opacity alone controls dimming!
            color: root.textColor
            font.family: root.effectiveFontFamily
            font.pixelSize: root.fontSize
            font.weight: root.effectiveWeight
            font.italic: root.effectiveItalic
            font.letterSpacing: root.scriptTracking
            font.hintingPreference: root.effectiveHinting
            renderType: root.effectiveRenderType
        }
    }
}
