// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 SurajHelloWorld
#include "ArtworkPalette.h"
#include "HelperClient.h"
#include "LocalLyrics.h"
#include "LyricsCache.h"
#include "Matcher.h"
#include "MusicClassifier.h"
#include "Parsers.h"
#include "ProviderEngine.h"
#include "SessionSelector.h"
#include "SyncClock.h"

#include <QCoreApplication>
#include <QFile>
#include <QSignalSpy>
#include <QTemporaryDir>
#include <QtTest>

using namespace lyricglass;

class LyricGlassTests : public QObject {
    Q_OBJECT

private slots:
    void testMatcherAndBollywoodNormalization() {
        QCOMPARE(matcher::cleanTitle(QStringLiteral("Song Name (Official Music Video)")), QStringLiteral("Song Name"));
        QCOMPARE(matcher::cleanTitle(QStringLiteral("Kesariya (From \"Brahmastra\") | Arijit Singh")), QStringLiteral("Kesariya"));
        QCOMPARE(matcher::primaryArtist(QStringLiteral("Arijit Singh, Pritam & Shreya")), QStringLiteral("Arijit Singh"));
        QCOMPARE(matcher::primaryArtist(QStringLiteral("Artist Name - Topic")), QStringLiteral("Artist Name"));

        // Preserve meaningful recording modifiers
        QVERIFY(matcher::scoreCandidate(
                    QStringLiteral("Song (Live)"), QStringLiteral("Artist"), {}, 180,
                    QStringLiteral("Song"), QStringLiteral("Artist"), {}, 180.0) < 0);
        QVERIFY(matcher::scoreCandidate(
                    QStringLiteral("Song (Acoustic)"), QStringLiteral("Artist"), {}, 180,
                    QStringLiteral("Song (Remix)"), QStringLiteral("Artist"), {}, 180.0) < 0);
        QVERIFY(matcher::scoreCandidate(
                    QStringLiteral("Song (Official Audio)"), QStringLiteral("Artist, Feat"), QStringLiteral("Film"), 180,
                    QStringLiteral("Song"), QStringLiteral("Artist"), QStringLiteral("Film"), 181.5) >= 100);
        // Reject duration mismatch > 3s
        QVERIFY(matcher::scoreCandidate(
                    QStringLiteral("Song"), QStringLiteral("Artist"), {}, 180,
                    QStringLiteral("Song"), QStringLiteral("Artist"), {}, 195.0) < 0);
        QVERIFY(matcher::validIsrc(QStringLiteral("USAAA0000001")));
        QVERIFY(!matcher::validIsrc(QStringLiteral("SHORT")));
    }

    void testTtmlSafetyAndBetterLyricsWordStart() {
        // Reject DTD / XXE payloads unconditionally
        const QString xxe = QStringLiteral("<!DOCTYPE x [<!ENTITY x SYSTEM 'file:///etc/passwd'>]><tt/>");
        QVERIFY(!parsers::parseTtml(xxe, 10, false, QStringLiteral("test")).isValid());

        // Devanagari + nested spans + missing p begin
        const QString dev = QStringLiteral(
            "<tt><body><div><p end='2.5'>"
            "<span><span begin='1.0' end='1.5'>First </span><span begin='1.5' dur='500ms'>नमस्ते</span></span>"
            "<span ttm:role='x-roman'>skip</span>"
            "</p></div></body></tt>");
        const auto d1 = parsers::parseTtml(dev, 5, false, QStringLiteral("lrc.red"));
        QVERIFY(d1.isValid());
        QCOMPARE(d1.quality, SyncQuality::WordSynced);
        QCOMPARE(d1.lines.size(), 1);
        QCOMPARE(d1.lines[0].startMs, qint64(1000));
        QCOMPARE(d1.lines[0].words.size(), 2);
        QVERIFY(d1.lines[0].text.contains(QStringLiteral("नमस्ते")));

        // Better Lyrics broad paragraph start uses first actual word timestamp
        const QString bl = QStringLiteral(
            "<tt><body><p begin='0' end='2'><span begin='1' end='1.5'>One</span></p>"
            "<p begin='0' end='4'><span begin='3' end='3.5'>Two</span></p></body></tt>");
        const auto d2 = parsers::parseTtml(bl, 5, true, QStringLiteral("Better Lyrics"));
        QCOMPARE(d2.lines.size(), 2);
        QCOMPARE(d2.lines[0].startMs, qint64(1000));
        QCOMPARE(d2.lines[1].startMs, qint64(3000));
    }

    void testQrcYrcKuGouEnhancedLrcAndRtl() {
        const QString qrc = QStringLiteral(
            "<QrcInfos><LyricInfo><Lyric_1 LyricContent='[1000,900]One (1000,400)two(1400,500) [2000,500]Again(2000,500)'/></LyricInfo></QrcInfos>");
        const auto dq = parsers::parseQrc(qrc, 5);
        QVERIFY(dq.isValid());
        QCOMPARE(dq.quality, SyncQuality::WordSynced);
        QCOMPARE(dq.lines.size(), 2);

        const QString yrc = QStringLiteral("[1000,900](1000,400,0)Test (1400,500,0)word\n[2000,500](2000,500,0)سلام");
        const auto dy = parsers::parseYrc(yrc, 5);
        QVERIFY(dy.isValid());
        QCOMPARE(dy.quality, SyncQuality::WordSynced);
        QVERIFY(dy.lines[1].isRtl);

        const QByteArray b64 = QByteArray("[00:01.00]Hello\n[00:03.00]World").toBase64();
        const QByteArray kgJson = QByteArray("{\"content\":\"") + b64 + "\"}";
        const auto dk = parsers::parseKuGouDownloadJson(kgJson);
        QVERIFY(dk.isValid());
        QCOMPARE(dk.quality, SyncQuality::LineSynced);
        QCOMPARE(dk.lines.size(), 2);

        // Enhanced LRC inline word timing + Urdu RTL detection
        const QString elrc = QStringLiteral("[00:01.00]<00:01.00>چاندنی <00:01.50>رات <00:02.00>آئی");
        const auto de = parsers::parseLrc(elrc, QStringLiteral("Local"));
        QVERIFY(de.isValid());
        QCOMPARE(de.quality, SyncQuality::WordSynced);
        QVERIFY(de.lines[0].isRtl);
    }

    void testMusicClassifier() {
        TrackMetadata flac;
        flac.title = QStringLiteral("Glass Horizon");
        flac.artist = QStringLiteral("Kiran Rao");
        flac.album = QStringLiteral("Quiet Skies");
        flac.url = QStringLiteral("file:///home/user/Music/glass.flac");
        flac.durationSec = 230;
        flac.isrc = QStringLiteral("USAAA0000001");
        const auto cFlac = MusicClassifier::classify(QStringLiteral("Strawberry"), QStringLiteral("strawberry"), QStringLiteral("org.mpris.MediaPlayer2.strawberry"), flac, DetectionMode::Strict);
        QVERIFY(cFlac.accepted);
        QVERIFY(cFlac.score >= 85);

        TrackMetadata tut;
        tut.title = QStringLiteral("How to install Linux Tutorial");
        tut.artist = QStringLiteral("Tech Channel");
        tut.durationSec = 780;
        const auto cTut = MusicClassifier::classify(QStringLiteral("Chrome"), QStringLiteral("google-chrome"), QStringLiteral("org.mpris.MediaPlayer2.chromium"), tut, DetectionMode::Balanced);
        QVERIFY(!cTut.accepted);
        QVERIFY(cTut.score < 30);

        TrackMetadata pod;
        pod.title = QStringLiteral("Episode 142 Deep Dive");
        pod.artist = QStringLiteral("Host");
        pod.genre = QStringLiteral("Podcast");
        pod.durationSec = 3600;
        const auto cPod = MusicClassifier::classify(QStringLiteral("VLC"), QStringLiteral("vlc"), QStringLiteral("org.mpris.MediaPlayer2.vlc"), pod, DetectionMode::Permissive);
        QVERIFY(!cPod.accepted);

        TrackMetadata ad;
        ad.title = QStringLiteral("Special Offer");
        ad.artist = QStringLiteral("Brand");
        ad.durationSec = 15;
        const auto cAd = MusicClassifier::classify(QStringLiteral("Firefox"), QStringLiteral("firefox"), QStringLiteral("org.mpris.MediaPlayer2.firefox"), ad, DetectionMode::Balanced);
        QVERIFY(!cAd.accepted);

        // Official music video on YouTube in browser
        TrackMetadata mv;
        mv.title = QStringLiteral("Song Name (Official Music Video)");
        mv.artist = QStringLiteral("Artist VEVO");
        mv.url = QStringLiteral("https://music.youtube.com/watch?v=abc");
        mv.durationSec = 210;
        const auto cMv = MusicClassifier::classify(QStringLiteral("Firefox"), QStringLiteral("firefox"), QStringLiteral("org.mpris.MediaPlayer2.firefox"), mv, DetectionMode::Balanced);
        QVERIFY(cMv.accepted);
    }

    void testSessionSelectorHysteresisAndLock() {
        SessionSelector sel(1500);
        PlayerCandidate spotify{QStringLiteral("org.mpris.MediaPlayer2.spotify"), QStringLiteral("Spotify"), true, true, 95, 0, 100};
        PlayerCandidate browser{QStringLiteral("org.mpris.MediaPlayer2.firefox"), QStringLiteral("Firefox"), true, false, 12, 0, 200};
        PlayerCandidate ytmusic{QStringLiteral("org.mpris.MediaPlayer2.chrome"), QStringLiteral("Chrome"), true, true, 99, 0, 300};

        QCOMPARE(sel.select({spotify, browser}, 1000), spotify.busName);
        // Non-music browser cannot steal active music session
        QCOMPARE(sel.select({spotify, browser}, 5000), spotify.busName);
        // Higher-ranked challenger cannot steal immediately (within 1500ms hysteresis)
        QCOMPARE(sel.select({spotify, ytmusic}, 6000), spotify.busName);
        // Still within hysteresis window
        QCOMPARE(sel.select({spotify, ytmusic}, 7000), spotify.busName);

        // Manual player lock always wins
        sel.setLockedBusName(spotify.busName);
        QCOMPARE(sel.select({spotify, ytmusic}, 9000), spotify.busName);
    }

    void testSyncClock() {
        SyncClock clk;
        clk.anchor(1000, true, 1.0, 100);
        QCOMPARE(clk.rawPositionMs(600), qint64(1500));
        clk.setPlaying(false, 600);
        QCOMPARE(clk.rawPositionMs(5000), qint64(1500));
        clk.setPlaying(true, 5000);
        clk.setRate(1.5, 5000);
        QCOMPARE(clk.rawPositionMs(6000), qint64(3000));
        clk.seek(20000, 6000);
        QCOMPARE(clk.rawPositionMs(6000), qint64(20000));
        clk.setGlobalOffsetMs(15000); // clamped to +10000
        QCOMPARE(clk.globalOffsetMs(), qint64(10000));
        clk.setTrackOffsetMs(-500);
        QCOMPARE(clk.effectivePositionMs(6000), qint64(29500));
    }

    void testLyricsCacheAtomicAndRecovery() {
        QTemporaryDir dir;
        QVERIFY(dir.isValid());
        LyricsCache cache(dir.path());
        TrackMetadata meta;
        meta.title = QStringLiteral("Test Track");
        meta.artist = QStringLiteral("Test Artist");
        meta.durationSec = 180;
        const QString key = LyricsCache::computeKey(meta);

        const auto doc = parsers::parseLrc(QStringLiteral("[00:01.00]Line one\n[00:02.00]Line two"), QStringLiteral("LRCLIB"));
        QVERIFY(cache.save(key, doc, -150));

        const auto entry = cache.load(key);
        QVERIFY(entry.hit);
        QVERIFY(!entry.negativeHit);
        QVERIFY(entry.document.cached);
        QCOMPARE(entry.document.lines.size(), 2);
        QCOMPARE(entry.savedTrackOffsetMs, qint64(-150));

        // Corrupt entry recovers gracefully
        const QString badKey = QStringLiteral("corrupted");
        QFile bad(dir.path() + QStringLiteral("/") + badKey + QStringLiteral(".json"));
        QVERIFY(bad.open(QIODevice::WriteOnly));
        bad.write("{not json");
        bad.close();
        QVERIFY(!cache.load(badKey).hit);
        QVERIFY(!bad.exists());

        // Short-lived negative cache
        QVERIFY(cache.saveNegative(QStringLiteral("missing"), 600));
        const auto neg = cache.load(QStringLiteral("missing"));
        QVERIFY(neg.hit && neg.negativeHit);
    }

    void testProviderSecurityAllowlistAndHelperIpc() {
        QVERIFY(ProviderEngine::isAllowedUrl(QUrl(QStringLiteral("https://lrclib.net/api/get"))));
        QVERIFY(ProviderEngine::isAllowedUrl(QUrl(QStringLiteral("https://lrc.red/search.json?q=a"))));
        QVERIFY(!ProviderEngine::isAllowedUrl(QUrl(QStringLiteral("http://lrclib.net/api/get")))); // reject HTTP
        QVERIFY(!ProviderEngine::isAllowedUrl(QUrl(QStringLiteral("https://evil.example.com/")))); // reject unknown host
        QVERIFY(!ProviderEngine::isAllowedUrl(QUrl(QStringLiteral("file:///etc/passwd"))));
        QVERIFY(ProviderEngine::validContactEmail(QStringLiteral("user@example.com")));
        QVERIFY(!ProviderEngine::validContactEmail(QStringLiteral("bad;header\n@example.com")));

        // Verify isolated helper starts & rejects offline requests cleanly with zero network access.
        HelperClient client(QCoreApplication::applicationDirPath() + QStringLiteral("/lyricglass-helper"));
        QVERIFY(client.ensureStarted());
        QSignalSpy spy(&client, &HelperClient::finished);
        LookupRequest req;
        req.ticket = 42;
        req.title = QStringLiteral("Test");
        req.artist = QStringLiteral("Artist");
        req.offlineOnly = true;
        client.lookup(req);
        QVERIFY(spy.wait(2000));
        const auto res = spy.first().first().value<LookupResult>();
        QCOMPARE(res.ticket, quint64(42));
        QVERIFY(!res.ok);
    }

    void testEdgeCasesAndPrivacyInvariants() {
        // Punjabi Gurmukhi script normalization & matching
        const QString pa = QStringLiteral("ਸੋਹਣਾ ਗੀਤ");
        QVERIFY(matcher::keysEqual(pa, pa));

        // Hysteresis completes cleanly after >1500ms
        SessionSelector sel(1500);
        PlayerCandidate a{QStringLiteral("org.mpris.MediaPlayer2.spotify"), QStringLiteral("Spotify"), true, true, 80, 0, 100};
        PlayerCandidate b{QStringLiteral("org.mpris.MediaPlayer2.strawberry"), QStringLiteral("Strawberry"), true, true, 98, 200, 200};
        QCOMPARE(sel.select({a}, 1000), a.busName);
        QCOMPARE(sel.select({a, b}, 1200), a.busName);  // starts hysteresis timer
        QCOMPARE(sel.select({a, b}, 2600), a.busName);  // 1400ms < 1500ms -> still locked on a
        QCOMPARE(sel.select({a, b}, 2800), b.busName);  // 1600ms >= 1500ms -> switches cleanly to b!

        // Remote album artwork URLs must NEVER be downloaded
        const QColor fallback(12, 34, 56);
        QCOMPARE(ArtworkPalette::extractAccent(QStringLiteral("https://example.com/cover.jpg"), fallback), fallback);

        // Local sidecar .lrc loading without scanning parent directory
        QTemporaryDir dir;
        QVERIFY(dir.isValid());
        const QString audioPath = dir.path() + QStringLiteral("/track.flac");
        const QString lrcPath = dir.path() + QStringLiteral("/track.lrc");
        QFile lrcFile(lrcPath);
        QVERIFY(lrcFile.open(QIODevice::WriteOnly));
        lrcFile.write("[00:01.00]Local sidecar line\n");
        lrcFile.close();
        TrackMetadata localMeta;
        localMeta.url = QUrl::fromLocalFile(audioPath).toString();
        localMeta.durationSec = 180;
        const auto localDoc = LocalLyrics::loadSidecarOrEmbedded(localMeta, true);
        QVERIFY(localDoc.isValid());
        QCOMPARE(localDoc.quality, SyncQuality::LineSynced);
        QCOMPARE(localDoc.lines[0].text, QStringLiteral("Local sidecar line"));
    }
};

QTEST_MAIN(LyricGlassTests)
#include "tst_lyricglass.moc"
