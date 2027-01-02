// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 SurajHelloWorld
// Pure-QML KDE Plasma 6 edition of LyricGlass (KDE Store 1-click install).
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import org.kde.kirigami as Kirigami
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasmoid
import org.kde.plasma.components as PlasmaComponents
import org.kde.plasma.private.mpris as Mpris

import "components"
import "js/Classifier.js" as Classifier
import "js/Matcher.js" as Matcher
import "js/Parsers.js" as Parsers
import "js/Providers.js" as Providers
import "js/Cache.js" as Cache

PlasmoidItem {
    id: root

    // Completely transparent desktop container — no Plasma frame, border, or empty box.
    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground

    readonly property bool isPanel: Plasmoid.formFactor === PlasmaCore.Types.Horizontal
                                 || Plasmoid.formFactor === PlasmaCore.Types.Vertical
    readonly property bool inEditMode: Boolean(Plasmoid.containment && Plasmoid.containment.editMode)

    // ToolTip properties belong directly on PlasmoidItem in Plasma 6.
    toolTipMainText: root.widgetVisible ? root.trackTitle : i18n("LyricGlass")
    toolTipSubText: root.widgetVisible
        ? (root.trackArtist + (root.providerName.length > 0 ? " · " + root.providerName + (root.syncModeLabel.length > 0 ? " · " + root.syncModeLabel : "") : ""))
        : i18n("Waiting for music")

    readonly property string syncModeLabel: {
        if (!root.hasLyrics) return "";
        if (root.lyricsQuality >= 3) return i18n("Word");
        if (root.lyricsQuality === 2) return i18n("Line");
        return i18n("Plain");
    }

    readonly property string effectiveEnabledProviders: Providers.normalizeEnabledProviders(Plasmoid.configuration.enabledProviders)

    // Active player & playback state
    property var activePlayer: null
    property string activePlayerKey: ""
    property string lockedPlayerKey: ""
    property string pendingPlayerKey: ""
    property double pendingSinceMs: 0

    property string trackKey: ""
    property string trackTitle: ""
    property string trackArtist: ""
    property string trackAlbum: ""
    property string localArtUrl: ""
    property double durationSec: 0
    property bool playing: false
    property bool paused: false
    property bool canGoNext: false
    property bool canGoPrevious: false
    property bool canPlayPause: false
    property bool canSeek: false

    // Synchronized lyrics state
    property int fetchTicket: 0
    property var lines: []
    property bool hasLyrics: false
    property bool isWordSynced: false
    property int lyricsQuality: 0
    property int activeLineIndex: -1
    property string providerName: ""
    property int trackOffsetMs: 0
    property bool lookupComplete: false
    property bool lookupInFlight: false
    property bool showLoader: false

    // Visibility & classification state
    property bool classificationAccepted: false
    property string manualOverrideKey: ""
    property string tempHiddenKey: ""
    property bool dimmed: false
    property bool pauseExpired: false

    // Monotonic playback clock interpolation
    property double anchorPosMs: 0
    property double anchorWallMs: 0
    property double anchorRate: 1.0
    property double positionMs: 0
    property double lastTickWallMs: 0
    property double _posReqSentMs: 0

    readonly property bool activePlayerIsBrowser: {
        if (!root.activePlayer) return false;
        return Classifier.classifyPlayerTier(root.activePlayer.identity, root.activePlayer.desktopEntry) === "browser";
    }
    readonly property int browserOffsetMs: root.activePlayerIsBrowser ? Number(Plasmoid.configuration.browserOffsetMs || 0) : 0
    readonly property int totalOffsetMs: Number(Plasmoid.configuration.globalOffsetMs || 0) + root.browserOffsetMs + root.trackOffsetMs

    readonly property color resolvedAccentColor: {
        var mode = Plasmoid.configuration.colorSchemeMode;
        if (mode === 1) return "#ffffff";
        if (mode === 2) return "#d8dee9";
        if (mode === 3) return "#f5b971";
        if (mode === 4) return "#7dd3fc";
        if (mode === 5) return "#1e293b";
        if (mode === 6) {
            var c = String(Plasmoid.configuration.customAccentColor || "").trim();
            return c.length > 0 ? c : "#5cd6d0";
        }
        return Kirigami.Theme.highlightColor;
    }

    readonly property color resolvedTextColor: {
        var mode = Plasmoid.configuration.colorSchemeMode;
        if (mode === 3) return "#fff7ed";
        if (mode === 4) return "#f0f9ff";
        if (mode === 5) return "#f8fafc";
        if (mode === 6) {
            var t = String(Plasmoid.configuration.customTextColor || "").trim();
            return t.length > 0 ? t : "#ffffff";
        }
        return "#ffffff";
    }

    readonly property real resolvedInactiveOpacity: Math.max(0.20, Math.min(0.92, Plasmoid.configuration.inactiveOpacityPct / 100.0))
    readonly property color resolvedDimColor: Qt.rgba(root.resolvedTextColor.r, root.resolvedTextColor.g, root.resolvedTextColor.b, 0.36)

    readonly property bool hasFallbackDisplay: {
        var nb = Plasmoid.configuration.hideBehaviorNoLyrics;
        return root.lookupComplete && !root.hasLyrics && nb > 0;
    }

    readonly property bool widgetVisible: {
        if (!Plasmoid.configuration.enabled) return false;
        if (!root.activePlayer || !root.trackTitle) return false;
        if (!root.classificationAccepted) return false;
        if (root.tempHiddenKey === root.trackKey && root.trackKey.length > 0) return false;
        if (!root.playing && !(root.paused && !root.pauseExpired)) return false;
        if (root.hasLyrics || root.lookupInFlight || root.hasFallbackDisplay) return true;
        return false;
    }

    readonly property bool showIdlePlaceholder: Plasmoid.configuration.enabled
        && !root.widgetVisible
        && !root.inEditMode
        && !Plasmoid.configuration.hideWhenNoMusic

    // Native Plasma context menu actions
    Plasmoid.contextualActions: [
        PlasmaCore.Action {
            text: i18n("Refresh Lyrics")
            icon.name: "view-refresh"
            enabled: root.trackTitle.length > 0
            onTriggered: root.refreshLyrics()
        },
        PlasmaCore.Action {
            text: i18n("Show Current Track Anyway")
            icon.name: "view-visible"
            enabled: root.trackKey.length > 0 && !root.classificationAccepted
            onTriggered: {
                root.manualOverrideKey = root.trackKey;
                root.tempHiddenKey = "";
                root.evaluateTrack(true);
            }
        },
        PlasmaCore.Action {
            text: i18n("Hide Temporarily")
            icon.name: "view-hidden"
            enabled: root.trackKey.length > 0
            onTriggered: root.tempHiddenKey = root.trackKey
        },
        PlasmaCore.Action {
            text: root.lockedPlayerKey.length > 0 ? i18n("Unlock Player") : i18n("Lock to Current Player")
            icon.name: root.lockedPlayerKey.length > 0 ? "object-unlocked" : "object-locked"
            enabled: root.lockedPlayerKey.length > 0 || root.activePlayerKey.length > 0
            onTriggered: {
                root.lockedPlayerKey = root.lockedPlayerKey.length > 0 ? "" : root.activePlayerKey;
                root.selectBestPlayer();
            }
        },
        PlasmaCore.Action {
            text: i18n("Reset Track Sync Offset")
            icon.name: "edit-undo"
            enabled: root.trackOffsetMs !== 0
            onTriggered: root.setTrackOffset(0)
        }
    ]

    Mpris.Mpris2Model {
        id: mprisModel
    }

    Connections {
        target: mprisModel
        ignoreUnknownSignals: true
        function onRowsInserted() { root.selectBestPlayer(); }
        function onRowsRemoved() { root.selectBestPlayer(); }
        function onDataChanged() { root.selectBestPlayer(); }
        function onModelReset() { root.selectBestPlayer(); }
    }

    // Track changes directly on the currently selected player container
    Connections {
        target: root.activePlayer
        ignoreUnknownSignals: true
        function onTrackChanged() { root.syncPlayerSnapshot(false); }
        function onArtistChanged() { root.syncPlayerSnapshot(false); }
        function onAlbumChanged() { root.syncPlayerSnapshot(false); }
        function onArtUrlChanged() { root.syncPlayerSnapshot(false); }
        function onLengthChanged() { root.syncPlayerSnapshot(false); }
        function onPlaybackStatusChanged() { root.syncPlayerSnapshot(true); }
        function onRateChanged() { root.resyncClockFromPlayer(); }
        function onPositionChanged() { root.resyncClockFromPlayer(); }
        function onCanGoNextChanged() { root.updateCapabilities(); }
        function onCanGoPreviousChanged() { root.updateCapabilities(); }
        function onCanPlayChanged() { root.updateCapabilities(); }
        function onCanPauseChanged() { root.updateCapabilities(); }
        function onCanSeekChanged() { root.updateCapabilities(); }
    }

    // React to live config changes
    Connections {
        target: Plasmoid.configuration
        function onEnabledChanged() { if (!Plasmoid.configuration.enabled) root.clearLyrics(); else root.selectBestPlayer(); }
        function onDetectionModeChanged() { root.selectBestPlayer(); }
        function onAllowlistChanged() { root.selectBestPlayer(); }
        function onBlocklistChanged() { root.selectBestPlayer(); }
        function onOfflineOnlyChanged() { if (!Plasmoid.configuration.offlineOnly && root.classificationAccepted && !root.hasLyrics) root.startLookup(false); }
        function onEnabledProvidersChanged() { if (root.classificationAccepted) root.refreshLyrics(); }
        function onLrcRedContactChanged() { if (root.classificationAccepted) root.refreshLyrics(); }
        function onGlobalOffsetMsChanged() { root.updateActiveLine(); }
        function onBrowserOffsetMsChanged() { root.updateActiveLine(); }
    }

    function playerKeyFor(p) {
        if (!p) return "";
        var de = String(p.desktopEntry || "").trim().toLowerCase();
        var id = String(p.identity || "").trim().toLowerCase();
        return id + "|" + de;
    }

    readonly property var _installedFontsMap: {
        var map = {};
        try {
            var list = Qt.fontFamilies();
            for (var i = 0; i < list.length; ++i) map[String(list[i]).toLowerCase()] = String(list[i]);
        } catch (e) {}
        return map;
    }

    function pickInstalledFont(candidates) {
        for (var i = 0; i < candidates.length; ++i) {
            var hit = root._installedFontsMap[candidates[i].toLowerCase()];
            if (hit) return hit;
        }
        return "";
    }

    FontLoader {
        id: customFontLoader
        source: {
            var f = String(Plasmoid.configuration.customFontFile || "").trim();
            if (!f) return "";
            if (f.indexOf("file://") === 0) return f;
            if (f.indexOf("/") === 0) return "file://" + f;
            return "";
        }
    }

    readonly property string autoFontFamily: {
        var style = Plasmoid.configuration.fontStyleMode;
        if (style === 1) return root.pickInstalledFont(["SF Pro Rounded", "Nunito", "Quicksand", "Comfortaa", "Varela Round", "M PLUS Rounded 1c", "Noto Sans"]);
        if (style === 2 || style === 6) return root.pickInstalledFont(["New York", "Instrument Serif", "Newsreader", "Playfair Display", "Lora", "Cormorant Garamond", "Source Serif 4", "Noto Serif"]);
        if (style === 3) return "";
        if (style === 5) return root.pickInstalledFont(["Syne", "Sora", "Space Grotesk", "Plus Jakarta Sans", "Poppins", "Montserrat", "Raleway", "Avenir Next", "Inter"]);
        return root.pickInstalledFont(["SF Pro Display", "SFProDisplay", "SF Pro Text", "SF Pro", "Inter Display", "Inter", "Plus Jakarta Sans", "Manrope", "DM Sans", "Outfit", "Geist", "Cantarell", "Noto Sans"]);
    }

    readonly property bool resolvedFontItalic: Plasmoid.configuration.fontStyleMode === 6

    readonly property string resolvedFontFamily: {
        if (customFontLoader.status === FontLoader.Ready && customFontLoader.name.length > 0) {
            return customFontLoader.name;
        }
        if (Plasmoid.configuration.fontStyleMode === 4) {
            var custom = String(Plasmoid.configuration.fontFamily || "").trim();
            if (custom.length > 0) return custom;
        }
        return root.autoFontFamily;
    }

    readonly property string devanagariFont: root.pickInstalledFont(["Noto Sans Devanagari", "Kohinoor Devanagari", "Mukta", "Hind", "Tiro Devanagari Hindi", "Lohit Devanagari", "FreeSans"])
    readonly property string gurmukhiFont: root.pickInstalledFont(["Noto Sans Gurmukhi", "Mukta Mahee", "Baloo Paaji 2", "Lohit Gurmukhi", "FreeSans"])
    readonly property string urduFont: root.pickInstalledFont(["Noto Nastaliq Urdu", "Jameel Noori Nastaleeq", "Noto Naskh Arabic", "Vazirmatn", "Amiri", "DejaVu Sans"])

    function playerInfoFor(p) {
        var t = String(p.track || "").trim();
        var rawArtist = p.artist;
        var a = Array.isArray(rawArtist) ? rawArtist.join(", ").trim() : String(rawArtist || "").trim();
        if (!a && t.length > 0) {
            var split = Matcher.splitTitleArtist(t);
            if (split.artist) {
                a = split.artist;
                t = split.title;
            }
        }
        return {
            identity: String(p.identity || ""),
            desktopEntry: String(p.desktopEntry || ""),
            title: t,
            artist: a,
            album: String(p.album || ""),
            durationSec: (Number(p.length || 0) > 0) ? Number(p.length) / 1000000.0 : 0
        };
    }

    function isLocalArtUrl(url) {
        // Strict privacy rule: never fetch remote album art over the network.
        var u = String(url || "").trim();
        return u.indexOf("file://") === 0 ? u : "";
    }

    function selectBestPlayer() {
        if (!Plasmoid.configuration.enabled) {
            root.activePlayer = null;
            root.activePlayerKey = "";
            return;
        }
        var CONTAINER_ROLE = Qt.UserRole + 1;
        var count = mprisModel.rowCount();
        var candidates = [];

        // Row 0 is the multiplex player; iterate individual players starting at 1.
        for (var i = 1; i < count; ++i) {
            var idx = mprisModel.index(i, 0);
            var p = mprisModel.data(idx, CONTAINER_ROLE);
            if (!p) continue;
            var key = root.playerKeyFor(p);
            if (!key) continue;
            var status = p.playbackStatus;
            var isPlaying = (status === Mpris.PlaybackStatus.Playing);
            var isPaused = (status === Mpris.PlaybackStatus.Paused);
            var info = root.playerInfoFor(p);
            var tKey = Cache.makeKey(info.title, info.artist, info.album, info.durationSec);
            var cls = Classifier.classify(
                info,
                Plasmoid.configuration.detectionMode,
                Plasmoid.configuration.allowlist,
                Plasmoid.configuration.blocklist,
                root.manualOverrideKey === tKey && tKey.length > 0
            );
            var rank = (isPlaying ? 1000 : (isPaused ? 250 : 0))
                     + (cls.accepted ? 500 : 0)
                     + cls.score
                     + (key === root.activePlayerKey ? 40 : 0);
            candidates.push({ player: p, key: key, playing: isPlaying, paused: isPaused, accepted: cls.accepted, rank: rank });
        }

        if (candidates.length === 0) {
            root.pendingPlayerKey = "";
            root.setActivePlayer(null, "");
            return;
        }

        var chosen = null;
        if (root.lockedPlayerKey.length > 0) {
            for (var li = 0; li < candidates.length; ++li) {
                if (candidates[li].key === root.lockedPlayerKey) {
                    chosen = candidates[li];
                    break;
                }
            }
            if (!chosen) {
                root.setActivePlayer(null, "");
                return;
            }
        } else {
            candidates.sort(function(a, b) { return b.rank - a.rank; });
            chosen = candidates[0];

            // 1500 ms hysteresis: don't let transient ads/videos steal focus from an active accepted song.
            var current = null;
            for (var ci = 0; ci < candidates.length; ++ci) {
                if (candidates[ci].key === root.activePlayerKey) { current = candidates[ci]; break; }
            }
            if (current && current.playing && current.accepted && chosen.key !== current.key && chosen.rank > current.rank) {
                var now = Date.now();
                if (root.pendingPlayerKey !== chosen.key) {
                    root.pendingPlayerKey = chosen.key;
                    root.pendingSinceMs = now;
                    hysteresisTimer.restart();
                    chosen = current;
                } else if (now - root.pendingSinceMs < 1500) {
                    chosen = current;
                } else {
                    root.pendingPlayerKey = "";
                }
            } else {
                root.pendingPlayerKey = "";
            }
        }

        root.setActivePlayer(chosen.player, chosen.key);
    }

    function setActivePlayer(p, key) {
        if (root.activePlayerKey === key && root.activePlayer === p) {
            root.syncPlayerSnapshot(false);
            return;
        }
        root.activePlayer = p;
        root.activePlayerKey = key;
        root._posReqSentMs = 0;
        if (!p) {
            root.trackKey = "";
            root.trackTitle = "";
            root.trackArtist = "";
            root.trackAlbum = "";
            root.localArtUrl = "";
            root.durationSec = 0;
            root.playing = false;
            root.paused = false;
            root.classificationAccepted = false;
            root.clearLyrics();
            root.updateCapabilities();
            return;
        }
        root.updateCapabilities();
        root.requestPositionUpdate(p);
        root.syncPlayerSnapshot(true);
    }

    function requestPositionUpdate(targetPlayer) {
        var p = targetPlayer || root.activePlayer;
        if (!p || typeof p.updatePosition !== "function") return;
        root._posReqSentMs = Date.now();
        try { p.updatePosition(); } catch (e) { root._posReqSentMs = 0; }
    }

    function updateCapabilities() {
        var p = root.activePlayer;
        if (!p) {
            root.canGoNext = false;
            root.canGoPrevious = false;
            root.canPlayPause = false;
            root.canSeek = false;
            return;
        }
        root.canGoNext = Boolean(p.canGoNext);
        root.canGoPrevious = Boolean(p.canGoPrevious);
        root.canPlayPause = Boolean(p.canPlay || p.canPause);
        root.canSeek = Boolean(p.canSeek);
    }

    function syncPlayerSnapshot(forceClockResync) {
        var p = root.activePlayer;
        if (!p) return;
        root.updateCapabilities();

        var prevInfo = {
            title: root.trackTitle,
            artist: root.trackArtist,
            album: root.trackAlbum,
            durationSec: root.durationSec
        };
        var info = root.playerInfoFor(p);
        var newKey = info.title ? Cache.makeKey(info.title, info.artist, info.album, info.durationSec) : "";
        var status = p.playbackStatus;
        var nowPlaying = (status === Mpris.PlaybackStatus.Playing);
        var nowPaused = (status === Mpris.PlaybackStatus.Paused);
        var trackChanged = (newKey !== root.trackKey);

        root.trackTitle = info.title;
        root.trackArtist = info.artist;
        root.trackAlbum = info.album;
        root.localArtUrl = root.isLocalArtUrl(p.artUrl);
        root.durationSec = info.durationSec;

        if (nowPlaying !== root.playing || nowPaused !== root.paused) {
            root.playing = nowPlaying;
            root.paused = nowPaused;
            if (nowPlaying) {
                pauseHideTimer.stop();
                root.dimmed = false;
                root.pauseExpired = false;
                postChangeResyncTimer.restart();
                postChangeSettleTimer.restart();
            } else if (nowPaused) {
                root.dimmed = true;
                root.pauseExpired = false;
                pauseHideTimer.interval = Math.max(1000, Plasmoid.configuration.pauseHideSeconds * 1000);
                pauseHideTimer.restart();
            } else {
                pauseHideTimer.stop();
                postChangeSettleTimer.stop();
                root.dimmed = false;
                root.pauseExpired = true;
                root.clearLyrics();
            }
            forceClockResync = true;
        }

        if (trackChanged) {
            var isEnrichment = Matcher.isSameTrackEnrichment(prevInfo, info);
            root.trackKey = newKey;
            if (isEnrichment) {
                // Browsers often emit metadata in stages (title -> artist -> length -> album).
                // Keep current lyrics, position, and any matching in-flight lookup intact.
                var artistJustArrived = (!prevInfo.artist && info.artist.length > 0);
                var durJustArrived = (prevInfo.durationSec <= 0 && info.durationSec > 0);
                root.requestPositionUpdate(p);
                if (forceClockResync) root.resyncClockFromPlayer(true);
                if (!root.classificationAccepted) {
                    root.evaluateTrack(false);
                } else if (!root.hasLyrics && !root.lookupInFlight && (!root.lookupComplete || artistJustArrived || durJustArrived)) {
                    root.evaluateTrack(artistJustArrived || durJustArrived);
                } else if (durJustArrived && root.hasLyrics && root.lyricsQuality < 3
                        && Plasmoid.configuration.preferWordSync && !Plasmoid.configuration.offlineOnly) {
                    root.startLookup(true);
                }
            } else {
                root.tempHiddenKey = "";
                root.clearLyrics();
                root.positionMs = 0;
                root.requestPositionUpdate(p);
                root.resyncClockFromPlayer(true);
                postChangeResyncTimer.restart();
                postChangeSettleTimer.restart();
                root.evaluateTrack(false);
            }
        } else if (forceClockResync) {
            root.resyncClockFromPlayer(true);
        }
    }

    function evaluateTrack(forceImmediate, bypassCache) {
        if (!root.activePlayer || !root.trackTitle) {
            root.classificationAccepted = false;
            return;
        }
        var info = root.playerInfoFor(root.activePlayer);
        var cls = Classifier.classify(
            info,
            Plasmoid.configuration.detectionMode,
            Plasmoid.configuration.allowlist,
            Plasmoid.configuration.blocklist,
            root.manualOverrideKey === root.trackKey && root.trackKey.length > 0
        );
        root.classificationAccepted = cls.accepted;
        if (!cls.accepted) {
            delayedMetaTimer.stop();
            root.clearLyrics();
            return;
        }

        // Check SQLite cache immediately (exact key first, then duration-safe normalized index across players).
        var cached = Cache.load(root.trackKey, Plasmoid.configuration.cacheExpireDays, info);
        root.trackOffsetMs = cached.offsetMs || 0;
        if (!bypassCache && cached.hit) {
            if (cached.negative) {
                root.lookupComplete = true;
                root.lookupInFlight = false;
                return;
            } else if (cached.doc) {
                root.applyLyricsDoc(cached.doc);
                root.lookupComplete = true;
                root.lookupInFlight = false;
                // If user prefers word-by-word and the cached copy is only line/plain,
                // keep showing it immediately while quietly trying to upgrade via LRC.RED/BL/QQ.
                if (Number(cached.doc.quality || 0) < 3
                        && Plasmoid.configuration.preferWordSync
                        && !Plasmoid.configuration.offlineOnly) {
                    root.startLookup(true);
                }
                return;
            }
            return;
        }

        // Short staged-metadata grace for browsers: 450 ms if artist is still empty,
        // or 250 ms if only duration is missing (providers/matcher already handle dur === 0).
        if (!forceImmediate && !info.artist) {
            delayedMetaTimer.interval = 450;
            delayedMetaTimer.restart();
            return;
        }
        if (!forceImmediate && info.durationSec <= 0) {
            delayedMetaTimer.interval = 250;
            delayedMetaTimer.restart();
            return;
        }
        root.startLookup(false);
    }

    function clearLyrics() {
        Providers.cancelTicket(root.fetchTicket);
        root.fetchTicket += 1;
        delayedMetaTimer.stop();
        loadingDelayTimer.stop();
        lookupWatchdogTimer.stop();
        root.lines = [];
        root.hasLyrics = false;
        root.isWordSynced = false;
        root.lyricsQuality = 0;
        root.activeLineIndex = -1;
        root.providerName = "";
        root.lookupComplete = false;
        root.lookupInFlight = false;
        root.showLoader = false;
    }

    function applyLyricsDoc(doc) {
        if (!doc || !doc.lines || doc.lines.length === 0) return;
        root.lines = doc.lines;
        root.hasLyrics = true;
        root.lyricsQuality = Number(doc.quality || 1);
        root.isWordSynced = root.lyricsQuality >= 3;
        root.providerName = String(doc.provider || "");
        root.showLoader = false;
        loadingDelayTimer.stop();
        lookupWatchdogTimer.stop();
        root.updateActiveLine();
    }

    function startLookup(silentUpgrade) {
        if (!root.classificationAccepted || !root.trackTitle) return;
        if (!root.trackArtist) {
            loadingDelayTimer.stop();
            lookupWatchdogTimer.stop();
            root.lookupInFlight = false;
            root.lookupComplete = true;
            root.showLoader = false;
            return;
        }
        if (Plasmoid.configuration.offlineOnly) {
            root.lookupComplete = true;
            root.lookupInFlight = false;
            return;
        }
        Providers.cancelTicket(root.fetchTicket);
        root.fetchTicket += 1;
        var ticket = root.fetchTicket;
        var key = root.trackKey;
        var isUpgrade = Boolean(silentUpgrade);
        var baselineQuality = isUpgrade ? root.lyricsQuality : 0;

        root.lookupInFlight = true;
        if (!isUpgrade) {
            root.lookupComplete = false;
            root.showLoader = false;
            loadingDelayTimer.restart();
            lookupWatchdogTimer.restart();
        }

        var meta = {
            title: root.trackTitle,
            artist: root.trackArtist,
            album: root.trackAlbum,
            durationSec: root.durationSec
        };

        Providers.lookup(
            ticket,
            meta,
            root.effectiveEnabledProviders,
            function onPartial(t, doc) {
                if (t !== root.fetchTicket || key !== root.trackKey) return;
                if (Number(doc.quality || 0) > (isUpgrade ? baselineQuality : root.lyricsQuality)) {
                    root.applyLyricsDoc(doc);
                }
            },
            function onFinished(t, doc, hadTransient) {
                if (t !== root.fetchTicket || key !== root.trackKey) return;
                loadingDelayTimer.stop();
                lookupWatchdogTimer.stop();
                root.lookupInFlight = false;
                root.lookupComplete = true;
                root.showLoader = false;
                if (doc && doc.lines && doc.lines.length > 0) {
                    var q = Number(doc.quality || 1);
                    if (!isUpgrade || q > baselineQuality) {
                        root.applyLyricsDoc(doc);
                        Cache.save(key, doc, meta);
                    }
                } else if (!isUpgrade && !hadTransient && !root.hasLyrics) {
                    Cache.saveNegative(key, 3600);
                }
            },
            { lrcRedContact: Plasmoid.configuration.lrcRedContact }
        );
    }

    function refreshLyrics() {
        if (!root.trackTitle) return;
        root.clearLyrics();
        root.evaluateTrack(true, true);
    }

    function setTrackOffset(ms) {
        var clamped = Math.max(-10000, Math.min(10000, Math.round(ms)));
        root.trackOffsetMs = clamped;
        if (root.trackKey) Cache.saveOffset(root.trackKey, clamped);
        root.updateActiveLine();
    }

    function formatTimeMs(ms) {
        var totalSec = Math.max(0, Math.floor(Number(ms || 0) / 1000));
        var m = Math.floor(totalSec / 60);
        var s = totalSec % 60;
        return m + ":" + (s < 10 ? "0" : "") + s;
    }

    function resyncClockFromPlayer(forceSnap) {
        var p = root.activePlayer;
        if (!p) return;
        var posMs = Number(p.position || 0) / 1000.0;
        var rate = Number(p.rate || 1.0);
        if (!(rate > 0)) rate = 1.0;
        var now = Date.now();

        // Automatically compensate one-way D-Bus round-trip latency (e.g. Firefox plasma-browser-integration / Chrome relay)
        // on asynchronous Position replies while leaving fast native players (~1 ms RTT -> +0.5 ms) untouched.
        if (!forceSnap && root.playing && root._posReqSentMs > 0) {
            var rttMs = now - root._posReqSentMs;
            root._posReqSentMs = 0;
            if (rttMs > 0 && rttMs <= 400) {
                posMs += Math.min(120, rttMs * 0.5) * rate;
            }
        }

        // Guard against transient cached 0 ms glitches mid-track while playing.
        if (!forceSnap && root.playing && posMs <= 50 && root.positionMs > 3000) {
            return;
        }

        var delta = posMs - root.positionMs;
        if (forceSnap || !root.playing || Math.abs(delta) >= 350 || root.positionMs === 0) {
            root.anchorPosMs = Math.max(0, posMs);
            root.anchorWallMs = now;
            root.anchorRate = rate;
            root.positionMs = root.anchorPosMs;
        } else if (delta < 0 && delta > -90) {
            // Ignore tiny backward MPRIS jitter during active playback so word sweeps never visibly rewind.
            return;
        } else if (Math.abs(delta) >= 20) {
            // Soft monotonic blend for MPRIS jitter (tracks tightly without micro-stutter)
            var blended = delta < 0 ? (root.positionMs + delta * 0.22) : (root.positionMs + delta * 0.72);
            root.anchorPosMs = Math.max(0, blended);
            root.anchorWallMs = now;
            root.anchorRate = rate;
            root.positionMs = root.anchorPosMs;
        }
        root.lastTickWallMs = now;
        root.updateActiveLine();
    }

    function updateActiveLine() {
        var list = root.lines;
        if (!list || list.length === 0) { root.activeLineIndex = -1; return; }
        var effectiveMs = root.positionMs + root.totalOffsetMs;
        var best = -1;
        for (var i = 0; i < list.length; ++i) {
            var st = list[i].startMs;
            if (st < 0) continue;
            if (st <= effectiveMs) best = i;
            else break;
        }
        if (best !== root.activeLineIndex) root.activeLineIndex = best;
    }

    function seekToMs(ms) {
        var p = root.activePlayer;
        if (!p || ms < 0) return;
        root.updateCapabilities();
        if (!root.canSeek && !Boolean(p.canControl)) return;
        var targetMs = Math.max(0, ms - root.totalOffsetMs);
        var targetUs = Math.round(targetMs * 1000);
        try {
            if (typeof p.setPosition === "function") {
                p.setPosition(targetUs);
            } else {
                // Plasma 6 libkmpris PlayerContainer exposes setPosition only as the
                // WRITE setter of Q_PROPERTY(qlonglong position), NOT as Q_INVOKABLE.
                p.position = targetUs;
            }
            root.anchorPosMs = targetMs;
            root.anchorWallMs = Date.now();
            root.positionMs = targetMs;
            root.updateActiveLine();
            postChangeResyncTimer.restart();
            postChangeSettleTimer.restart();
        } catch (e) {
            try {
                if (typeof p.Seek === "function") {
                    var deltaUs = Math.round((targetMs - root.positionMs) * 1000);
                    p.Seek(deltaUs);
                    root.anchorPosMs = targetMs;
                    root.anchorWallMs = Date.now();
                    root.positionMs = targetMs;
                    root.updateActiveLine();
                    postChangeResyncTimer.restart();
                    postChangeSettleTimer.restart();
                }
            } catch (e2) {}
        }
    }

    // Settle timers: browsers often push MPRIS Position 100-550 ms after seek/start/resume/track change.
    Timer {
        id: postChangeResyncTimer
        interval: 150
        repeat: false
        onTriggered: root.requestPositionUpdate(root.activePlayer)
    }

    Timer {
        id: postChangeSettleTimer
        interval: 550
        repeat: false
        onTriggered: if (root.playing) root.requestPositionUpdate(root.activePlayer)
    }

    // Delayed metadata grace timer (dynamically set: 450 ms missing artist, 250 ms missing duration)
    Timer {
        id: delayedMetaTimer
        interval: 450
        repeat: false
        onTriggered: if (root.classificationAccepted && !root.hasLyrics && !root.lookupInFlight) root.startLookup(false)
    }

    // 300 ms loading waveform delay so cached hits never flash
    Timer {
        id: loadingDelayTimer
        interval: 300
        repeat: false
        onTriggered: if (root.lookupInFlight && !root.hasLyrics) root.showLoader = true
    }

    // Hard 12 s safety watchdog: prevents Qt 6 XHR stalls from leaving the loading waveform stuck forever.
    Timer {
        id: lookupWatchdogTimer
        interval: 12000
        repeat: false
        onTriggered: {
            if (root.lookupInFlight && !root.hasLyrics) {
                Providers.cancelTicket(root.fetchTicket);
                root.fetchTicket += 1;
                loadingDelayTimer.stop();
                root.lookupInFlight = false;
                root.lookupComplete = true;
                root.showLoader = false;
            }
        }
    }

    // Pause auto-hide timer
    Timer {
        id: pauseHideTimer
        interval: 10000
        repeat: false
        onTriggered: root.pauseExpired = true
    }

    // Hysteresis follow-up timer
    Timer {
        id: hysteresisTimer
        interval: 1550
        repeat: false
        onTriggered: root.selectBestPlayer()
    }

    // VSync-locked monotonic playback clock (60/120/144/165 Hz) — STOPPED whenever hidden or paused.
    FrameAnimation {
        id: syncFrame
        running: root.playing && root.widgetVisible && root.hasLyrics
        onTriggered: {
            var now = Date.now();
            // Detect suspend/resume or large clock jump (> 2 s) and resync from MPRIS.
            if (root.lastTickWallMs > 0 && Math.abs(now - root.lastTickWallMs) > 2000) {
                root.requestPositionUpdate(root.activePlayer);
                root.resyncClockFromPlayer();
                return;
            }
            root.lastTickWallMs = now;
            root.positionMs = root.anchorPosMs + (now - root.anchorWallMs) * root.anchorRate;
            root.updateActiveLine();
        }
    }

    // Gentle drift correction while visible & playing (never polls while hidden/paused).
    Timer {
        id: driftTimer
        interval: 2500
        repeat: true
        running: root.playing && root.widgetVisible && root.activePlayer !== null
        onTriggered: root.requestPositionUpdate(root.activePlayer)
    }

    Component.onCompleted: selectBestPlayer()

    // Panel single-line representation
    compactRepresentation: Item {
        Layout.maximumWidth: Plasmoid.configuration.panelMaxWidth
        Layout.preferredWidth: (root.widgetVisible || root.inEditMode) ? Math.min(Plasmoid.configuration.panelMaxWidth, panelLabel.implicitWidth + 26) : 0
        Layout.fillHeight: true

        RowLayout {
            anchors.fill: parent
            anchors.margins: 4
            spacing: 6
            visible: root.widgetVisible || root.inEditMode
            Rectangle {
                width: 6; height: 6; radius: 3
                color: root.resolvedAccentColor
                visible: root.playing
            }
            PlasmaComponents.Label {
                id: panelLabel
                Layout.fillWidth: true
                elide: Text.ElideRight
                font.family: root.resolvedFontFamily
                font.weight: Font.DemiBold
                text: {
                    if (root.activeLineIndex >= 0 && root.activeLineIndex < root.lines.length)
                        return root.lines[root.activeLineIndex].text;
                    return root.widgetVisible ? root.trackTitle : (root.inEditMode ? i18n("LyricGlass") : "");
                }
            }
        }
        MouseArea {
            anchors.fill: parent
            onClicked: root.expanded = !root.expanded
        }
    }

    // Desktop & Panel-popup full representation
    fullRepresentation: Item {
        id: fullRoot
        readonly property int layoutMode: Plasmoid.configuration.layoutMode // 0=Floating, 1=LiquidGlass, 2=Compact, 3=Expanded
        readonly property bool isCompact: layoutMode === 2
        readonly property bool isExpanded: layoutMode === 3
        readonly property bool useGlass: layoutMode === 1 || layoutMode === 3 || (isCompact && Plasmoid.configuration.compactUseGlass)
        readonly property bool activeVisible: root.widgetVisible || root.inEditMode || root.showIdlePlaceholder
        readonly property int artSize: isExpanded ? 68 : 42

        implicitWidth: isCompact ? 540 : (isExpanded ? 680 : 620)
        implicitHeight: isCompact ? (Plasmoid.configuration.compactShowNextLine ? 104 : 74)
                      : isExpanded ? 470 : 270
        clip: true

        opacity: !activeVisible ? 0.0 : (root.dimmed && root.widgetVisible ? 0.56 : 1.0)
        scale: activeVisible ? 1.0 : 0.96
        Behavior on opacity { enabled: !Plasmoid.configuration.reducedMotion; NumberAnimation { duration: 420; easing.type: Easing.OutQuint } }
        Behavior on scale { enabled: !Plasmoid.configuration.reducedMotion; NumberAnimation { duration: 460; easing.type: Easing.OutQuint } }

        HoverHandler { id: hoverHandler }

        GlassSurface {
            anchors.fill: parent
            visible: fullRoot.useGlass && fullRoot.activeVisible
            visibilitySource: fullRoot
            containmentRef: Plasmoid.containment
            wallpaperPath: Plasmoid.configuration.wallpaperPath
            accentColor: root.resolvedAccentColor
            cornerRadius: fullRoot.isCompact ? Math.min(Plasmoid.configuration.cornerRadius, height * 0.42) : Plasmoid.configuration.cornerRadius
            roundness: Plasmoid.configuration.roundnessX10 / 10.0
            bevelWidth: fullRoot.isCompact ? Math.min(24, Plasmoid.configuration.bevelWidth) : Plasmoid.configuration.bevelWidth
            refractIOR: Plasmoid.configuration.refractIORx100 / 100.0
            refractScale: Plasmoid.configuration.refractionStrength
            chromaStrength: Math.min(1.0, Plasmoid.configuration.dispersionStrength > 1.0 ? Plasmoid.configuration.dispersionStrength / 10.0 : Plasmoid.configuration.dispersionStrength)
            blurRadius: Plasmoid.configuration.blurStrength
            blurAlgorithm: Plasmoid.configuration.blurAlgorithm
            specStrength: Plasmoid.configuration.specStrengthPct / 100.0
            realtimeRefraction: Plasmoid.configuration.realtimeRefraction
            tintOpacity: Plasmoid.configuration.glassTintOpacity
            brightness: Plasmoid.configuration.glassBrightnessPct / 100.0
            saturation: Plasmoid.configuration.glassSaturationPct / 100.0
            contrast: Plasmoid.configuration.glassContrastPct / 100.0
            reducedEffects: Plasmoid.configuration.reducedEffects
            trackDragPosition: root.inEditMode
        }

        // Subtle Edit Mode discoverability frame (invisible during normal use).
        Rectangle {
            anchors.fill: parent
            visible: root.inEditMode && !root.widgetVisible
            radius: Plasmoid.configuration.cornerRadius
            color: Qt.rgba(0.24, 0.68, 0.91, 0.08)
            border.width: 1
            border.color: Qt.rgba(0.24, 0.68, 0.91, 0.72)
            PlasmaComponents.Label {
                anchors.centerIn: parent
                text: i18n("LyricGlass · Hidden until music plays")
                opacity: 0.85
            }
        }

        // Idle state (visible by default until user enables "Hide widget when no music is playing")
        Column {
            anchors.centerIn: parent
            spacing: 4
            visible: root.showIdlePlaceholder
            PlasmaComponents.Label {
                anchors.horizontalCenter: parent.horizontalCenter
                text: i18n("♪  LyricGlass")
                color: root.resolvedTextColor
                font.family: root.resolvedFontFamily
                font.pixelSize: fullRoot.isCompact ? 14 : 18
                font.weight: Font.DemiBold
                opacity: 0.82
            }
            PlasmaComponents.Label {
                anchors.horizontalCenter: parent.horizontalCenter
                text: i18n("No music playing")
                color: root.resolvedTextColor
                font.family: root.resolvedFontFamily
                font.pixelSize: fullRoot.isCompact ? 11 : 12
                opacity: 0.56
            }
        }

        // === COMPACT LAYOUT (layoutMode === 2): true sleek 1-line (+ optional upcoming 2nd line) bar ===
        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 20
            anchors.rightMargin: 20
            anchors.topMargin: 10
            anchors.bottomMargin: 10
            spacing: 14
            visible: fullRoot.isCompact && fullRoot.activeVisible && root.widgetVisible

            Rectangle {
                Layout.preferredWidth: 4
                Layout.minimumWidth: 4
                Layout.maximumWidth: 4
                Layout.fillHeight: true
                Layout.topMargin: 6
                Layout.bottomMargin: 6
                radius: 2
                color: root.resolvedAccentColor
                opacity: root.playing ? 0.92 : 0.45
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: 2

                LyricRow {
                    Layout.fillWidth: true
                    visible: root.hasLyrics && root.activeLineIndex >= 0 && root.activeLineIndex < root.lines.length
                    lineData: (root.activeLineIndex >= 0 && root.activeLineIndex < root.lines.length) ? root.lines[root.activeLineIndex] : ({})
                    positionMs: root.positionMs + root.totalOffsetMs
                    isActive: true
                    distanceFromActive: 0
                    wordHighlightEnabled: Plasmoid.configuration.wordHighlightEnabled
                    wordAnimStyle: Plasmoid.configuration.wordAnimStyle
                    activeWordLift: Plasmoid.configuration.activeWordLift
                    activeWordGlow: Plasmoid.configuration.activeWordGlow
                    inactiveDepthBlur: false
                    showShadow: Plasmoid.configuration.showTextShadow
                    fontFamily: root.resolvedFontFamily
                    fontItalic: root.resolvedFontItalic
                    customLetterSpacing: Plasmoid.configuration.letterSpacingTenths / 10.0
                    devanagariFont: root.devanagariFont
                    gurmukhiFont: root.gurmukhiFont
                    urduFont: root.urduFont
                    textColor: root.resolvedTextColor
                    dimColor: root.resolvedDimColor
                    accentColor: root.resolvedAccentColor
                    inactiveOpacity: root.resolvedInactiveOpacity
                    fontSize: Math.max(16, Math.min(28, Plasmoid.configuration.fontSize - 4))
                    fontWeight: Plasmoid.configuration.fontWeight
                    textAlign: Plasmoid.configuration.textAlignment === 0 ? Text.AlignLeft
                             : Plasmoid.configuration.textAlignment === 2 ? Text.AlignRight
                             : Text.AlignHCenter
                    reducedMotion: Plasmoid.configuration.reducedMotion
                    reducedEffects: Plasmoid.configuration.reducedEffects
                    onClicked: function(ms) { root.seekToMs(ms); }
                }

                PlasmaComponents.Label {
                    Layout.fillWidth: true
                    visible: Plasmoid.configuration.compactShowNextLine && root.hasLyrics
                          && (root.activeLineIndex + 1) >= 0 && (root.activeLineIndex + 1) < root.lines.length
                    elide: Text.ElideRight
                    horizontalAlignment: Plasmoid.configuration.textAlignment === 0 ? Text.AlignLeft
                                       : Plasmoid.configuration.textAlignment === 2 ? Text.AlignRight
                                       : Text.AlignHCenter
                    opacity: root.resolvedInactiveOpacity * 0.85
                    color: root.resolvedTextColor
                    font.family: root.resolvedFontFamily
                    font.pixelSize: Math.max(12, Math.min(18, Plasmoid.configuration.fontSize - 13))
                    text: ((root.activeLineIndex + 1) >= 0 && (root.activeLineIndex + 1) < root.lines.length)
                          ? root.lines[root.activeLineIndex + 1].text : ""
                }

                PlasmaComponents.Label {
                    Layout.fillWidth: true
                    visible: !root.hasLyrics && !root.showLoader
                    elide: Text.ElideRight
                    color: root.resolvedTextColor
                    font.family: root.resolvedFontFamily
                    font.weight: Font.DemiBold
                    text: root.trackTitle + (root.trackArtist ? (" · " + root.trackArtist) : "")
                        + (root.hasFallbackDisplay ? (" · " + (Plasmoid.configuration.hideBehaviorNoLyrics === 3 ? i18n("Instrumental") : i18n("Lyrics not available"))) : "")
                }

                WaveLoader {
                    Layout.alignment: Qt.AlignHCenter
                    active: root.showLoader && Plasmoid.configuration.showLoadingAnimation
                    accentColor: root.resolvedAccentColor
                }
            }
        }

        // === FLOATING (0), LIQUID GLASS (1), and EXPANDED (3) LAYOUTS ===
        ColumnLayout {
            anchors.fill: parent
            anchors.leftMargin: fullRoot.isExpanded ? 26 : (fullRoot.useGlass ? 22 : 10)
            anchors.rightMargin: fullRoot.isExpanded ? 26 : (fullRoot.useGlass ? 22 : 10)
            anchors.topMargin: fullRoot.isExpanded ? 26 : (fullRoot.useGlass ? 22 : 10)
            anchors.bottomMargin: fullRoot.isExpanded ? 26 : (fullRoot.useGlass ? 12 : 6)
            spacing: fullRoot.isExpanded ? 14 : 10
            visible: !fullRoot.isCompact && fullRoot.activeVisible && root.widgetVisible

            // Track header with STRICTLY BOUNDED, rounded album artwork (fixes giant Starboy overflow!)
            RowLayout {
                Layout.fillWidth: true
                visible: ((fullRoot.layoutMode === 1 || fullRoot.isExpanded) && Plasmoid.configuration.showArtwork) || root.hasFallbackDisplay
                spacing: fullRoot.isExpanded ? 16 : 12

                Item {
                    id: artBox
                    visible: root.localArtUrl.length > 0 && Plasmoid.configuration.showArtwork
                    Layout.preferredWidth: fullRoot.artSize
                    Layout.preferredHeight: fullRoot.artSize
                    Layout.minimumWidth: fullRoot.artSize
                    Layout.maximumWidth: fullRoot.artSize
                    Layout.minimumHeight: fullRoot.artSize
                    Layout.maximumHeight: fullRoot.artSize
                    clip: true

                    Rectangle {
                        id: artMask
                        anchors.fill: parent
                        radius: fullRoot.isExpanded ? 14 : 10
                        color: "#ffffff"
                        visible: false
                        layer.enabled: true
                    }

                    Image {
                        anchors.fill: parent
                        source: root.localArtUrl
                        sourceSize: Qt.size(fullRoot.artSize * 2, fullRoot.artSize * 2)
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        cache: true
                        layer.enabled: !Plasmoid.configuration.reducedEffects
                        layer.effect: MultiEffect {
                            maskEnabled: true
                            maskSource: artMask
                        }
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    PlasmaComponents.Label {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        color: root.resolvedTextColor
                        font.family: root.resolvedFontFamily
                        font.pixelSize: fullRoot.isExpanded ? 18 : 14
                        font.weight: Font.Bold
                        text: root.trackTitle
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        PlasmaComponents.Label {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            opacity: 0.72
                            color: root.resolvedTextColor
                            font.family: root.resolvedFontFamily
                            font.pixelSize: fullRoot.isExpanded ? 13 : 12
                            text: root.trackArtist
                        }
                        PlasmaComponents.Label {
                            Layout.fillWidth: false
                            visible: root.providerName.length > 0 || (root.hasFallbackDisplay && Plasmoid.configuration.hideBehaviorNoLyrics === 3)
                            opacity: 0.72
                            color: root.resolvedTextColor
                            font.family: root.resolvedFontFamily
                            font.pixelSize: fullRoot.isExpanded ? 13 : 12
                            text: (root.providerName.length > 0 ? " · " + root.providerName + (root.syncModeLabel.length > 0 ? " · " + root.syncModeLabel : "") : "")
                                + (root.hasFallbackDisplay && Plasmoid.configuration.hideBehaviorNoLyrics === 3 ? " · ♪" : "")
                        }
                    }
                }
            }

            // Synchronized lyrics viewport (silky Flickable + Column + soft top/bottom edge fade mask)
            Item {
                id: lyricsViewport
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true

                Item {
                    id: edgeFadeMask
                    width: lyricsViewport.width
                    height: lyricsViewport.height
                    visible: false
                    layer.enabled: !Plasmoid.configuration.reducedEffects
                    Rectangle {
                        anchors.fill: parent
                        gradient: Gradient {
                            GradientStop { position: 0.00; color: "transparent" }
                            GradientStop { position: 0.16; color: "#ffffff" }
                            GradientStop { position: 0.84; color: "#ffffff" }
                            GradientStop { position: 1.00; color: "transparent" }
                        }
                    }
                }

                Flickable {
                    id: lyricsFlick
                    anchors.fill: parent
                    visible: root.hasLyrics
                    contentWidth: width
                    contentHeight: lyricsColumn.height
                    boundsBehavior: Flickable.StopAtBounds
                    interactive: true
                    clip: true

                    layer.enabled: root.hasLyrics && !Plasmoid.configuration.reducedEffects
                    layer.effect: MultiEffect {
                        maskEnabled: true
                        maskSource: edgeFadeMask
                    }

                    readonly property bool userScrolling: dragging || flicking
                    property real scrollVel: 0
                    property real springStiffness: 170
                    property real springDamping: 28.7
                    property double lastSpringMs: 0
                    property bool springActive: false

                    property real targetScrollY: {
                        var idx = root.activeLineIndex;
                        if (idx < 0 || idx >= lyricsRepeater.count) return 0;
                        var item = lyricsRepeater.itemAt(idx);
                        if (!item) return 0;
                        var focusRatio = fullRoot.isExpanded ? 0.42 : 0.46;
                        var desired = lyricsColumn.y + item.y + item.height * 0.5 - height * focusRatio;
                        var maxScroll = Math.max(0, contentHeight - height);
                        return Math.max(0, Math.min(maxScroll, desired));
                    }

                    // AMLL spring policy (base/spring.ts): adapt stiffness/damping to line gap!
                    function updateSpringPolicy() {
                        var idx = root.activeLineIndex;
                        var list = root.lines;
                        if (idx <= 0 || !list || idx >= list.length) {
                            springStiffness = 95;
                            springDamping = 17.5;
                            return;
                        }
                        var gap = Math.abs(Number(list[idx].startMs || 0) - Number(list[idx - 1].startMs || 0));
                        if (gap > 3200 || Math.abs(targetScrollY - contentY) > height * 1.4) {
                            // Seek or long instrumental pause: graceful drift
                            springStiffness = 95;
                            springDamping = 17.5;
                            return;
                        }
                        var clamped = Math.max(100, Math.min(800, gap));
                        var ratio = Math.pow(1.0 - (clamped - 100.0) / 700.0, 0.2);
                        var k = 170.0 + ratio * (220.0 - 170.0);
                        springStiffness = k;
                        springDamping = Math.sqrt(k) * 2.2; // slightly overdamped -> silky zero overshoot
                    }

                    onUserScrollingChanged: {
                        if (userScrolling) {
                            springActive = false;
                            scrollVel = 0;
                        }
                    }

                    onTargetScrollYChanged: {
                        if (userScrolling) return;
                        if (Plasmoid.configuration.reducedMotion || Plasmoid.configuration.scrollDurationMs <= 0) {
                            springActive = false;
                            scrollVel = 0;
                            contentY = targetScrollY;
                            return;
                        }
                        if (!springActive && Math.abs(targetScrollY - contentY) < 1.0) return;
                        updateSpringPolicy();
                        if (!springActive) {
                            lastSpringMs = Date.now();
                            springActive = true;
                        }
                    }

                    FrameAnimation {
                        id: scrollSpring
                        running: lyricsFlick.springActive && !lyricsFlick.userScrolling && root.widgetVisible
                        onTriggered: {
                            var now = Date.now();
                            var dt = Math.min(0.05, Math.max(0.001, (now - lyricsFlick.lastSpringMs) / 1000.0));
                            lyricsFlick.lastSpringMs = now;
                            var target = lyricsFlick.targetScrollY;
                            // Semi-implicit Euler integration (sub-stepped twice for unconditional stability)
                            var h = dt * 0.5;
                            var y = lyricsFlick.contentY;
                            var v = lyricsFlick.scrollVel;
                            var k = lyricsFlick.springStiffness;
                            var c = lyricsFlick.springDamping;
                            for (var s = 0; s < 2; ++s) {
                                var a = -k * (y - target) - c * v;
                                v += a * h;
                                y += v * h;
                            }
                            var maxScroll = Math.max(0, lyricsFlick.contentHeight - lyricsFlick.height);
                            var nextY = Math.max(0, Math.min(maxScroll, y));
                            if (Math.abs(nextY - target) < 0.35 && Math.abs(v) < 2.0) {
                                lyricsFlick.contentY = target;
                                lyricsFlick.scrollVel = 0;
                                lyricsFlick.springActive = false;
                            } else {
                                lyricsFlick.contentY = nextY;
                                lyricsFlick.scrollVel = v;
                            }
                        }
                    }

                    Column {
                        id: lyricsColumn
                        width: lyricsFlick.width
                        topPadding: Math.max(24, lyricsFlick.height * 0.36)
                        bottomPadding: Math.max(24, lyricsFlick.height * 0.36)
                        spacing: fullRoot.isExpanded ? 18 : 14

                        Repeater {
                            id: lyricsRepeater
                            model: root.lines
                            delegate: LyricRow {
                                width: lyricsColumn.width
                                lineData: modelData
                                positionMs: index === root.activeLineIndex
                                    ? (root.positionMs + root.totalOffsetMs)
                                    : -1
                                isActive: index === root.activeLineIndex
                                distanceFromActive: Math.abs(index - Math.max(0, root.activeLineIndex))
                                wordHighlightEnabled: Plasmoid.configuration.wordHighlightEnabled
                                wordAnimStyle: Plasmoid.configuration.wordAnimStyle
                                activeWordLift: Plasmoid.configuration.activeWordLift
                                activeWordGlow: Plasmoid.configuration.activeWordGlow
                                inactiveDepthBlur: Plasmoid.configuration.inactiveDepthBlur
                                showShadow: Plasmoid.configuration.showTextShadow
                                fontFamily: root.resolvedFontFamily
                                fontItalic: root.resolvedFontItalic
                                customLetterSpacing: Plasmoid.configuration.letterSpacingTenths / 10.0
                                devanagariFont: root.devanagariFont
                                gurmukhiFont: root.gurmukhiFont
                                urduFont: root.urduFont
                                textColor: root.resolvedTextColor
                                dimColor: root.resolvedDimColor
                                accentColor: root.resolvedAccentColor
                                inactiveOpacity: root.resolvedInactiveOpacity
                                fontSize: Plasmoid.configuration.fontSize
                                fontWeight: Plasmoid.configuration.fontWeight
                                textAlign: Plasmoid.configuration.textAlignment === 0 ? Text.AlignLeft
                                         : Plasmoid.configuration.textAlignment === 2 ? Text.AlignRight
                                         : Text.AlignHCenter
                                reducedMotion: Plasmoid.configuration.reducedMotion
                                reducedEffects: Plasmoid.configuration.reducedEffects
                                onClicked: function(ms) { root.seekToMs(ms); }
                            }
                        }
                    }
                }

                WaveLoader {
                    anchors.centerIn: parent
                    active: root.showLoader && Plasmoid.configuration.showLoadingAnimation
                    accentColor: root.resolvedAccentColor
                }

                PlasmaComponents.Label {
                    anchors.centerIn: parent
                    width: Math.max(0, parent.width - 24)
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    visible: root.hasFallbackDisplay && !root.hasLyrics && !root.showLoader
                    color: root.resolvedTextColor
                    opacity: 0.62
                    font.family: root.resolvedFontFamily
                    font.pixelSize: Math.max(14, Math.min(20, Plasmoid.configuration.fontSize - 10))
                    font.weight: Font.Medium
                    text: Plasmoid.configuration.hideBehaviorNoLyrics === 3
                        ? i18n("♪  Instrumental")
                        : i18n("Lyrics not available")
                }
            }

            // === EXPANDED LAYOUT: live interactive progress bar & timestamps ===
            ColumnLayout {
                Layout.fillWidth: true
                visible: fullRoot.isExpanded && root.durationSec > 0
                spacing: 4

                Item {
                    id: progressBar
                    Layout.fillWidth: true
                    Layout.preferredHeight: 14
                    readonly property real ratio: root.durationSec > 0
                        ? Math.max(0, Math.min(1, (root.positionMs / 1000.0) / root.durationSec))
                        : 0

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width
                        height: 4
                        radius: 2
                        color: Qt.rgba(root.resolvedTextColor.r, root.resolvedTextColor.g, root.resolvedTextColor.b, 0.22)
                    }
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width * progressBar.ratio
                        height: 4
                        radius: 2
                        color: root.resolvedTextColor
                    }
                    MouseArea {
                        anchors.fill: parent
                        enabled: root.canSeek && root.durationSec > 0
                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: function(mouse) {
                            var frac = Math.max(0, Math.min(1, mouse.x / Math.max(1, width)));
                            root.seekToMs(frac * root.durationSec * 1000.0);
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    PlasmaComponents.Label {
                        font.family: root.resolvedFontFamily
                        font.pixelSize: 11
                        opacity: 0.70
                        color: root.resolvedTextColor
                        text: root.formatTimeMs(root.positionMs)
                    }
                    Item { Layout.fillWidth: true }
                    PlasmaComponents.Label {
                        font.family: root.resolvedFontFamily
                        font.pixelSize: 11
                        opacity: 0.70
                        color: root.resolvedTextColor
                        text: root.formatTimeMs(root.durationSec * 1000.0)
                    }
                }
            }

            // Always-visible transport & offset controls in Expanded mode only
            HoverControls {
                Layout.fillWidth: true
                playing: root.playing
                canGoPrevious: root.canGoPrevious
                canPlayPause: root.canPlayPause
                canGoNext: root.canGoNext
                trackOffsetMs: root.trackOffsetMs
                visible: fullRoot.isExpanded
                onPreviousClicked: if (root.activePlayer && typeof root.activePlayer.Previous === "function") { try { root.activePlayer.Previous(); } catch (e) {} }
                onPlayPauseClicked: if (root.activePlayer && typeof root.activePlayer.PlayPause === "function") { try { root.activePlayer.PlayPause(); } catch (e) {} }
                onNextClicked: if (root.activePlayer && typeof root.activePlayer.Next === "function") { try { root.activePlayer.Next(); } catch (e) {} }
                onRefreshClicked: root.refreshLyrics()
                onAdjustOffset: function(delta) { root.setTrackOffset(root.trackOffsetMs + delta); }
                onResetOffset: root.setTrackOffset(0)
            }
        }

        // Floating pill overlay for Floating (0) & Liquid Glass (1) modes:
        // reserves ZERO layout height so lyrics flow all the way to the bottom edge.
        Rectangle {
            id: hoverOverlayPill
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 14
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.min(parent.width - 36, 340)
            height: 40
            radius: height * 0.5
            color: Qt.rgba(0.06, 0.08, 0.12, 0.68)
            border.width: 1
            border.color: Qt.rgba(1.0, 1.0, 1.0, 0.16)
            visible: !fullRoot.isCompact && !fullRoot.isExpanded && Plasmoid.configuration.showControlsOnHover && root.widgetVisible && opacity > 0.01
            opacity: hoverHandler.hovered ? 1.0 : 0.0
            Behavior on opacity { enabled: !Plasmoid.configuration.reducedMotion; NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }

            HoverControls {
                id: overlayControls
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                anchors.topMargin: 3
                anchors.bottomMargin: 3
                playing: root.playing
                canGoPrevious: root.canGoPrevious
                canPlayPause: root.canPlayPause
                canGoNext: root.canGoNext
                trackOffsetMs: root.trackOffsetMs
                onPreviousClicked: if (root.activePlayer && typeof root.activePlayer.Previous === "function") { try { root.activePlayer.Previous(); } catch (e) {} }
                onPlayPauseClicked: if (root.activePlayer && typeof root.activePlayer.PlayPause === "function") { try { root.activePlayer.PlayPause(); } catch (e) {} }
                onNextClicked: if (root.activePlayer && typeof root.activePlayer.Next === "function") { try { root.activePlayer.Next(); } catch (e) {} }
                onRefreshClicked: root.refreshLyrics()
                onAdjustOffset: function(delta) { root.setTrackOffset(root.trackOffsetMs + delta); }
                onResetOffset: root.setTrackOffset(0)
            }
        }
    }
}
