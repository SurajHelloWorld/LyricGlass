// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 SurajHelloWorld
import QtQuick

Item {
    id: root
    property var lineData: ({})
    property double positionMs: 0
    property bool isActive: false
    property int distanceFromActive: 1
    property bool wordHighlightEnabled: true
    property bool showShadow: true
    property string fontFamily: ""
    property int fontSize: 26
    property int fontWeight: Font.Bold
    property int textAlign: Text.AlignHCenter
    property color textColor: "#f8fafc"
    property color dimColor: Qt.rgba(0.97, 0.98, 1.0, 0.34)
    property bool reducedMotion: false

    signal clicked(var startMs)

    readonly property bool isRtl: Boolean(lineData.isRtl)
    readonly property bool hasWords: Array.isArray(lineData.words) && lineData.words.length > 0
    readonly property bool isWrapped: baseText.lineCount > 1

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

    // Build safe HTML-escaped word-level StyledText ONLY for wrapped multi-line lyrics.
    // Single-line lyrics use the silky clipped dual-layer sweep below.
    readonly property string wrappedMarkup: {
        if (!isActive || !hasWords || !wordHighlightEnabled || !isWrapped) return "";
        var txt = String(lineData.text || "");
        var words = lineData.words;
        var out = "";
        var cursor = 0;
        for (var i = 0; i < words.length; ++i) {
            var w = words[i];
            if (w.startChar > cursor) {
                out += escapeHtml(txt.substring(cursor, w.startChar));
            }
            var frac = 0.0;
            if (positionMs >= w.endMs) frac = 1.0;
            else if (positionMs > w.beginMs) frac = (positionMs - w.beginMs) / Math.max(1, w.endMs - w.beginMs);
            var alpha = 0.34 + 0.66 * frac;
            var seg = txt.substring(w.startChar, w.endChar);
            out += '<font color="' + hexWithAlpha(root.textColor, alpha) + '">' + escapeHtml(seg) + '</font>';
            cursor = w.endChar;
        }
        if (cursor < txt.length) out += escapeHtml(txt.substring(cursor));
        return out;
    }

    implicitWidth: parent ? parent.width : 400
    implicitHeight: Math.max(baseText.implicitHeight + 12, fontSize + 16)

    opacity: isActive ? 1.0 : (distanceFromActive === 1 ? 0.52 : 0.20)
    scale: isActive ? 1.0 : (distanceFromActive === 1 ? 0.93 : 0.88)
    transformOrigin: textAlign === Text.AlignLeft ? Item.Left
                    : textAlign === Text.AlignRight ? Item.Right : Item.Center

    Behavior on opacity { enabled: !root.reducedMotion; NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }
    Behavior on scale { enabled: !root.reducedMotion; NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }

    // Base text (PlainText by default — preserves HarfBuzz shaping, ligatures, Devanagari & Urdu).
    Text {
        id: baseText
        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 8; rightMargin: 8 }
        text: (root.isActive && root.hasWords && root.wordHighlightEnabled && root.isWrapped)
              ? root.wrappedMarkup
              : (lineData.text || "")
        textFormat: (root.isActive && root.hasWords && root.wordHighlightEnabled && root.isWrapped)
                    ? Text.StyledText
                    : Text.PlainText
        wrapMode: Text.Wrap
        horizontalAlignment: root.textAlign
        color: (root.isActive && (!root.hasWords || !root.wordHighlightEnabled)) ? root.textColor : root.dimColor
        font.family: root.fontFamily
        font.pixelSize: root.fontSize
        font.weight: root.isActive ? root.fontWeight : Font.DemiBold
        style: root.showShadow ? Text.Raised : Text.Normal
        styleColor: Qt.rgba(0, 0, 0, 0.38)
    }

    // Progressive dual-layer clipped sweep for single-line word-synced lyrics (LTR & RTL).
    Item {
        id: sweepClip
        visible: root.isActive && root.hasWords && root.wordHighlightEnabled && !root.isWrapped
        clip: true
        anchors { top: baseText.top; bottom: baseText.bottom }
        x: root.isRtl ? (baseText.x + baseText.width * (1.0 - root.lineProgress)) : baseText.x
        width: baseText.width * root.lineProgress

        Text {
            x: root.isRtl ? -(baseText.width * (1.0 - root.lineProgress)) : 0
            width: baseText.width
            height: baseText.height
            text: lineData.text || ""
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            horizontalAlignment: root.textAlign
            color: root.textColor
            font: baseText.font
            style: root.showShadow ? Text.Raised : Text.Normal
            styleColor: Qt.rgba(0, 0, 0, 0.42)
        }
    }

    readonly property real lineProgress: {
        if (!hasWords || !isActive) return 0.0;
        var words = lineData.words;
        var total = words.length;
        for (var i = 0; i < total; ++i) {
            var w = words[i];
            if (positionMs < w.beginMs) return i / total;
            if (positionMs <= w.endMs) {
                var frac = (positionMs - w.beginMs) / Math.max(1, w.endMs - w.beginMs);
                return Math.max(0, Math.min(1, (i + frac) / total));
            }
        }
        return 1.0;
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: lineData.startMs >= 0 ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: if (lineData.startMs >= 0) root.clicked(lineData.startMs)
    }
}
