// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 SurajHelloWorld
#include "LocalLyrics.h"

#include "Parsers.h"

#include <QFile>
#include <QFileInfo>
#include <QUrl>

#ifdef HAVE_TAGLIB
#include <taglib/fileref.h>
#include <taglib/flacfile.h>
#include <taglib/id3v2tag.h>
#include <taglib/mpegfile.h>
#include <taglib/oggfile.h>
#include <taglib/tpropertymap.h>
#include <taglib/unsynchronizedlyricsframe.h>
#include <taglib/xiphcomment.h>
#endif

namespace lyricglass {

namespace {

QString readBoundedFile(const QString &path) {
    QFileInfo fi(path);
    if (!fi.exists() || !fi.isFile() || fi.size() <= 0 || fi.size() > kMaxLyricsBytes) return {};
    QFile f(path);
    if (!f.open(QIODevice::ReadOnly)) return {};
    const QByteArray bytes = f.read(kMaxLyricsBytes);
    if (bytes.contains('\0')) return {};
    return QString::fromUtf8(bytes);
}

QString readEmbeddedLyrics(const QString &path) {
#ifdef HAVE_TAGLIB
    TagLib::FileRef ref(path.toUtf8().constData());
    if (ref.isNull() || !ref.file()) return {};

    // Check MPEG ID3v2 USLT frame
    if (auto *mp3 = dynamic_cast<TagLib::MPEG::File *>(ref.file())) {
        if (auto *tag = mp3->ID3v2Tag(false)) {
            const auto frames = tag->frameListMap()["USLT"];
            if (!frames.isEmpty()) {
                return QString::fromStdString(frames.front()->toString().to8Bit(true));
            }
        }
    }
    // Check FLAC Xiph comment LYRICS / UNSYNCEDLYRICS
    if (auto *flac = dynamic_cast<TagLib::FLAC::File *>(ref.file())) {
        if (auto *xiph = flac->xiphComment(false)) {
            const auto &map = xiph->fieldListMap();
            if (map.contains("LYRICS") && !map["LYRICS"].isEmpty()) {
                return QString::fromStdString(map["LYRICS"].front().to8Bit(true));
            }
            if (map.contains("UNSYNCEDLYRICS") && !map["UNSYNCEDLYRICS"].isEmpty()) {
                return QString::fromStdString(map["UNSYNCEDLYRICS"].front().to8Bit(true));
            }
        }
    }
    // Generic property map fallback (Opus/OGG/M4A/etc.)
    const auto props = ref.file()->properties();
    if (props.contains("LYRICS") && !props["LYRICS"].isEmpty()) {
        return QString::fromStdString(props["LYRICS"].front().to8Bit(true));
    }
#else
    Q_UNUSED(path);
#endif
    return {};
}

} // namespace

LyricsDocument LocalLyrics::loadSidecarOrEmbedded(const TrackMetadata &meta, bool allowLocal) {
    if (!allowLocal || !meta.url.startsWith(QStringLiteral("file://"))) return {};
    const QString path = QUrl(meta.url).toLocalFile();
    if (path.isEmpty()) return {};
    const QFileInfo fi(path);
    const QString base = fi.path() + QLatin1Char('/') + fi.completeBaseName();

    LyricsDocument best;
    const QStringList exts = {
        QStringLiteral(".ttml"), QStringLiteral(".elrc"), QStringLiteral(".lrc"),
        QStringLiteral(".qrc"), QStringLiteral(".yrc"),
    };
    for (const QString &ext : exts) {
        const QString content = readBoundedFile(base + ext);
        if (content.isEmpty()) continue;
        LyricsDocument cand = parsers::parseLocalLyrics(content, ext, meta.durationSec, QStringLiteral("Local file"));
        if (int(cand.quality) > int(best.quality)) best = std::move(cand);
        if (best.quality >= SyncQuality::WordSynced) return best;
    }

    const QString emb = readEmbeddedLyrics(path);
    if (!emb.isEmpty()) {
        LyricsDocument cand = parsers::parseLocalLyrics(emb, QStringLiteral("embedded.lrc"), meta.durationSec, QStringLiteral("Embedded tag"));
        if (int(cand.quality) > int(best.quality)) best = std::move(cand);
    }
    return best;
}

} // namespace lyricglass
