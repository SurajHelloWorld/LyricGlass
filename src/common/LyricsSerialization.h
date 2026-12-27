// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 SurajHelloWorld
#pragma once

#include "LyricsTypes.h"

#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>

namespace lyricglass {

inline QJsonObject wordToJson(const LyricWord &w) {
    return QJsonObject{
        {QStringLiteral("b"), w.beginMs},
        {QStringLiteral("e"), w.endMs},
        {QStringLiteral("s"), w.startChar},
        {QStringLiteral("n"), w.endChar},
        {QStringLiteral("t"), w.text},
    };
}

inline LyricWord wordFromJson(const QJsonObject &o) {
    LyricWord w;
    w.beginMs = o.value(QStringLiteral("b")).toInteger();
    w.endMs = o.value(QStringLiteral("e")).toInteger();
    w.startChar = o.value(QStringLiteral("s")).toInt();
    w.endChar = o.value(QStringLiteral("n")).toInt();
    w.text = o.value(QStringLiteral("t")).toString();
    return w;
}

inline QJsonObject lineToJson(const LyricLine &l) {
    QJsonArray words;
    for (const auto &w : l.words) words.append(wordToJson(w));
    QJsonObject o{
        {QStringLiteral("startMs"), l.startMs},
        {QStringLiteral("endMs"), l.endMs},
        {QStringLiteral("text"), l.text},
        {QStringLiteral("isBg"), l.isBackground},
        {QStringLiteral("isRtl"), l.isRtl},
    };
    if (!l.translation.isEmpty()) o.insert(QStringLiteral("tr"), l.translation);
    if (!l.romanization.isEmpty()) o.insert(QStringLiteral("rm"), l.romanization);
    if (!words.isEmpty()) o.insert(QStringLiteral("words"), words);
    return o;
}

inline LyricLine lineFromJson(const QJsonObject &o) {
    LyricLine l;
    l.startMs = o.value(QStringLiteral("startMs")).toInteger(-1);
    l.endMs = o.value(QStringLiteral("endMs")).toInteger(-1);
    l.text = o.value(QStringLiteral("text")).toString();
    l.translation = o.value(QStringLiteral("tr")).toString();
    l.romanization = o.value(QStringLiteral("rm")).toString();
    l.isBackground = o.value(QStringLiteral("isBg")).toBool(false);
    l.isRtl = o.value(QStringLiteral("isRtl")).toBool(false);
    const QJsonArray words = o.value(QStringLiteral("words")).toArray();
    for (const auto &v : words) {
        if (l.words.size() >= kMaxWordsPerLine) break;
        l.words.append(wordFromJson(v.toObject()));
    }
    return l;
}

inline QJsonObject documentToJson(const LyricsDocument &d) {
    QJsonArray lines;
    for (const auto &l : d.lines) lines.append(lineToJson(l));
    return QJsonObject{
        {QStringLiteral("quality"), syncQualityName(d.quality)},
        {QStringLiteral("provider"), d.provider},
        {QStringLiteral("providerUrl"), d.providerUrl},
        {QStringLiteral("format"), d.format},
        {QStringLiteral("matchScore"), d.matchScore},
        {QStringLiteral("cached"), d.cached},
        {QStringLiteral("instrumental"), d.instrumental},
        {QStringLiteral("parserRevision"), d.parserRevision},
        {QStringLiteral("lines"), lines},
    };
}

inline LyricsDocument documentFromJson(const QJsonObject &o) {
    LyricsDocument d;
    d.quality = parseSyncQuality(o.value(QStringLiteral("quality")).toString());
    d.provider = o.value(QStringLiteral("provider")).toString();
    d.providerUrl = o.value(QStringLiteral("providerUrl")).toString();
    d.format = o.value(QStringLiteral("format")).toString();
    d.matchScore = o.value(QStringLiteral("matchScore")).toDouble(0.0);
    d.cached = o.value(QStringLiteral("cached")).toBool(false);
    d.instrumental = o.value(QStringLiteral("instrumental")).toBool(false);
    d.parserRevision = o.value(QStringLiteral("parserRevision")).toInt(0);
    const QJsonArray lines = o.value(QStringLiteral("lines")).toArray();
    for (const auto &v : lines) {
        if (d.lines.size() >= kMaxLines) break;
        d.lines.append(lineFromJson(v.toObject()));
    }
    return d;
}

} // namespace lyricglass
