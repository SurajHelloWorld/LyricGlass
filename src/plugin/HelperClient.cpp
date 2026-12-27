// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 SurajHelloWorld
#include "HelperClient.h"

#include "LyricsSerialization.h"

#include <QCoreApplication>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QStandardPaths>
#include <QtEndian>

namespace lyricglass {

namespace {
constexpr quint32 kMaxFrameBytes = 1024 * 1024;
}

HelperClient::HelperClient(const QString &helperPath, QObject *parent)
    : QObject(parent), m_configuredPath(helperPath) {
    connect(&m_proc, &QProcess::readyReadStandardOutput, this, &HelperClient::onReadyRead);
    connect(&m_proc, QOverload<int, QProcess::ExitStatus>::of(&QProcess::finished), this,
            [this](int, QProcess::ExitStatus status) {
                if (status == QProcess::CrashExit && m_restartAttempts < 3) {
                    ++m_restartAttempts;
                }
            });
}

HelperClient::~HelperClient() {
    shutdown();
}

QString HelperClient::resolveHelperPath() const {
    if (!m_configuredPath.isEmpty() && QFileInfo(m_configuredPath).isExecutable()) {
        return m_configuredPath;
    }
    const QString beside = QCoreApplication::applicationDirPath() + QStringLiteral("/lyricglass-helper");
    if (QFileInfo(beside).isExecutable()) return beside;

    const QString libexec = QStringLiteral("/usr/libexec/lyricglass-helper");
    if (QFileInfo(libexec).isExecutable()) return libexec;

    const QString localLibexec = QStringLiteral("/usr/local/libexec/lyricglass-helper");
    if (QFileInfo(localLibexec).isExecutable()) return localLibexec;

    return QStandardPaths::findExecutable(QStringLiteral("lyricglass-helper"));
}

bool HelperClient::ensureStarted() {
    if (m_proc.state() == QProcess::Running) return true;
    const QString path = resolveHelperPath();
    if (path.isEmpty()) return false;
    m_rxBuf.clear();
    m_proc.setProcessChannelMode(QProcess::SeparateChannels);
    m_proc.start(path, {});
    return m_proc.waitForStarted(1500);
}

void HelperClient::sendJson(const QJsonObject &obj) {
    if (m_proc.state() != QProcess::Running) return;
    const QByteArray payload = QJsonDocument(obj).toJson(QJsonDocument::Compact);
    if (payload.isEmpty() || payload.size() > int(kMaxFrameBytes)) return;
    quint32 beLen = qToBigEndian<quint32>(quint32(payload.size()));
    m_proc.write(reinterpret_cast<const char *>(&beLen), 4);
    m_proc.write(payload);
}

void HelperClient::lookup(const LookupRequest &req) {
    if (!ensureStarted()) {
        LookupResult r;
        r.ticket = req.ticket;
        r.ok = false;
        r.transientError = true;
        r.errorMessage = QStringLiteral("Lyrics helper unavailable");
        emit finished(r);
        return;
    }
    QJsonArray providers;
    for (const auto &p : req.enabledProviders) providers.append(p);
    // Notice: strictly NO file paths, NO audio data, NO artUrl cross IPC!
    sendJson(QJsonObject{
        {QStringLiteral("cmd"), QStringLiteral("lookup")},
        {QStringLiteral("ticket"), qint64(req.ticket)},
        {QStringLiteral("title"), req.title.left(kMaxFieldBytes)},
        {QStringLiteral("artist"), req.artist.left(kMaxFieldBytes)},
        {QStringLiteral("album"), req.album.left(kMaxFieldBytes)},
        {QStringLiteral("isrc"), req.isrc.left(32)},
        {QStringLiteral("durationSec"), req.durationSec},
        {QStringLiteral("preferWordSync"), req.preferWordSync},
        {QStringLiteral("offlineOnly"), req.offlineOnly},
        {QStringLiteral("providers"), providers},
        {QStringLiteral("lrcRedContact"), req.lrcRedContact},
        {QStringLiteral("betterLyricsKey"), req.betterLyricsKey},
    });
}

void HelperClient::cancel(quint64 ticket) {
    if (m_proc.state() != QProcess::Running || ticket == 0) return;
    sendJson(QJsonObject{
        {QStringLiteral("cmd"), QStringLiteral("cancel")},
        {QStringLiteral("ticket"), qint64(ticket)},
    });
}

void HelperClient::shutdown() {
    if (m_proc.state() != QProcess::Running) return;
    sendJson(QJsonObject{{QStringLiteral("cmd"), QStringLiteral("quit")}});
    if (!m_proc.waitForFinished(400)) {
        m_proc.terminate();
        if (!m_proc.waitForFinished(300)) m_proc.kill();
    }
}

void HelperClient::onReadyRead() {
    m_rxBuf.append(m_proc.readAllStandardOutput());
    while (m_rxBuf.size() >= 4) {
        quint32 beLen = 0;
        memcpy(&beLen, m_rxBuf.constData(), 4);
        const quint32 len = qFromBigEndian<quint32>(beLen);
        if (len == 0 || len > kMaxFrameBytes) {
            m_rxBuf.clear();
            m_proc.kill();
            return;
        }
        if (m_rxBuf.size() < 4 + int(len)) break;
        const QByteArray payload = m_rxBuf.mid(4, int(len));
        m_rxBuf.remove(0, 4 + int(len));
        handleFrame(payload);
    }
}

void HelperClient::handleFrame(const QByteArray &payload) {
    const auto jd = QJsonDocument::fromJson(payload);
    if (!jd.isObject()) return;
    const QJsonObject o = jd.object();
    const QString ev = o.value(QStringLiteral("event")).toString();
    const quint64 ticket = quint64(o.value(QStringLiteral("ticket")).toInteger(0));
    if (ev == QLatin1String("partial")) {
        emit partialResult(ticket, documentFromJson(o.value(QStringLiteral("doc")).toObject()));
    } else if (ev == QLatin1String("finished")) {
        LookupResult r;
        r.ticket = ticket;
        r.ok = o.value(QStringLiteral("ok")).toBool(false);
        r.transientError = o.value(QStringLiteral("transient")).toBool(false);
        r.errorMessage = o.value(QStringLiteral("error")).toString();
        r.document = documentFromJson(o.value(QStringLiteral("doc")).toObject());
        emit finished(r);
    }
}

} // namespace lyricglass
