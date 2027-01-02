// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 SurajHelloWorld
// Provider endpoints & matching strategy adapted from Gapless-Enhanced (GPL-3.0).
#include "ProviderEngine.h"

#include "Matcher.h"
#include "Parsers.h"

#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QNetworkProxy>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QSet>
#include <QUrlQuery>
#include <cmath>

namespace lyricglass {

namespace {

const QByteArray kDefaultUserAgent = "LyricGlass/1.1.3 (+https://github.com/SurajHelloWorld/LyricGlass)";

bool isHostAllowed(const QString &host) {
    static const QSet<QString> kAllowed = {
        QStringLiteral("lrc.red"),
        QStringLiteral("api.betterlyrics.org"),
        QStringLiteral("music.163.com"),
        QStringLiteral("lyrics.kugou.com"),
        QStringLiteral("lrclib.net"),
        QStringLiteral("api.lyrics.ovh"),
    };
    return kAllowed.contains(host.toLower());
}

QByteArray pct(const QString &s) {
    return QUrl::toPercentEncoding(s);
}

bool validKuGouId(const QString &id) {
    if (id.isEmpty() || id.size() > 32) return false;
    for (const QChar c : id) if (!c.isDigit()) return false;
    return true;
}

bool validKuGouKey(const QString &k) {
    if (k.isEmpty() || k.size() > 512) return false;
    for (const QChar c : k) {
        if (!((c >= '0' && c <= '9') || (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || c == '_' || c == '-')) {
            return false;
        }
    }
    return true;
}

} // namespace

ProviderEngine::ProviderEngine(QObject *parent) : QObject(parent) {
    // Enforce zero ambient proxy usage; all connections go directly over verified HTTPS.
    m_nam.setProxy(QNetworkProxy::NoProxy);
    m_nam.setRedirectPolicy(QNetworkRequest::ManualRedirectPolicy);
}

ProviderEngine::~ProviderEngine() {
    cancelAll();
}

bool ProviderEngine::isAllowedUrl(const QUrl &url) {
    return url.isValid()
        && url.scheme().compare(QStringLiteral("https"), Qt::CaseInsensitive) == 0
        && isHostAllowed(url.host())
        && url.userInfo().isEmpty();
}

bool ProviderEngine::validContactEmail(const QString &s) {
    const QString t = s.trimmed();
    if (t.isEmpty() || t.size() > 199) return false;
    for (const QChar c : t) {
        if (c.unicode() < 33 || c.unicode() > 126) return false;
        if (c == ';' || c == '(' || c == ')' || c == '<' || c == '>') return false;
    }
    const qsizetype at = t.indexOf(QLatin1Char('@'));
    return at > 0 && at < t.size() - 1 && t.indexOf(QLatin1Char('@'), at + 1) < 0;
}

bool ProviderEngine::validApiKey(const QString &s) {
    const QString t = s.trimmed();
    if (t.isEmpty() || t.size() > 1024) return false;
    for (const QChar c : t) {
        if (c.unicode() < 33 || c.unicode() > 126) return false;
    }
    return true;
}

bool ProviderEngine::isProviderEnabled(const LookupRequest &req, const QString &id) const {
    if (req.enabledProviders.isEmpty()) return true;
    return req.enabledProviders.contains(id, Qt::CaseInsensitive);
}

void ProviderEngine::startLookup(const LookupRequest &req) {
    if (req.ticket == 0) return;
    if (req.offlineOnly || req.title.trimmed().isEmpty() || req.artist.trimmed().isEmpty()) {
        LookupResult r;
        r.ticket = req.ticket;
        r.ok = false;
        r.errorMessage = req.offlineOnly ? QStringLiteral("Offline mode enabled") : QStringLiteral("Insufficient metadata");
        emit finished(r);
        return;
    }

    ActiveSession session;
    session.req = req;
    m_sessions.insert(req.ticket, std::move(session));

    startHighResProviders(req.ticket);
    if (!m_sessions.contains(req.ticket)) return;
    if (m_sessions[req.ticket].outstanding == 0) {
        startFallbackProviders(req.ticket);
    }
    checkCompletion(req.ticket);
}

void ProviderEngine::cancel(quint64 ticket) {
    auto it = m_sessions.find(ticket);
    if (it == m_sessions.end()) return;
    it->canceled = true;
    for (auto &rep : it->replies) {
        if (rep) rep->abort();
    }
    m_sessions.erase(it);
    // Drop queued calls belonging to canceled ticket.
    QQueue<PendingCall> remaining;
    while (!m_queue.isEmpty()) {
        PendingCall c = m_queue.dequeue();
        if (c.ticket != ticket) remaining.enqueue(std::move(c));
    }
    m_queue = std::move(remaining);
}

void ProviderEngine::cancelAll() {
    const auto keys = m_sessions.keys();
    for (const quint64 t : keys) cancel(t);
    m_queue.clear();
}

void ProviderEngine::enqueue(PendingCall call) {
    if (!isAllowedUrl(call.url)) return;
    auto it = m_sessions.find(call.ticket);
    if (it == m_sessions.end() || it->canceled) return;
    it->outstanding++;
    m_queue.enqueue(std::move(call));
    pumpQueue();
}

void ProviderEngine::pumpQueue() {
    while (m_inFlight < kMaxConcurrent && !m_queue.isEmpty()) {
        PendingCall call = m_queue.dequeue();
        auto sit = m_sessions.find(call.ticket);
        if (sit == m_sessions.end() || sit->canceled) continue;

        QNetworkRequest nreq(call.url);
        nreq.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::ManualRedirectPolicy);
        nreq.setTransferTimeout(6500);
        nreq.setRawHeader("User-Agent", call.userAgent.isEmpty() ? kDefaultUserAgent : call.userAgent);
        if (!call.referer.isEmpty() && call.url.host().compare(QStringLiteral("music.163.com"), Qt::CaseInsensitive) == 0) {
            nreq.setRawHeader("Referer", call.referer);
        }
        // Strictly isolate Better Lyrics API key to api.betterlyrics.org only.
        if (!call.apiKey.isEmpty() && call.url.host().compare(QStringLiteral("api.betterlyrics.org"), Qt::CaseInsensitive) == 0) {
            nreq.setRawHeader("X-API-Key", call.apiKey);
        }

        QNetworkReply *reply = m_nam.get(nreq);
        ++m_inFlight;
        sit->replies.append(reply);

        auto buf = QSharedPointer<QByteArray>::create();
        auto abortedForSize = QSharedPointer<bool>::create(false);

        connect(reply, &QNetworkReply::readyRead, this, [reply, buf, abortedForSize]() {
            const QByteArray chunk = reply->readAll();
            if (buf->size() + chunk.size() > kMaxLyricsBytes) {
                *abortedForSize = true;
                reply->abort();
                return;
            }
            buf->append(chunk);
        });

        connect(reply, &QNetworkReply::finished, this, [this, reply, buf, abortedForSize, call = std::move(call)]() {
            --m_inFlight;
            const QByteArray tail = reply->readAll();
            if (!*abortedForSize && buf->size() + tail.size() <= kMaxLyricsBytes) {
                buf->append(tail);
            }
            const int status = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
            const bool netOk = (reply->error() == QNetworkReply::NoError) && !*abortedForSize && status == 200;
            const bool isTransient = (reply->error() != QNetworkReply::NoError && reply->error() != QNetworkReply::ContentNotFoundError)
                                  || status == 429 || status >= 500;
            reply->deleteLater();

            auto sIt = m_sessions.find(call.ticket);
            if (sIt == m_sessions.end() || sIt->canceled) {
                pumpQueue();
                return;
            }
            if (isTransient && !netOk) sIt->hadNetworkError = true;
            sIt->outstanding = qMax(0, sIt->outstanding - 1);

            if (call.callback) call.callback(netOk, status, netOk ? *buf : QByteArray{});
            checkCompletion(call.ticket);
            pumpQueue();
        });
    }
}

void ProviderEngine::considerDocument(quint64 ticket, LyricsDocument doc) {
    if (!doc.isValid()) return;
    auto it = m_sessions.find(ticket);
    if (it == m_sessions.end() || it->canceled) return;
    if (int(doc.quality) > int(it->best.quality)) {
        it->best = std::move(doc);
        // Immediately expose lower-tier match while high-resolution providers finish.
        if (it->best.quality >= SyncQuality::WordSynced) {
            finishSession(ticket, true, false);
        } else {
            emit partialResult(ticket, it->best);
        }
    }
}

void ProviderEngine::checkCompletion(quint64 ticket) {
    auto it = m_sessions.find(ticket);
    if (it == m_sessions.end() || it->canceled || it->emittedFinal) return;
    if (it->outstanding > 0) return;

    if (it->best.quality >= SyncQuality::WordSynced) {
        finishSession(ticket, true, false);
        return;
    }
    if (!it->phase2Started) {
        startFallbackProviders(ticket);
        if (m_sessions.contains(ticket) && m_sessions[ticket].outstanding > 0) return;
    }
    if (m_sessions.contains(ticket)) {
        const auto &s = m_sessions[ticket];
        if (s.best.isValid()) {
            finishSession(ticket, true, false);
        } else {
            finishSession(ticket, false, s.hadNetworkError,
                          s.hadNetworkError ? QStringLiteral("Transient network failure") : QStringLiteral("No match found"));
        }
    }
}

void ProviderEngine::finishSession(quint64 ticket, bool ok, bool transientError, const QString &err) {
    auto it = m_sessions.find(ticket);
    if (it == m_sessions.end() || it->emittedFinal) return;
    it->emittedFinal = true;

    LookupResult res;
    res.ticket = ticket;
    res.ok = ok;
    res.transientError = transientError;
    res.errorMessage = err;
    res.document = it->best;

    for (auto &rep : it->replies) {
        if (rep) rep->abort();
    }
    m_sessions.erase(it);
    emit finished(res);
}

void ProviderEngine::startHighResProviders(quint64 ticket) {
    const auto &req = m_sessions[ticket].req;
    if (isProviderEnabled(req, QStringLiteral("lrcred")) && validContactEmail(req.lrcRedContact)) {
        startLrcRed(ticket);
    }
    if (isProviderEnabled(req, QStringLiteral("betterlyrics"))) {
        startBetterLyrics(ticket, QStringLiteral("getLyrics"), QStringLiteral("Better Lyrics"), false);
    }
    if (isProviderEnabled(req, QStringLiteral("qq"))) {
        startBetterLyrics(ticket, QStringLiteral("qq/getLyrics"), QStringLiteral("QQ Music"), true);
    }
    if (isProviderEnabled(req, QStringLiteral("netease"))) {
        startNetEase(ticket);
    }
}

void ProviderEngine::startFallbackProviders(quint64 ticket) {
    auto it = m_sessions.find(ticket);
    if (it == m_sessions.end()) return;
    it->phase2Started = true;
    const auto &req = it->req;
    if (isProviderEnabled(req, QStringLiteral("kugou"))) {
        startKuGouGateway(ticket);
        startKuGouDirect(ticket);
    }
    if (isProviderEnabled(req, QStringLiteral("lrclib"))) {
        startLrcLib(ticket);
    }
    if (isProviderEnabled(req, QStringLiteral("lyricsovh"))) {
        startLyricsOvh(ticket);
    }
}

void ProviderEngine::startLrcRed(quint64 ticket) {
    const LookupRequest req = m_sessions[ticket].req;
    const QByteArray ua = QStringLiteral("LyricGlass/1.1.3 (https://github.com/SurajHelloWorld/LyricGlass; %1)")
                              .arg(req.lrcRedContact.trimmed()).toUtf8();

    auto fetchTtml = [this, ticket, ua, dur = req.durationSec](const QString &isrc) {
        if (!matcher::validIsrc(isrc) || !m_sessions.contains(ticket)) return;
        PendingCall c;
        c.ticket = ticket;
        c.url = QUrl(QStringLiteral("https://lrc.red/s/%1.ttml").arg(isrc.toUpper()));
        c.userAgent = ua;
        c.callback = [this, ticket, dur](bool ok, int, const QByteArray &body) {
            if (!ok) return;
            considerDocument(ticket, parsers::parseTtml(QString::fromUtf8(body), dur, false,
                                                        QStringLiteral("lrc.red"), QStringLiteral("https://lrc.red")));
        };
        enqueue(std::move(c));
    };

    if (matcher::validIsrc(req.isrc)) {
        fetchTtml(req.isrc);
        return;
    }

    const QString q = matcher::cleanTitle(req.title) + QLatin1Char(' ') + matcher::primaryArtist(req.artist);
    PendingCall search;
    search.ticket = ticket;
    search.url = QUrl(QStringLiteral("https://lrc.red/search.json?q=%1").arg(QString::fromLatin1(pct(q))));
    search.userAgent = ua;
    search.callback = [this, req, fetchTtml](bool ok, int, const QByteArray &body) {
        if (!ok) return;
        const auto jd = QJsonDocument::fromJson(body);
        const auto hits = jd.object().value(QStringLiteral("hits")).toArray();
        QString bestIsrc;
        int bestScore = -1;
        for (int i = 0; i < hits.size() && i < 30; ++i) {
            const auto row = hits[i].toObject();
            const QString isrc = row.value(QStringLiteral("isrc")).toString();
            if (!matcher::validIsrc(isrc)) continue;
            const int sc = matcher::scoreCandidate(
                req.title, req.artist, req.album, req.durationSec,
                row.value(QStringLiteral("title")).toString(),
                row.value(QStringLiteral("artist")).toString(),
                row.value(QStringLiteral("album")).toString(),
                row.value(QStringLiteral("duration")).toDouble(), 3.0);
            if (sc > bestScore) { bestScore = sc; bestIsrc = isrc; }
        }
        if (!bestIsrc.isEmpty()) fetchTtml(bestIsrc);
    };
    enqueue(std::move(search));
}

void ProviderEngine::startBetterLyrics(quint64 ticket, const QString &endpoint, const QString &providerName, bool isQrc) {
    const LookupRequest req = m_sessions[ticket].req;
    PendingCall c;
    c.ticket = ticket;
    c.url = QUrl(QStringLiteral("https://api.betterlyrics.org/%1?s=%2&a=%3&al=%4&d=%5")
                     .arg(endpoint,
                          QString::fromLatin1(pct(req.title)),
                          QString::fromLatin1(pct(req.artist)),
                          QString::fromLatin1(pct(req.album)),
                          QString::number(qMax(0, req.durationSec))));
    if (validApiKey(req.betterLyricsKey)) c.apiKey = req.betterLyricsKey.trimmed().toUtf8();
    c.callback = [this, ticket, req, providerName, isQrc](bool ok, int, const QByteArray &body) {
        if (!ok) return;
        const auto obj = QJsonDocument::fromJson(body).object();
        if (obj.contains(QStringLiteral("score")) && obj.value(QStringLiteral("score")).toDouble() < 0.80) return;
        if (isQrc) {
            const QString xml = obj.value(QStringLiteral("lyrics")).toString();
            considerDocument(ticket, parsers::parseQrc(xml, req.durationSec, providerName));
        } else {
            const QString ttml = obj.value(QStringLiteral("ttml")).toString();
            considerDocument(ticket, parsers::parseTtml(ttml, req.durationSec, true,
                                                        providerName, QStringLiteral("https://betterlyrics.org")));
        }
    };
    enqueue(std::move(c));
}

void ProviderEngine::startNetEase(quint64 ticket) {
    const LookupRequest req = m_sessions[ticket].req;
    const QString q = matcher::cleanTitle(req.title) + QLatin1Char(' ') + matcher::primaryArtist(req.artist);
    PendingCall search;
    search.ticket = ticket;
    search.url = QUrl(QStringLiteral("https://music.163.com/api/search/get?s=%1&type=1&limit=10&offset=0")
                          .arg(QString::fromLatin1(pct(q))));
    search.referer = "https://music.163.com/";
    search.callback = [this, ticket, req](bool ok, int, const QByteArray &body) {
        if (!ok || !m_sessions.contains(ticket)) return;
        const auto songs = QJsonDocument::fromJson(body).object()
                               .value(QStringLiteral("result")).toObject()
                               .value(QStringLiteral("songs")).toArray();
        qint64 bestId = 0;
        int bestScore = -1;
        for (int i = 0; i < songs.size() && i < 30; ++i) {
            const auto row = songs[i].toObject();
            QStringList artistNames;
            const auto arr = row.contains(QStringLiteral("artists"))
                                 ? row.value(QStringLiteral("artists")).toArray()
                                 : row.value(QStringLiteral("ar")).toArray();
            for (const auto &av : arr) {
                const QString n = av.toObject().value(QStringLiteral("name")).toString();
                if (!n.isEmpty()) artistNames.append(n);
            }
            const QString artistJoined = artistNames.join(QStringLiteral(", "));
            const double durMs = row.contains(QStringLiteral("duration"))
                                     ? row.value(QStringLiteral("duration")).toDouble()
                                     : row.value(QStringLiteral("dt")).toDouble();
            const QString album = row.contains(QStringLiteral("album"))
                                      ? row.value(QStringLiteral("album")).toObject().value(QStringLiteral("name")).toString()
                                      : row.value(QStringLiteral("al")).toObject().value(QStringLiteral("name")).toString();
            const int sc = matcher::scoreCandidate(
                req.title, req.artist, req.album, req.durationSec,
                row.value(QStringLiteral("name")).toString(), artistJoined, album, durMs / 1000.0, 3.0);
            const qint64 id = row.value(QStringLiteral("id")).toInteger();
            if (sc > bestScore && id > 0) { bestScore = sc; bestId = id; }
        }
        if (bestId <= 0) return;
        PendingCall dl;
        dl.ticket = ticket;
        dl.url = QUrl(QStringLiteral("https://music.163.com/api/song/lyric?id=%1&lv=1&kv=1&yv=1").arg(bestId));
        dl.referer = "https://music.163.com/";
        dl.callback = [this, ticket, dur = req.durationSec](bool dlOk, int, const QByteArray &dlBody) {
            if (!dlOk) return;
            considerDocument(ticket, parsers::parseNetEaseJson(dlBody, dur));
        };
        enqueue(std::move(dl));
    };
    enqueue(std::move(search));
}

void ProviderEngine::startKuGouGateway(quint64 ticket) {
    const LookupRequest req = m_sessions[ticket].req;
    PendingCall c;
    c.ticket = ticket;
    c.url = QUrl(QStringLiteral("https://api.betterlyrics.org/kugou/getLyrics?s=%1&a=%2&al=%3&d=%4")
                     .arg(QString::fromLatin1(pct(req.title)),
                          QString::fromLatin1(pct(req.artist)),
                          QString::fromLatin1(pct(req.album)),
                          QString::number(qMax(0, req.durationSec))));
    if (validApiKey(req.betterLyricsKey)) c.apiKey = req.betterLyricsKey.trimmed().toUtf8();
    c.callback = [this, ticket](bool ok, int, const QByteArray &body) {
        if (!ok) return;
        const QString lrc = QJsonDocument::fromJson(body).object().value(QStringLiteral("lyrics")).toString();
        LyricsDocument doc = parsers::parseLrc(lrc, QStringLiteral("KuGou"));
        if (doc.quality >= SyncQuality::LineSynced) considerDocument(ticket, std::move(doc));
    };
    enqueue(std::move(c));
}

void ProviderEngine::startKuGouDirect(quint64 ticket) {
    const LookupRequest req = m_sessions[ticket].req;
    const QString kw = matcher::primaryArtist(req.artist) + QLatin1Char(' ') + matcher::cleanTitle(req.title);
    PendingCall search;
    search.ticket = ticket;
    search.url = QUrl(QStringLiteral("https://lyrics.kugou.com/search?ver=1&man=yes&client=pc&keyword=%1&duration=%2")
                          .arg(QString::fromLatin1(pct(kw)), QString::number(qint64(req.durationSec) * 1000)));
    search.callback = [this, ticket, req](bool ok, int, const QByteArray &body) {
        if (!ok || !m_sessions.contains(ticket)) return;
        const auto items = QJsonDocument::fromJson(body).object().value(QStringLiteral("candidates")).toArray();
        QString bestId, bestKey;
        double bestDelta = 3001.0;
        for (int i = 0; i < items.size() && i < 30; ++i) {
            const auto row = items[i].toObject();
            const QString id = row.value(QStringLiteral("id")).toString();
            const QString key = row.value(QStringLiteral("accesskey")).toString();
            if (!validKuGouId(id) || !validKuGouKey(key)) continue;
            const int sc = matcher::scoreCandidate(
                req.title, req.artist, req.album, req.durationSec,
                row.value(QStringLiteral("song")).toString(),
                row.value(QStringLiteral("singer")).toString(),
                {}, row.value(QStringLiteral("duration")).toDouble() / 1000.0, 3.0);
            const double delta = std::fabs(row.value(QStringLiteral("duration")).toDouble() - req.durationSec * 1000.0);
            if (sc >= 0 && delta < bestDelta) { bestDelta = delta; bestId = id; bestKey = key; }
        }
        if (bestId.isEmpty()) return;
        PendingCall dl;
        dl.ticket = ticket;
        dl.url = QUrl(QStringLiteral("https://lyrics.kugou.com/download?ver=1&client=pc&id=%1&accesskey=%2&fmt=lrc&charset=utf8")
                          .arg(bestId, bestKey));
        dl.callback = [this, ticket](bool dlOk, int, const QByteArray &dlBody) {
            if (!dlOk) return;
            considerDocument(ticket, parsers::parseKuGouDownloadJson(dlBody));
        };
        enqueue(std::move(dl));
    };
    enqueue(std::move(search));
}

void ProviderEngine::startLrcLib(quint64 ticket) {
    const LookupRequest req = m_sessions[ticket].req;
    auto handleObj = [this, ticket](const QJsonObject &obj) {
        const QString synced = obj.value(QStringLiteral("syncedLyrics")).toString();
        if (!synced.isEmpty()) {
            considerDocument(ticket, parsers::parseLrc(synced, QStringLiteral("LRCLIB")));
            return;
        }
        const QString plain = obj.value(QStringLiteral("plainLyrics")).toString();
        if (!plain.isEmpty()) {
            considerDocument(ticket, parsers::parsePlain(plain, QStringLiteral("LRCLIB")));
        }
    };

    if (req.durationSec > 0) {
        PendingCall exact;
        exact.ticket = ticket;
        exact.url = QUrl(QStringLiteral("https://lrclib.net/api/get?track_name=%1&artist_name=%2&album_name=%3&duration=%4")
                             .arg(QString::fromLatin1(pct(req.title)),
                                  QString::fromLatin1(pct(req.artist)),
                                  QString::fromLatin1(pct(req.album)),
                                  QString::number(req.durationSec)));
        exact.callback = [handleObj](bool ok, int, const QByteArray &body) {
            if (!ok) return;
            const auto jd = QJsonDocument::fromJson(body);
            if (jd.isObject()) handleObj(jd.object());
        };
        enqueue(std::move(exact));
    }

    const QString ct = matcher::cleanTitle(req.title);
    const QString pa = matcher::primaryArtist(req.artist);
    PendingCall search;
    search.ticket = ticket;
    search.url = QUrl(QStringLiteral("https://lrclib.net/api/search?track_name=%1&artist_name=%2")
                          .arg(QString::fromLatin1(pct(ct)), QString::fromLatin1(pct(pa))));
    search.callback = [this, ticket, req, handleObj](bool ok, int, const QByteArray &body) {
        if (!ok) return;
        const auto arr = QJsonDocument::fromJson(body).array();
        QJsonObject bestRow;
        int bestScore = -1;
        for (int i = 0; i < arr.size() && i < 40; ++i) {
            const auto row = arr[i].toObject();
            int sc = matcher::scoreCandidate(
                req.title, req.artist, req.album, req.durationSec,
                row.value(QStringLiteral("trackName")).toString(),
                row.value(QStringLiteral("artistName")).toString(),
                row.value(QStringLiteral("albumName")).toString(),
                row.value(QStringLiteral("duration")).toDouble(), 3.0);
            if (sc < 0) continue;
            if (!row.value(QStringLiteral("syncedLyrics")).toString().isEmpty()) sc += 1000;
            if (sc > bestScore) { bestScore = sc; bestRow = row; }
        }
        if (bestScore >= 0) handleObj(bestRow);
    };
    enqueue(std::move(search));
}

void ProviderEngine::startLyricsOvh(quint64 ticket) {
    const LookupRequest req = m_sessions[ticket].req;
    const QString ct = matcher::cleanTitle(req.title);
    const QString pa = matcher::primaryArtist(req.artist);
    if (ct.isEmpty() || pa.isEmpty()) return;
    PendingCall c;
    c.ticket = ticket;
    c.url = QUrl(QStringLiteral("https://api.lyrics.ovh/v1/%1/%2")
                     .arg(QString::fromLatin1(pct(pa)), QString::fromLatin1(pct(ct))));
    c.callback = [this, ticket](bool ok, int, const QByteArray &body) {
        if (!ok) return;
        const QString plain = QJsonDocument::fromJson(body).object().value(QStringLiteral("lyrics")).toString();
        if (!plain.isEmpty()) considerDocument(ticket, parsers::parsePlain(plain, QStringLiteral("lyrics.ovh")));
    };
    enqueue(std::move(c));
}

} // namespace lyricglass
