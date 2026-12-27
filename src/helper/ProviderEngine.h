// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 SurajHelloWorld
#pragma once

#include "LyricsTypes.h"

#include <QHash>
#include <QNetworkAccessManager>
#include <QObject>
#include <QPointer>
#include <QQueue>
#include <QSet>
#include <functional>

class QNetworkReply;

namespace lyricglass {

// Bounded asynchronous multi-provider lyrics engine with strict HTTPS,
// explicit host allowlist, zero redirects/proxies, response caps, and
// immediate per-ticket cancellation.
class ProviderEngine : public QObject {
    Q_OBJECT
public:
    explicit ProviderEngine(QObject *parent = nullptr);
    ~ProviderEngine() override;

    void startLookup(const LookupRequest &req);
    void cancel(quint64 ticket);
    void cancelAll();

    static bool isAllowedUrl(const QUrl &url);
    static bool validContactEmail(const QString &s);
    static bool validApiKey(const QString &s);

signals:
    void finished(const lyricglass::LookupResult &result);
    void partialResult(quint64 ticket, const lyricglass::LyricsDocument &doc);

private:
    struct PendingCall {
        quint64 ticket = 0;
        QUrl url;
        QByteArray userAgent;
        QByteArray referer;
        QByteArray apiKey;
        std::function<void(bool ok, int httpStatus, const QByteArray &body)> callback;
    };

    struct ActiveSession {
        LookupRequest req;
        LyricsDocument best;
        int outstanding = 0;
        bool hadNetworkError = false;
        bool canceled = false;
        bool emittedFinal = false;
        bool phase2Started = false;
        QList<QPointer<QNetworkReply>> replies;
    };

    void enqueue(PendingCall call);
    void pumpQueue();
    void considerDocument(quint64 ticket, LyricsDocument doc);
    void checkCompletion(quint64 ticket);
    void finishSession(quint64 ticket, bool ok, bool transientError, const QString &err = {});

    void startHighResProviders(quint64 ticket);
    void startFallbackProviders(quint64 ticket);
    void startLrcRed(quint64 ticket);
    void startBetterLyrics(quint64 ticket, const QString &endpoint, const QString &providerName, bool isQrc);
    void startNetEase(quint64 ticket);
    void startKuGouGateway(quint64 ticket);
    void startKuGouDirect(quint64 ticket);
    void startLrcLib(quint64 ticket);
    void startLyricsOvh(quint64 ticket);

    bool isProviderEnabled(const LookupRequest &req, const QString &id) const;

    QNetworkAccessManager m_nam;
    QQueue<PendingCall> m_queue;
    QHash<quint64, ActiveSession> m_sessions;
    int m_inFlight = 0;
    static constexpr int kMaxConcurrent = 4;
};

} // namespace lyricglass
