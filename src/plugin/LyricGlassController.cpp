// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 SurajHelloWorld
#include "LyricGlassController.h"

#include "ArtworkPalette.h"
#include "LocalLyrics.h"
#include "WallpaperProvider.h"

#include <QDateTime>
#include <QVariantMap>

namespace lyricglass {

LyricGlassController::LyricGlassController(QObject *parent)
    : QObject(parent) {
    m_frameTimer.setInterval(16); // ~60 Hz only when visible & playing
    m_frameTimer.setTimerType(Qt::PreciseTimer);
    connect(&m_frameTimer, &QTimer::timeout, this, &LyricGlassController::onFrameTick);

    m_pauseHideTimer.setSingleShot(true);
    connect(&m_pauseHideTimer, &QTimer::timeout, this, [this]() {
        m_hiddenByPause = true;
        updateFrameTimer();
        emit stateChanged();
    });

    m_loaderDelayTimer.setSingleShot(true);
    m_loaderDelayTimer.setInterval(300);
    connect(&m_loaderDelayTimer, &QTimer::timeout, this, [this]() {
        if (m_lookupInFlight && !m_doc.isValid()) {
            m_loadingVisible = true;
            emit loadingChanged();
        }
    });

    m_hysteresisTimer.setSingleShot(true);
    m_hysteresisTimer.setInterval(1550);
    connect(&m_hysteresisTimer, &QTimer::timeout, this, &LyricGlassController::onSessionsChanged);

    m_metadataWaitTimer.setSingleShot(true);
    m_metadataWaitTimer.setInterval(1200);
    connect(&m_metadataWaitTimer, &QTimer::timeout, this, [this]() {
        if (!m_activeBus.isEmpty() && !m_doc.isValid() && !m_lookupInFlight) {
            triggerLyricsLookup(false);
        }
    });
    m_tickWatch.start();
    m_lastTickMonoMs = m_tickWatch.elapsed();

    connect(&m_mpris, &MprisWatcher::sessionsChanged, this, &LyricGlassController::onSessionsChanged);
    connect(&m_mpris, &MprisWatcher::seeked, this, &LyricGlassController::onSeeked);
    connect(&m_helper, &HelperClient::partialResult, this, &LyricGlassController::onPartialResult);
    connect(&m_helper, &HelperClient::finished, this, &LyricGlassController::onLookupFinished);
}

void LyricGlassController::start() {
    refreshWallpaper();
    m_mpris.start();
}

bool LyricGlassController::shouldShowWidget() const {
    if (!m_enabled || m_activeBus.isEmpty() || m_hiddenByPause || m_hiddenTemporarily) return false;
    if (m_doc.isValid()) return true;
    if (m_loadingVisible || m_lookupInFlight) return true;
    // When lookup completed with no lyrics, obey hideBehaviorNoLyrics (0 = stay hidden).
    return m_hideBehaviorNoLyrics != 0;
}

QVariantList LyricGlassController::linesVariant() const {
    QVariantList list;
    list.reserve(m_doc.lines.size());
    for (const auto &l : m_doc.lines) {
        QVariantList words;
        words.reserve(l.words.size());
        for (const auto &w : l.words) {
            words.append(QVariantMap{
                {QStringLiteral("beginMs"), w.beginMs},
                {QStringLiteral("endMs"), w.endMs},
                {QStringLiteral("startChar"), w.startChar},
                {QStringLiteral("endChar"), w.endChar},
                {QStringLiteral("text"), w.text},
            });
        }
        list.append(QVariantMap{
            {QStringLiteral("startMs"), l.startMs},
            {QStringLiteral("endMs"), l.endMs},
            {QStringLiteral("text"), l.text},
            {QStringLiteral("isRtl"), l.isRtl},
            {QStringLiteral("isBg"), l.isBackground},
            {QStringLiteral("translation"), l.translation},
            {QStringLiteral("words"), words},
        });
    }
    return list;
}

QVariantList LyricGlassController::availablePlayersVariant() const {
    QVariantList out;
    for (const auto &s : m_mpris.sessions()) {
        const auto cls = MusicClassifier::classify(s.identity, s.desktopEntry, s.busName, s.metadata, m_mode, m_allowlist, m_blocklist);
        out.append(QVariantMap{
            {QStringLiteral("busName"), s.busName},
            {QStringLiteral("identity"), s.identity.isEmpty() ? s.busName : s.identity},
            {QStringLiteral("status"), s.playbackStatus},
            {QStringLiteral("score"), cls.score},
            {QStringLiteral("accepted"), cls.accepted},
            {QStringLiteral("title"), s.metadata.title},
            {QStringLiteral("active"), s.busName == m_activeBus},
            {QStringLiteral("locked"), s.busName == m_selector.lockedBusName()},
        });
    }
    return out;
}

void LyricGlassController::onSessionsChanged() {
    emit playersChanged();
    if (!m_enabled) {
        clearPlaybackState();
        return;
    }

    QList<PlayerCandidate> candidates;
    QHash<QString, ClassificationResult> clsMap;
    const auto allSessions = m_mpris.sessions();
    const qint64 now = QDateTime::currentMSecsSinceEpoch();

    for (const auto &s : allSessions) {
        const QString key = LyricsCache::computeKey(s.metadata);
        const bool isOverridden = m_manualOverride && key == m_overrideKey;
        const auto cls = MusicClassifier::classify(s.identity, s.desktopEntry, s.busName,
                                                   s.metadata, m_mode, m_allowlist, m_blocklist, isOverridden);
        clsMap.insert(s.busName, cls);
        PlayerCandidate pc;
        pc.busName = s.busName;
        pc.identity = s.identity;
        pc.playing = (s.playbackStatus == QLatin1String("Playing"));
        pc.acceptedAsMusic = cls.accepted && s.playbackStatus != QLatin1String("Stopped");
        pc.confidence = cls.score;
        pc.lastActiveMs = s.lastUpdatedMs;
        candidates.append(pc);
    }

    const QString prevActive = m_activeBus;
    const QString selected = m_selector.select(candidates, now);
    if (selected != prevActive && !selected.isEmpty() && !prevActive.isEmpty()) {
        // Schedule re-evaluation in case a higher-ranked challenger is waiting on hysteresis.
        m_hysteresisTimer.start();
    }

    if (selected.isEmpty()) {
        clearPlaybackState();
        return;
    }

    const MprisSession session = m_mpris.session(selected);
    applySelectedSession(session, clsMap.value(selected));
}

void LyricGlassController::applySelectedSession(const MprisSession &s, const ClassificationResult &cls) {
    const QString newKey = LyricsCache::computeKey(s.metadata);
    const bool trackChangedFlag = (s.busName != m_activeBus) || (newKey != m_currentKey);
    const bool isPlaying = (s.playbackStatus == QLatin1String("Playing"));

    m_activeBus = s.busName;
    m_activeIdentity = s.identity.isEmpty() ? s.busName : s.identity;
    m_confidence = cls;
    m_canPlayPause = s.canPlay || s.canPause;
    m_canGoNext = s.canGoNext;
    m_canGoPrevious = s.canGoPrevious;
    m_canSeek = s.canSeek && !s.trackId.isEmpty();

    if (trackChangedFlag) {
        // Cancel obsolete lookup immediately so stale lyrics never overwrite the new track.
        if (m_lookupInFlight) m_helper.cancel(m_generation);
        ++m_generation;
        m_lookupInFlight = false;
        setLoadingActive(false);

        m_currentKey = newKey;
        m_currentTrack = s.metadata;
        m_doc = {};
        m_activeLine = -1;
        m_activeWord = -1;
        m_hiddenTemporarily = false;
        m_accent = ArtworkPalette::extractAccent(s.metadata.artUrl);
        m_clock.anchor(s.positionMs, isPlaying, s.rate);
        m_clock.setTrackOffsetMs(m_cache.loadTrackOffset(m_currentKey));

        emit trackChanged();
        emit lyricsChanged();
        m_mpris.refreshPosition(m_activeBus);
        m_metadataWaitTimer.stop();
        if (m_currentTrack.durationSec <= 0 && !m_currentTrack.artist.trimmed().isEmpty()) {
            // Give browsers/players a short window to supply late mpris:length metadata.
            m_metadataWaitTimer.start();
        } else {
            triggerLyricsLookup(false);
        }
    } else {
        m_currentTrack.artUrl = s.metadata.artUrl;
        m_clock.setPlaying(isPlaying);
        m_clock.setRate(s.rate);
        emit trackChanged();
    }

    if (isPlaying) {
        m_dimmed = false;
        m_hiddenByPause = false;
        m_pauseHideTimer.stop();
    } else {
        m_dimmed = true;
        if (!m_pauseHideTimer.isActive() && !m_hiddenByPause) {
            m_pauseHideTimer.start(m_pauseHideSec * 1000);
        }
    }

    updateFrameTimer();
    emit stateChanged();
}

void LyricGlassController::onSeeked(const QString &busName, qint64 posMs) {
    if (busName != m_activeBus) return;
    m_clock.seek(posMs);
    updateHighlight();
    emit positionChanged();
}

void LyricGlassController::clearPlaybackState() {
    if (m_activeBus.isEmpty() && !m_doc.isValid()) return;
    if (m_lookupInFlight) m_helper.cancel(m_generation);
    ++m_generation;
    m_lookupInFlight = false;
    setLoadingActive(false);
    m_pauseHideTimer.stop();
    m_metadataWaitTimer.stop();
    m_activeBus.clear();
    m_activeIdentity.clear();
    m_currentKey.clear();
    m_currentTrack = {};
    m_confidence = {};
    m_doc = {};
    m_activeLine = -1;
    m_activeWord = -1;
    m_dimmed = false;
    m_hiddenByPause = false;
    m_clock.reset();
    updateFrameTimer();
    emit trackChanged();
    emit lyricsChanged();
    emit stateChanged();
}

void LyricGlassController::triggerLyricsLookup(bool forceRefresh) {
    if (m_activeBus.isEmpty() || !m_currentTrack.isMinimalValid()) return;
    const quint64 ticket = m_generation;

    // Tier 1: Local sidecar (.ttml/.elrc/.lrc) and optional embedded tags.
    LyricsDocument localDoc = LocalLyrics::loadSidecarOrEmbedded(m_currentTrack, m_allowLocal);
    if (localDoc.quality >= SyncQuality::WordSynced) {
        m_doc = std::move(localDoc);
        setLoadingActive(false);
        updateHighlight();
        emit lyricsChanged();
        emit stateChanged();
        return;
    }

    // Tier 2: Check atomic XDG cache.
    const CacheEntry ce = m_cache.load(m_currentKey, m_cacheExpireDays);
    if (!forceRefresh && ce.hit) {
        if (ce.negativeHit && !localDoc.isValid()) {
            setLoadingActive(false);
            emit stateChanged();
            return;
        }
        if (ce.document.quality >= SyncQuality::WordSynced) {
            m_doc = ce.document;
            setLoadingActive(false);
            updateHighlight();
            emit lyricsChanged();
            emit stateChanged();
            return;
        }
        if (int(ce.document.quality) > int(localDoc.quality)) {
            localDoc = ce.document;
        }
    }

    // Show available line-synced/plain fallback immediately while upgrading in background.
    if (localDoc.isValid()) {
        m_doc = localDoc;
        updateHighlight();
        emit lyricsChanged();
        emit stateChanged();
    }

    if (m_offlineOnly) {
        setLoadingActive(false);
        return;
    }

    LookupRequest req;
    req.ticket = ticket;
    req.title = m_currentTrack.title;
    req.artist = m_currentTrack.artist;
    req.album = m_currentTrack.album;
    req.isrc = m_currentTrack.isrc;
    req.durationSec = m_currentTrack.durationSec;
    req.preferWordSync = m_preferWordSync;
    req.offlineOnly = m_offlineOnly;
    req.enabledProviders = m_enabledProviders;
    req.lrcRedContact = m_secrets.read(QStringLiteral("lrcred.contact"));
    req.betterLyricsKey = m_secrets.read(QStringLiteral("betterlyrics.key"));

    m_lookupInFlight = true;
    if (!m_doc.isValid()) m_loaderDelayTimer.start();
    m_helper.lookup(req);
    emit stateChanged();
}

void LyricGlassController::onPartialResult(quint64 ticket, const LyricsDocument &doc) {
    if (ticket != m_generation || !doc.isValid()) return;
    if (int(doc.quality) > int(m_doc.quality)) {
        m_doc = doc;
        setLoadingActive(false);
        updateHighlight();
        emit lyricsChanged();
        emit stateChanged();
    }
}

void LyricGlassController::onLookupFinished(const LookupResult &res) {
    if (res.ticket != m_generation) return; // Stale response unconditionally discarded!
    m_lookupInFlight = false;
    setLoadingActive(false);

    if (res.ok && res.document.isValid() && int(res.document.quality) >= int(m_doc.quality)) {
        m_doc = res.document;
        m_cache.save(m_currentKey, m_doc, m_clock.trackOffsetMs());
        m_cache.enforceMaxSizeMB(m_cacheMaxMB);
        updateHighlight();
        emit lyricsChanged();
    } else if (!res.ok && !res.transientError && !m_doc.isValid()) {
        // Short-lived negative cache (1 hour) only for genuine misses — never transient failures!
        m_cache.saveNegative(m_currentKey, 3600);
    }
    updateFrameTimer();
    emit stateChanged();
}

void LyricGlassController::setLoadingActive(bool loading) {
    if (!loading) {
        m_loaderDelayTimer.stop();
        if (m_loadingVisible) {
            m_loadingVisible = false;
            emit loadingChanged();
        }
    }
}

void LyricGlassController::updateFrameTimer() {
    const bool run = shouldShowWidget() && m_clock.isPlaying() && m_doc.quality >= SyncQuality::LineSynced;
    if (run && !m_frameTimer.isActive()) m_frameTimer.start();
    else if (!run && m_frameTimer.isActive()) m_frameTimer.stop();
}

void LyricGlassController::onFrameTick() {
    const qint64 now = m_tickWatch.elapsed();
    if (m_lastTickMonoMs > 0 && (now - m_lastTickMonoMs) > 2000 && !m_activeBus.isEmpty()) {
        // Likely resumed from system sleep or event-loop stall — re-anchor immediately.
        m_mpris.refreshPosition(m_activeBus);
    }
    m_lastTickMonoMs = now;
    updateHighlight();
    emit positionChanged();
}

void LyricGlassController::updateHighlight() {
    if (m_doc.quality < SyncQuality::LineSynced) {
        m_activeLine = -1;
        m_activeWord = -1;
        return;
    }
    const qint64 eff = m_clock.effectivePositionMs();
    m_activeLine = m_doc.activeLineAt(eff);
    m_activeWord = m_doc.activeWordAt(m_activeLine, eff);
}

// ── Actions & Setters ──
void LyricGlassController::playPause() { m_mpris.playPause(m_activeBus); }
void LyricGlassController::nextTrack() { m_mpris.next(m_activeBus); }
void LyricGlassController::previousTrack() { m_mpris.previous(m_activeBus); }
void LyricGlassController::seekToMs(qint64 ms) {
    m_mpris.seekTo(m_activeBus, ms);
    m_clock.seek(ms);
    updateHighlight();
    emit positionChanged();
}
void LyricGlassController::refreshLyrics() { ++m_generation; triggerLyricsLookup(true); }
void LyricGlassController::forceShowCurrentTrack() {
    m_manualOverride = true;
    m_overrideKey = m_currentKey;
    m_hiddenTemporarily = false;
    onSessionsChanged();
}
void LyricGlassController::hideTemporarily() { m_hiddenTemporarily = true; updateFrameTimer(); emit stateChanged(); }
void LyricGlassController::clearLyricsCache() { m_cache.clearAll(); }
void LyricGlassController::refreshWallpaper() {
    const QString p = WallpaperProvider::resolveStaticWallpaperPath();
    if (p != m_wallpaperPath) { m_wallpaperPath = p; emit wallpaperChanged(); }
}
void LyricGlassController::saveSecret(const QString &key, const QString &value) { m_secrets.write(key, value); }
QString LyricGlassController::readSecret(const QString &key) const { return m_secrets.read(key); }
void LyricGlassController::clearAllSecrets() { m_secrets.clearAll(); }

void LyricGlassController::setLockedBusName(const QString &busName) {
    m_selector.setLockedBusName(busName);
    onSessionsChanged();
}
void LyricGlassController::setEnabled(bool v) { if (m_enabled == v) return; m_enabled = v; emit configChanged(); onSessionsChanged(); }
void LyricGlassController::setDetectionMode(int v) { m_mode = DetectionMode(qBound(0, v, 3)); emit configChanged(); onSessionsChanged(); }
void LyricGlassController::setPauseHideSeconds(int v) { m_pauseHideSec = qBound(1, v, 120); emit configChanged(); }
void LyricGlassController::setOfflineOnly(bool v) { m_offlineOnly = v; emit configChanged(); }
void LyricGlassController::setAllowLocalLyrics(bool v) { m_allowLocal = v; emit configChanged(); }
void LyricGlassController::setPreferWordSync(bool v) { m_preferWordSync = v; emit configChanged(); }
void LyricGlassController::setGlobalOffsetMs(int v) { m_clock.setGlobalOffsetMs(v); updateHighlight(); emit configChanged(); emit positionChanged(); }
void LyricGlassController::setTrackOffsetMs(int v) {
    m_clock.setTrackOffsetMs(v);
    if (!m_currentKey.isEmpty()) m_cache.saveTrackOffset(m_currentKey, m_clock.trackOffsetMs());
    updateHighlight();
    emit positionChanged();
}
void LyricGlassController::setAllowlist(const QStringList &v) { m_allowlist = v; emit configChanged(); onSessionsChanged(); }
void LyricGlassController::setBlocklist(const QStringList &v) { m_blocklist = v; emit configChanged(); onSessionsChanged(); }
void LyricGlassController::setEnabledProviders(const QStringList &v) { m_enabledProviders = v; emit configChanged(); }
void LyricGlassController::setHideBehaviorNoLyrics(int v) { m_hideBehaviorNoLyrics = qBound(0, v, 3); emit configChanged(); emit stateChanged(); }
void LyricGlassController::setCacheMaxMB(int v) { m_cacheMaxMB = qBound(8, v, 1024); emit configChanged(); }
void LyricGlassController::setCacheExpireDays(int v) { m_cacheExpireDays = qBound(1, v, 365); emit configChanged(); }

} // namespace lyricglass
