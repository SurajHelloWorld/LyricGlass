// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 SurajHelloWorld
#include "MusicClassifier.h"

#include <QRegularExpression>
#include <QUrl>

namespace lyricglass {

namespace {

bool matchesList(const QStringList &list, const QString &identity, const QString &desktop, const QString &bus) {
    const QString idL = identity.toLower();
    const QString deL = desktop.toLower();
    const QString bsL = bus.toLower();
    for (const QString &raw : list) {
        const QString item = raw.trimmed().toLower();
        if (item.isEmpty()) continue;
        if (idL.contains(item) || deL.contains(item) || bsL.contains(item)) return true;
    }
    return false;
}

bool hasAny(const QString &haystack, const QStringList &needles) {
    for (const auto &n : needles) {
        if (haystack.contains(n)) return true;
    }
    return false;
}

bool hasWordIndicator(const QString &text, const QString &pattern) {
    const QRegularExpression re(pattern, QRegularExpression::CaseInsensitiveOption);
    return re.match(text).hasMatch();
}

} // namespace

int MusicClassifier::thresholdFor(DetectionMode mode) {
    switch (mode) {
    case DetectionMode::Strict:     return 75;
    case DetectionMode::Balanced:   return 50;
    case DetectionMode::Permissive: return 30;
    case DetectionMode::Always:     return 0;
    }
    return 50;
}

PlayerTier MusicClassifier::classifyPlayerTier(const QString &identity, const QString &desktopEntry, const QString &busName) {
    const QString combined = (identity + ' ' + desktopEntry + ' ' + busName).toLower();
    static const QStringList kDedicated = {
        QStringLiteral("gapless"), QStringLiteral("g4music"), QStringLiteral("spotify"),
        QStringLiteral("strawberry"), QStringLiteral("elisa"), QStringLiteral("audacious"),
        QStringLiteral("rhythmbox"), QStringLiteral("clementine"), QStringLiteral("tauon"),
        QStringLiteral("deadbeef"), QStringLiteral("amberol"), QStringLiteral("lollypop"),
        QStringLiteral("quodlibet"), QStringLiteral("qmmp"), QStringLiteral("cmus"),
        QStringLiteral("musicpd"), QStringLiteral("mpd"), QStringLiteral("ncspot"),
        QStringLiteral("feishin"), QStringLiteral("nuclear"), QStringLiteral("tidal"),
        QStringLiteral("deezer"), QStringLiteral("applemusic"), QStringLiteral("youtubemusic"),
        QStringLiteral("ytmdesktop"), QStringLiteral("pear-desktop"), QStringLiteral("cider"),
    };
    if (hasAny(combined, kDedicated)) return PlayerTier::DedicatedMusic;

    static const QStringList kBrowsers = {
        QStringLiteral("chrome"), QStringLiteral("chromium"), QStringLiteral("brave"),
        QStringLiteral("firefox"), QStringLiteral("edge"), QStringLiteral("vivaldi"),
        QStringLiteral("opera"), QStringLiteral("zen"), QStringLiteral("librewolf"),
        QStringLiteral("plasma-browser-integration"),
    };
    if (hasAny(combined, kBrowsers)) return PlayerTier::Browser;

    static const QStringList kGeneral = {
        QStringLiteral("vlc"), QStringLiteral("mpv"), QStringLiteral("celluloid"),
        QStringLiteral("haruna"), QStringLiteral("smplayer"), QStringLiteral("totem"),
        QStringLiteral("mplayer"), QStringLiteral("dragon"), QStringLiteral("kodi"),
    };
    if (hasAny(combined, kGeneral)) return PlayerTier::GeneralMedia;

    return PlayerTier::Browser;
}

bool MusicClassifier::isMusicOrigin(const QString &urlStr) {
    if (urlStr.isEmpty()) return false;
    const QUrl url(urlStr);
    const QString host = url.host().toLower();
    static const QStringList kMusicHosts = {
        QStringLiteral("music.youtube.com"),
        QStringLiteral("open.spotify.com"),
        QStringLiteral("music.apple.com"),
        QStringLiteral("music.amazon."),
        QStringLiteral("soundcloud.com"),
        QStringLiteral("jiosaavn.com"),
        QStringLiteral("gaana.com"),
        QStringLiteral("listen.tidal.com"),
        QStringLiteral("tidal.com"),
        QStringLiteral("deezer.com"),
        QStringLiteral("bandcamp.com"),
        QStringLiteral("music.yandex."),
        QStringLiteral("wynk.in"),
        QStringLiteral("hungama.com"),
    };
    return hasAny(host, kMusicHosts);
}

ClassificationResult MusicClassifier::classify(const QString &identity,
                                                 const QString &desktopEntry,
                                                 const QString &busName,
                                                 const TrackMetadata &meta,
                                                 DetectionMode mode,
                                                 const QStringList &allowlist,
                                                 const QStringList &blocklist,
                                                 bool manualOverride) {
    ClassificationResult res;
    res.tier = classifyPlayerTier(identity, desktopEntry, busName);

    if (matchesList(blocklist, identity, desktopEntry, busName)) {
        res.score = 0;
        res.accepted = false;
        res.reasons << QStringLiteral("Blocked by user blocklist");
        return res;
    }

    if (manualOverride) {
        res.score = 100;
        res.accepted = true;
        res.reasons << QStringLiteral("Manual override enabled for this track");
        return res;
    }

    if (meta.title.trimmed().isEmpty()) {
        res.score = 0;
        res.accepted = false;
        res.reasons << QStringLiteral("Empty track title");
        return res;
    }

    int score = 0;
    const bool allowlisted = matchesList(allowlist, identity, desktopEntry, busName);
    if (allowlisted) {
        score += 60;
        res.reasons << QStringLiteral("Allowlisted app (+60)");
    }

    // 1. Player tier baseline
    if (res.tier == PlayerTier::DedicatedMusic) {
        score += 45;
        res.reasons << QStringLiteral("Dedicated music player (+45)");
    } else if (res.tier == PlayerTier::GeneralMedia) {
        score += 15;
        res.reasons << QStringLiteral("General media player (+15)");
    } else {
        res.reasons << QStringLiteral("Web browser / unknown player (+0)");
    }

    // 2. Origin / file extension signals
    const QString urlLow = meta.url.toLower();
    if (isMusicOrigin(meta.url)) {
        score += 45;
        res.reasons << QStringLiteral("Known music streaming origin (+45)");
    } else if (urlLow.startsWith(QStringLiteral("file://"))) {
        static const QStringList kAudioExts = {
            QStringLiteral(".flac"), QStringLiteral(".mp3"), QStringLiteral(".m4a"),
            QStringLiteral(".opus"), QStringLiteral(".ogg"), QStringLiteral(".wav"),
            QStringLiteral(".ape"), QStringLiteral(".wv"), QStringLiteral(".alac"),
            QStringLiteral(".aac"), QStringLiteral(".aiff"), QStringLiteral(".dsf"),
        };
        static const QStringList kVideoExts = {
            QStringLiteral(".mkv"), QStringLiteral(".mp4"), QStringLiteral(".avi"),
            QStringLiteral(".mov"), QStringLiteral(".wmv"), QStringLiteral(".flv"),
            QStringLiteral(".webm"),
        };
        if (hasAny(urlLow, kAudioExts)) {
            score += 30;
            res.reasons << QStringLiteral("Local audio file extension (+30)");
        } else if (hasAny(urlLow, kVideoExts) && res.tier != PlayerTier::DedicatedMusic) {
            score -= 35;
            res.reasons << QStringLiteral("Video file extension (-35)");
        }
    }

    // 3. Structured metadata richness
    const bool hasArtist = !meta.artist.trimmed().isEmpty();
    if (hasArtist) {
        score += 15;
        res.reasons << QStringLiteral("Artist + title metadata (+15)");
    }
    if (!meta.album.trimmed().isEmpty()) {
        score += 10;
        res.reasons << QStringLiteral("Album metadata (+10)");
    }
    if (meta.trackNumber > 0) {
        score += 8;
        res.reasons << QStringLiteral("Track number present (+8)");
    }
    if (meta.isrc.trimmed().size() == 12) {
        score += 25;
        res.reasons << QStringLiteral("Valid ISRC (+25)");
    }

    const QString titleLow = meta.title.toLower();
    const QString genreLow = meta.genre.toLower();
    const QString artistLow = meta.artist.toLower();
    const QString albumLow = meta.album.toLower();
    const QString allText = titleLow + ' ' + artistLow + ' ' + albumLow;

    // 4. Positive music markers (critical for official music videos on YouTube)
    if (hasWordIndicator(titleLow, QStringLiteral(R"(\b(official\s+(music\s+)?video|official\s+audio|lyric(?:s)?\s+video|music\s+video|full\s+audio|visualizer|unplugged|acoustic|remix|live\s+at)\b)"))) {
        score += 30;
        res.reasons << QStringLiteral("Official music/song indicator (+30)");
    }
    if (artistLow.contains(QStringLiteral("vevo")) || artistLow.endsWith(QStringLiteral("- topic"))) {
        score += 25;
        res.reasons << QStringLiteral("Music channel indicator (+25)");
    }

    static const QStringList kSpokenGenres = {
        QStringLiteral("podcast"), QStringLiteral("audiobook"), QStringLiteral("news"),
        QStringLiteral("spoken"), QStringLiteral("comedy"), QStringLiteral("lecture"),
        QStringLiteral("talk"), QStringLiteral("speech"), QStringLiteral("interview"),
    };
    if (!genreLow.isEmpty()) {
        if (hasAny(genreLow, kSpokenGenres)) {
            score -= 60;
            res.reasons << QStringLiteral("Spoken-word genre (-60)");
        } else {
            score += 10;
            res.reasons << QStringLiteral("Music genre tag (+10)");
        }
    }

    // 5. Negative non-music content indicators
    if (hasWordIndicator(allText, QStringLiteral(R"(\b(podcast|audiobook|how\s+to|tutorial|walkthrough|gameplay|let'?s\s+play|review|unboxing|interview|lecture|webinar|keynote|livestream|stream\s+highlights|episode|ep\.?\s*\d+|chapter\s+\d+|season\s+\d+|s\d+e\d+|trailer|teaser|vlog|reaction|news|debate|press\s+conference|advertisement|sponsored|zoom|meet\s+call)\b)"))) {
        score -= 45;
        res.reasons << QStringLiteral("Non-music content indicator (-45)");
    }

    // 6. Duration heuristic (supporting signal only — never decisive alone!)
    if (meta.durationSec > 0) {
        if (meta.durationSec < 35) {
            score -= 50;
            res.reasons << QStringLiteral("Very short clip / likely ad <35s (-50)");
        } else if (meta.durationSec >= 60 && meta.durationSec <= 600) {
            score += 5;
            res.reasons << QStringLiteral("Typical song duration (+5)");
        } else if (meta.durationSec > 900 && res.tier != PlayerTier::DedicatedMusic && meta.isrc.isEmpty()) {
            score -= 25;
            res.reasons << QStringLiteral("Long non-dedicated media >15m (-25)");
        }
    }

    res.score = qBound(0, score, 100);
    const int thr = thresholdFor(mode);
    res.accepted = res.score >= thr;
    return res;
}

} // namespace lyricglass
