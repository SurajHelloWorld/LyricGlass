// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 SurajHelloWorld
// Isolated network helper process for LyricGlass.
// Communicates via 4-byte big-endian length-framed JSON over stdin/stdout so
// provider failures, slow TLS handshakes, or malformed responses can never crash plasmashell.

#include "LyricsSerialization.h"
#include "ProviderEngine.h"

#include <QCoreApplication>
#include <QDataStream>
#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSocketNotifier>
#include <QtEndian>
#include <unistd.h>

using namespace lyricglass;

namespace {

constexpr quint32 kMaxFrameBytes = 1024 * 1024; // 1 MiB IPC cap

void writeFrame(const QJsonObject &obj) {
    const QByteArray payload = QJsonDocument(obj).toJson(QJsonDocument::Compact);
    if (payload.size() > int(kMaxFrameBytes)) return;
    quint32 len = qToBigEndian<quint32>(quint32(payload.size()));
    const char *hdr = reinterpret_cast<const char *>(&len);
    size_t written = 0;
    while (written < 4) {
        const ssize_t n = ::write(STDOUT_FILENO, hdr + written, 4 - written);
        if (n <= 0) return;
        written += size_t(n);
    }
    written = 0;
    while (written < size_t(payload.size())) {
        const ssize_t n = ::write(STDOUT_FILENO, payload.constData() + written, size_t(payload.size()) - written);
        if (n <= 0) return;
        written += size_t(n);
    }
}

void handleMessage(ProviderEngine &engine, const QByteArray &payload) {
    const auto jd = QJsonDocument::fromJson(payload);
    if (!jd.isObject()) return;
    const QJsonObject o = jd.object();
    const QString cmd = o.value(QStringLiteral("cmd")).toString();

    if (cmd == QLatin1String("cancel")) {
        const quint64 ticket = quint64(o.value(QStringLiteral("ticket")).toInteger(0));
        if (ticket > 0) engine.cancel(ticket);
        return;
    }
    if (cmd == QLatin1String("quit")) {
        QCoreApplication::quit();
        return;
    }
    if (cmd != QLatin1String("lookup")) return;

    LookupRequest req;
    req.ticket = quint64(o.value(QStringLiteral("ticket")).toInteger(0));
    req.title = o.value(QStringLiteral("title")).toString().left(kMaxFieldBytes);
    req.artist = o.value(QStringLiteral("artist")).toString().left(kMaxFieldBytes);
    req.album = o.value(QStringLiteral("album")).toString().left(kMaxFieldBytes);
    req.isrc = o.value(QStringLiteral("isrc")).toString().left(32);
    req.durationSec = qBound(0, o.value(QStringLiteral("durationSec")).toInt(0), kMaxDurationSec);
    req.preferWordSync = o.value(QStringLiteral("preferWordSync")).toBool(true);
    req.offlineOnly = o.value(QStringLiteral("offlineOnly")).toBool(false);
    req.lrcRedContact = o.value(QStringLiteral("lrcRedContact")).toString().left(200);
    req.betterLyricsKey = o.value(QStringLiteral("betterLyricsKey")).toString().left(1024);
    for (const auto &v : o.value(QStringLiteral("providers")).toArray()) {
        req.enabledProviders.append(v.toString());
    }
    engine.startLookup(req);
}

} // namespace

int main(int argc, char *argv[]) {
    QCoreApplication app(argc, argv);
    app.setApplicationName(QStringLiteral("lyricglass-helper"));
    app.setApplicationVersion(QStringLiteral("0.1.0"));

    ProviderEngine engine;

    QObject::connect(&engine, &ProviderEngine::partialResult, &app,
                     [](quint64 ticket, const LyricsDocument &doc) {
                         writeFrame(QJsonObject{
                             {QStringLiteral("event"), QStringLiteral("partial")},
                             {QStringLiteral("ticket"), qint64(ticket)},
                             {QStringLiteral("doc"), documentToJson(doc)},
                         });
                     });

    QObject::connect(&engine, &ProviderEngine::finished, &app,
                     [](const LookupResult &res) {
                         writeFrame(QJsonObject{
                             {QStringLiteral("event"), QStringLiteral("finished")},
                             {QStringLiteral("ticket"), qint64(res.ticket)},
                             {QStringLiteral("ok"), res.ok},
                             {QStringLiteral("transient"), res.transientError},
                             {QStringLiteral("error"), res.errorMessage},
                             {QStringLiteral("doc"), documentToJson(res.document)},
                         });
                     });

    QByteArray rxBuf;
    QSocketNotifier notifier(STDIN_FILENO, QSocketNotifier::Read);
    QObject::connect(&notifier, &QSocketNotifier::activated, &app, [&]() {
        char tmp[8192];
        const ssize_t n = ::read(STDIN_FILENO, tmp, sizeof(tmp));
        if (n <= 0) {
            QCoreApplication::quit();
            return;
        }
        rxBuf.append(tmp, int(n));
        while (rxBuf.size() >= 4) {
            quint32 beLen = 0;
            memcpy(&beLen, rxBuf.constData(), 4);
            const quint32 len = qFromBigEndian<quint32>(beLen);
            if (len == 0 || len > kMaxFrameBytes) {
                QCoreApplication::quit();
                return;
            }
            if (rxBuf.size() < 4 + int(len)) break;
            const QByteArray payload = rxBuf.mid(4, int(len));
            rxBuf.remove(0, 4 + int(len));
            handleMessage(engine, payload);
        }
    });

    return app.exec();
}
