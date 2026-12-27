// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 SurajHelloWorld
#pragma once

#include "HelperClient.h"
#include "LyricsCache.h"
#include "LyricsTypes.h"
#include "MprisWatcher.h"
#include "MusicClassifier.h"
#include "SecretStore.h"
#include "SessionSelector.h"
#include "SyncClock.h"

#include <QColor>
#include <QObject>
#include <QTimer>
#include <QVariantList>

namespace lyricglass {

// QML-facing controller for LyricGlass Plasma 6 widget.
class LyricGlassController : public QObject {
    Q_OBJECT

    Q_PROPERTY(bool visible READ shouldShowWidget NOTIFY stateChanged)
    Q_PROPERTY(bool dimmed READ isDimmed NOTIFY stateChanged)
    Q_PROPERTY(bool loading READ isLoading NOTIFY loadingChanged)
    Q_PROPERTY(bool playing READ isPlaying NOTIFY stateChanged)
    Q_PROPERTY(bool hasLyrics READ hasLyrics NOTIFY lyricsChanged)
    Q_PROPERTY(bool wordSynced READ isWordSynced NOTIFY lyricsChanged)
    Q_PROPERTY(bool lineSynced READ isLineSynced NOTIFY lyricsChanged)

    Q_PROPERTY(QString trackTitle READ trackTitle NOTIFY trackChanged)
    Q_PROPERTY(QString trackArtist READ trackArtist NOTIFY trackChanged)
    Q_PROPERTY(QString trackAlbum READ trackAlbum NOTIFY trackChanged)
    Q_PROPERTY(QString artUrl READ artUrl NOTIFY trackChanged)
    Q_PROPERTY(QString activePlayer READ activePlayerIdentity NOTIFY trackChanged)
    Q_PROPERTY(QString activeBusName READ activeBusName NOTIFY trackChanged)
    Q_PROPERTY(QString lockedBusName READ lockedBusName WRITE setLockedBusName NOTIFY stateChanged)
    Q_PROPERTY(QString providerName READ providerName NOTIFY lyricsChanged)
    Q_PROPERTY(QString providerUrl READ providerUrl NOTIFY lyricsChanged)
    Q_PROPERTY(QString syncFormat READ syncFormat NOTIFY lyricsChanged)
    Q_PROPERTY(int confidenceScore READ confidenceScore NOTIFY trackChanged)
    Q_PROPERTY(QStringList detectionReasons READ detectionReasons NOTIFY trackChanged)
    Q_PROPERTY(QString wallpaperPath READ wallpaperPath NOTIFY wallpaperChanged)
    Q_PROPERTY(QColor accentColor READ accentColor NOTIFY trackChanged)

    Q_PROPERTY(qint64 positionMs READ positionMs NOTIFY positionChanged)
    Q_PROPERTY(qint64 durationMs READ durationMs NOTIFY trackChanged)
    Q_PROPERTY(int activeLineIndex READ activeLineIndex NOTIFY positionChanged)
    Q_PROPERTY(int activeWordIndex READ activeWordIndex NOTIFY positionChanged)
    Q_PROPERTY(QVariantList lines READ linesVariant NOTIFY lyricsChanged)
    Q_PROPERTY(QVariantList availablePlayers READ availablePlayersVariant NOTIFY playersChanged)

    Q_PROPERTY(bool canPlayPause READ canPlayPause NOTIFY trackChanged)
    Q_PROPERTY(bool canGoNext READ canGoNext NOTIFY trackChanged)
    Q_PROPERTY(bool canGoPrevious READ canGoPrevious NOTIFY trackChanged)
    Q_PROPERTY(bool canSeek READ canSeek NOTIFY trackChanged)

    // Configurable settings bound from KConfig / QML
    Q_PROPERTY(bool enabled READ enabled WRITE setEnabled NOTIFY configChanged)
    Q_PROPERTY(int detectionMode READ detectionMode WRITE setDetectionMode NOTIFY configChanged)
    Q_PROPERTY(int pauseHideSeconds READ pauseHideSeconds WRITE setPauseHideSeconds NOTIFY configChanged)
    Q_PROPERTY(bool offlineOnly READ offlineOnly WRITE setOfflineOnly NOTIFY configChanged)
    Q_PROPERTY(bool allowLocalLyrics READ allowLocalLyrics WRITE setAllowLocalLyrics NOTIFY configChanged)
    Q_PROPERTY(bool preferWordSync READ preferWordSync WRITE setPreferWordSync NOTIFY configChanged)
    Q_PROPERTY(int globalOffsetMs READ globalOffsetMs WRITE setGlobalOffsetMs NOTIFY configChanged)
    Q_PROPERTY(int trackOffsetMs READ trackOffsetMs WRITE setTrackOffsetMs NOTIFY positionChanged)
    Q_PROPERTY(QStringList allowlist READ allowlist WRITE setAllowlist NOTIFY configChanged)
    Q_PROPERTY(QStringList blocklist READ blocklist WRITE setBlocklist NOTIFY configChanged)
    Q_PROPERTY(QStringList enabledProviders READ enabledProviders WRITE setEnabledProviders NOTIFY configChanged)
    Q_PROPERTY(int hideBehaviorNoLyrics READ hideBehaviorNoLyrics WRITE setHideBehaviorNoLyrics NOTIFY configChanged)
    Q_PROPERTY(int cacheMaxMB READ cacheMaxMB WRITE setCacheMaxMB NOTIFY configChanged)
    Q_PROPERTY(int cacheExpireDays READ cacheExpireDays WRITE setCacheExpireDays NOTIFY configChanged)

    Q_PROPERTY(bool usingKWallet READ usingKWallet CONSTANT)

public:
    explicit LyricGlassController(QObject *parent = nullptr);

    bool shouldShowWidget() const;
    bool isDimmed() const { return m_dimmed; }
    bool isLoading() const { return m_loadingVisible; }
    bool isPlaying() const { return m_clock.isPlaying(); }
    bool hasLyrics() const { return m_doc.isValid(); }
    bool isWordSynced() const { return m_doc.quality >= SyncQuality::WordSynced; }
    bool isLineSynced() const { return m_doc.quality >= SyncQuality::LineSynced; }

    QString trackTitle() const { return m_currentTrack.title; }
    QString trackArtist() const { return m_currentTrack.artist; }
    QString trackAlbum() const { return m_currentTrack.album; }
    QString artUrl() const { return m_currentTrack.artUrl.startsWith(QStringLiteral("file://")) ? m_currentTrack.artUrl : QString{}; }
    QString activePlayerIdentity() const { return m_activeIdentity; }
    QString activeBusName() const { return m_activeBus; }
    QString lockedBusName() const { return m_selector.lockedBusName(); }
    void setLockedBusName(const QString &busName);

    QString providerName() const { return m_doc.provider; }
    QString providerUrl() const { return m_doc.providerUrl; }
    QString syncFormat() const { return m_doc.format; }
    int confidenceScore() const { return m_confidence.score; }
    QStringList detectionReasons() const { return m_confidence.reasons; }
    QString wallpaperPath() const { return m_wallpaperPath; }
    QColor accentColor() const { return m_accent; }

    qint64 positionMs() const { return m_clock.effectivePositionMs(); }
    qint64 durationMs() const { return m_currentTrack.durationMs; }
    int activeLineIndex() const { return m_activeLine; }
    int activeWordIndex() const { return m_activeWord; }
    QVariantList linesVariant() const;
    QVariantList availablePlayersVariant() const;

    bool canPlayPause() const { return m_canPlayPause; }
    bool canGoNext() const { return m_canGoNext; }
    bool canGoPrevious() const { return m_canGoPrevious; }
    bool canSeek() const { return m_canSeek; }

    bool enabled() const { return m_enabled; }
    void setEnabled(bool v);
    int detectionMode() const { return int(m_mode); }
    void setDetectionMode(int v);
    int pauseHideSeconds() const { return m_pauseHideSec; }
    void setPauseHideSeconds(int v);
    bool offlineOnly() const { return m_offlineOnly; }
    void setOfflineOnly(bool v);
    bool allowLocalLyrics() const { return m_allowLocal; }
    void setAllowLocalLyrics(bool v);
    bool preferWordSync() const { return m_preferWordSync; }
    void setPreferWordSync(bool v);
    int globalOffsetMs() const { return int(m_clock.globalOffsetMs()); }
    void setGlobalOffsetMs(int v);
    int trackOffsetMs() const { return int(m_clock.trackOffsetMs()); }
    void setTrackOffsetMs(int v);
    QStringList allowlist() const { return m_allowlist; }
    void setAllowlist(const QStringList &v);
    QStringList blocklist() const { return m_blocklist; }
    void setBlocklist(const QStringList &v);
    QStringList enabledProviders() const { return m_enabledProviders; }
    void setEnabledProviders(const QStringList &v);
    int hideBehaviorNoLyrics() const { return m_hideBehaviorNoLyrics; }
    void setHideBehaviorNoLyrics(int v);
    int cacheMaxMB() const { return m_cacheMaxMB; }
    void setCacheMaxMB(int v);
    int cacheExpireDays() const { return m_cacheExpireDays; }
    void setCacheExpireDays(int v);
    bool usingKWallet() const { return m_secrets.usingKWallet(); }

    Q_INVOKABLE void start();
    Q_INVOKABLE void playPause();
    Q_INVOKABLE void nextTrack();
    Q_INVOKABLE void previousTrack();
    Q_INVOKABLE void seekToMs(qint64 ms);
    Q_INVOKABLE void refreshLyrics();
    Q_INVOKABLE void forceShowCurrentTrack();
    Q_INVOKABLE void hideTemporarily();
    Q_INVOKABLE void clearLyricsCache();
    Q_INVOKABLE void refreshWallpaper();
    Q_INVOKABLE void saveSecret(const QString &key, const QString &value);
    Q_INVOKABLE QString readSecret(const QString &key) const;
    Q_INVOKABLE void clearAllSecrets();

signals:
    void stateChanged();
    void loadingChanged();
    void trackChanged();
    void lyricsChanged();
    void positionChanged();
    void playersChanged();
    void wallpaperChanged();
    void configChanged();

private slots:
    void onSessionsChanged();
    void onSeeked(const QString &busName, qint64 posMs);
    void onFrameTick();
    void onPartialResult(quint64 ticket, const lyricglass::LyricsDocument &doc);
    void onLookupFinished(const lyricglass::LookupResult &res);

private:
    void applySelectedSession(const MprisSession &s, const ClassificationResult &cls);
    void clearPlaybackState();
    void triggerLyricsLookup(bool forceRefresh);
    void updateFrameTimer();
    void setLoadingActive(bool loading);
    void updateHighlight();

    MprisWatcher m_mpris;
    SessionSelector m_selector;
    SyncClock m_clock;
    LyricsCache m_cache;
    SecretStore m_secrets;
    HelperClient m_helper;

    QTimer m_frameTimer;
    QTimer m_pauseHideTimer;
    QTimer m_loaderDelayTimer;
    QTimer m_hysteresisTimer;
    QTimer m_metadataWaitTimer;
    QElapsedTimer m_tickWatch;
    qint64 m_lastTickMonoMs = 0;

    QString m_activeBus;
    QString m_activeIdentity;
    QString m_currentKey;
    QString m_wallpaperPath;
    QColor m_accent{92, 214, 208};
    TrackMetadata m_currentTrack;
    ClassificationResult m_confidence;
    LyricsDocument m_doc;

    quint64 m_generation = 0;
    int m_activeLine = -1;
    int m_activeWord = -1;
    bool m_dimmed = false;
    bool m_hiddenByPause = false;
    bool m_hiddenTemporarily = false;
    bool m_lookupInFlight = false;
    bool m_loadingVisible = false;
    bool m_manualOverride = false;
    QString m_overrideKey;

    bool m_canPlayPause = false;
    bool m_canGoNext = false;
    bool m_canGoPrevious = false;
    bool m_canSeek = false;

    // Config
    bool m_enabled = true;
    DetectionMode m_mode = DetectionMode::Balanced;
    int m_pauseHideSec = 10;
    bool m_offlineOnly = false;
    bool m_allowLocal = true;
    bool m_preferWordSync = true;
    QStringList m_allowlist;
    QStringList m_blocklist;
    QStringList m_enabledProviders;
    int m_hideBehaviorNoLyrics = 0; // 0=hide, 1=title+artist, 2=artwork, 3=instrumental
    int m_cacheMaxMB = 64;
    int m_cacheExpireDays = 30;
};

} // namespace lyricglass
