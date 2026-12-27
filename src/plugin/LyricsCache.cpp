// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 SurajHelloWorld
#include "LyricsCache.h"

#include "LyricsSerialization.h"

#include <QCryptographicHash>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSaveFile>
#include <QStandardPaths>
#include <algorithm>

namespace lyricglass {

LyricsCache::LyricsCache(const QString &baseDir)
    : m_cacheDir(baseDir.isEmpty()
                     ? QStandardPaths::writableLocation(QStandardPaths::CacheLocation) + QStringLiteral("/lyricglass/lyrics")
                     : baseDir) {}

void LyricsCache::ensureDir() const {
    QDir().mkpath(m_cacheDir);
    QDir().mkpath(m_cacheDir + QStringLiteral("/offsets"));
    QFile::setPermissions(m_cacheDir, QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner);
}

QString LyricsCache::computeKey(const TrackMetadata &meta) {
    const QString material = QStringLiteral("rev%1\n%2\n%3\n%4\n%5\n%6\n%7")
                                 .arg(kParserRevision)
                                 .arg(meta.title.trimmed().toLower(),
                                      meta.artist.trimmed().toLower(),
                                      meta.album.trimmed().toLower(),
                                      QString::number(meta.durationSec),
                                      meta.isrc.trimmed().toUpper(),
                                      QString::number(meta.fileModified));
    return QString::fromLatin1(QCryptographicHash::hash(material.toUtf8(), QCryptographicHash::Sha256).toHex());
}

QString LyricsCache::entryPath(const QString &key) const {
    return m_cacheDir + QLatin1Char('/') + key + QStringLiteral(".json");
}

QString LyricsCache::offsetPath(const QString &key) const {
    return m_cacheDir + QStringLiteral("/offsets/") + key + QStringLiteral(".off");
}

CacheEntry LyricsCache::load(const QString &key, int maxAgeDays) const {
    CacheEntry res;
    res.savedTrackOffsetMs = loadTrackOffset(key);
    QFile f(entryPath(key));
    if (!f.open(QIODevice::ReadOnly)) return res;
    const QByteArray data = f.read(kMaxLyricsBytes * 2);
    f.close();

    QJsonParseError err;
    const auto jd = QJsonDocument::fromJson(data, &err);
    if (err.error != QJsonParseError::NoError || !jd.isObject()) {
        // Recover cleanly from corrupted cache entry.
        QFile::remove(entryPath(key));
        return res;
    }

    const QJsonObject root = jd.object();
    const qint64 now = QDateTime::currentSecsSinceEpoch();
    if (root.value(QStringLiteral("negative")).toBool(false)) {
        const qint64 expiresAt = root.value(QStringLiteral("expiresAt")).toInteger(0);
        if (now < expiresAt) {
            res.hit = true;
            res.negativeHit = true;
        } else {
            QFile::remove(entryPath(key));
        }
        return res;
    }

    const qint64 createdAt = root.value(QStringLiteral("createdAt")).toInteger(0);
    if (maxAgeDays > 0 && createdAt > 0 && (now - createdAt) > qint64(maxAgeDays) * 86400) {
        QFile::remove(entryPath(key));
        return res;
    }

    LyricsDocument doc = documentFromJson(root.value(QStringLiteral("doc")).toObject());
    if (doc.parserRevision != kParserRevision || !doc.isValid()) {
        QFile::remove(entryPath(key));
        return res;
    }
    doc.cached = true;
    res.hit = true;
    res.document = std::move(doc);
    return res;
}

bool LyricsCache::save(const QString &key, const LyricsDocument &doc, qint64 trackOffsetMs) const {
    if (!doc.isValid()) return false;
    ensureDir();
    QJsonObject root{
        {QStringLiteral("createdAt"), QDateTime::currentSecsSinceEpoch()},
        {QStringLiteral("negative"), false},
        {QStringLiteral("doc"), documentToJson(doc)},
    };
    QSaveFile f(entryPath(key));
    if (!f.open(QIODevice::WriteOnly)) return false;
    f.setPermissions(QFile::ReadOwner | QFile::WriteOwner);
    f.write(QJsonDocument(root).toJson(QJsonDocument::Compact));
    if (!f.commit()) return false;
    if (trackOffsetMs != 0) saveTrackOffset(key, trackOffsetMs);
    return true;
}

bool LyricsCache::saveNegative(const QString &key, int ttlSeconds) const {
    ensureDir();
    const qint64 now = QDateTime::currentSecsSinceEpoch();
    QJsonObject root{
        {QStringLiteral("createdAt"), now},
        {QStringLiteral("negative"), true},
        {QStringLiteral("expiresAt"), now + qMax(60, ttlSeconds)},
    };
    QSaveFile f(entryPath(key));
    if (!f.open(QIODevice::WriteOnly)) return false;
    f.setPermissions(QFile::ReadOwner | QFile::WriteOwner);
    f.write(QJsonDocument(root).toJson(QJsonDocument::Compact));
    return f.commit();
}

bool LyricsCache::saveTrackOffset(const QString &key, qint64 offsetMs) const {
    ensureDir();
    if (offsetMs == 0) {
        QFile::remove(offsetPath(key));
        return true;
    }
    QSaveFile f(offsetPath(key));
    if (!f.open(QIODevice::WriteOnly)) return false;
    f.setPermissions(QFile::ReadOwner | QFile::WriteOwner);
    f.write(QByteArray::number(qBound(qint64(-10000), offsetMs, qint64(10000))));
    return f.commit();
}

qint64 LyricsCache::loadTrackOffset(const QString &key) const {
    QFile f(offsetPath(key));
    if (!f.open(QIODevice::ReadOnly)) return 0;
    bool ok = false;
    const qint64 v = f.read(32).trimmed().toLongLong(&ok);
    return ok ? qBound(qint64(-10000), v, qint64(10000)) : 0;
}

void LyricsCache::enforceMaxSizeMB(int maxMB) {
    if (maxMB <= 0) return;
    const qint64 maxBytes = qint64(maxMB) * 1024 * 1024;
    QDir dir(m_cacheDir);
    auto files = dir.entryInfoList(QStringList{QStringLiteral("*.json")}, QDir::Files);
    qint64 total = 0;
    for (const auto &fi : files) total += fi.size();
    if (total <= maxBytes) return;

    std::sort(files.begin(), files.end(), [](const QFileInfo &a, const QFileInfo &b) {
        return a.lastModified() < b.lastModified();
    });
    for (const auto &fi : files) {
        if (total <= maxBytes) break;
        const qint64 sz = fi.size();
        if (QFile::remove(fi.absoluteFilePath())) total -= sz;
    }
}

void LyricsCache::clearAll() {
    QDir(m_cacheDir).removeRecursively();
}

} // namespace lyricglass
